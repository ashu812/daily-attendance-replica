import { createHash, createHmac, randomBytes } from 'node:crypto';

const truecaller = 'https://oauth-account-noneu.truecaller.com/v1/';
const challengeLifetime = 5 * 60_000;
const sessionLifetime = 8 * 60 * 60_000;
const maxRequests = 128;
const randomToken = () => randomBytes(32).toString('base64url');
const digest = (value, encoding = 'hex') =>
  createHash('sha256').update(value).digest(encoding);

export const validPhone = /^\+[1-9]\d{6,14}$/;
export const validFingerprint = /^[a-f0-9]{64}$/;
const validToken = /^[A-Za-z0-9_-]{43}$/;

export const sessionSchema = `
  CREATE TABLE IF NOT EXISTS pilot_sessions (
    token_hash TEXT PRIMARY KEY,
    tester_hash TEXT NOT NULL,
    account TEXT NOT NULL,
    expires INTEGER NOT NULL
  ) STRICT;
  CREATE INDEX IF NOT EXISTS pilot_sessions_expiry ON pilot_sessions(expires);
`;

export class AuthError extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
  }
}

export function authResponse(status, value) {
  return Response.json(value, {
    status,
    headers: { 'Cache-Control': 'no-store', 'Content-Type': 'application/json; charset=utf-8' },
  });
}

export function testerFingerprint(phone, key) {
  return createHmac('sha256', key).update(phone).digest('hex');
}

export function isPilotRoute(method, path) {
  return (method === 'GET' && (path === '/health' || path === '/auth/session')) ||
    (method === 'POST' && (path === '/auth/start' || path === '/auth/complete' || path === '/auth/logout'));
}

async function readAuthBody(request) {
  if (request.header('content-type')?.split(';')[0] !== 'application/json') {
    throw new AuthError(415, 'invalid_request');
  }
  const decoder = new TextDecoder();
  let body = '';
  let bytes = 0;
  for await (const chunk of request.body ?? []) {
    bytes += chunk.byteLength;
    if (bytes > 8192) throw new AuthError(413, 'invalid_request');
    body += decoder.decode(chunk, { stream: true });
  }
  try {
    const value = JSON.parse(body + decoder.decode());
    if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error();
    return value;
  } catch {
    throw new AuthError(400, 'invalid_request');
  }
}

function bearer(request) {
  const match = /^Bearer ([A-Za-z0-9_-]{43})$/.exec(request.header('authorization') ?? '');
  if (!match) throw new AuthError(401, 'sign_in_required');
  return digest(match[1]);
}

async function trustedJson(requestUpstream, url, options) {
  try {
    const response = await requestUpstream(url, {
      ...options,
      redirect: 'error',
      signal: AbortSignal.timeout(12_000),
    });
    if ([400, 401, 403].includes(response.status)) {
      throw new AuthError(401, 'truecaller_rejected');
    }
    if (!response.ok) throw new AuthError(502, 'truecaller_unavailable');
    return await response.json();
  } catch (error) {
    if (error instanceof AuthError) throw error;
    throw new AuthError(502, 'truecaller_unavailable');
  }
}

export function createPilotHandler({ clientId, testerKey, allowedTesters, attempts, sessions, requestUpstream = fetch }) {
  let nextSweep = 0;
  function activeSession(id) {
    const session = sessions.get(id);
    if (!session || session.expires <= Date.now()) {
      throw new AuthError(401, 'sign_in_required');
    }
    return session;
  }

  return async function handle(request) {
    try {
      const now = Date.now();
      if (now >= nextSweep) {
        attempts.prune(now);
        sessions.prune(now);
        nextSweep = now + 60_000;
      }

      if (request.method === 'GET' && request.path === '/health') {
        return authResponse(200, { status: 'ready' });
      }
      if (request.method === 'POST' && request.path === '/auth/start') {
        await allowedTesters();
        attempts.prune(now);
        if (attempts.count() >= maxRequests) throw new AuthError(429, 'try_again');
        const state = randomToken();
        const verifier = randomToken();
        attempts.set(state, verifier, now + challengeLifetime);
        return authResponse(200, { state, challenge: digest(verifier, 'base64url') });
      }
      if (request.method === 'POST' && request.path === '/auth/complete') {
        const { state, code } = await readAuthBody(request);
        if (typeof state !== 'string' || !validToken.test(state) ||
            typeof code !== 'string' || !code || code.length > 4096) {
          throw new AuthError(400, 'invalid_request');
        }
        const attempt = attempts.take(state);
        if (!attempt || attempt.expires <= Date.now()) throw new AuthError(401, 'expired_attempt');
        const token = await trustedJson(requestUpstream, truecaller + 'token', {
          method: 'POST',
          headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
          body: new URLSearchParams({
            grant_type: 'authorization_code', client_id: clientId, code,
            code_verifier: attempt.verifier,
          }),
        });
        if (typeof token.access_token !== 'string' || !token.access_token) {
          throw new AuthError(502, 'truecaller_unavailable');
        }
        const profile = await trustedJson(requestUpstream, truecaller + 'userinfo', {
          headers: { Authorization: 'Bearer ' + token.access_token },
        });
        const phone = typeof profile.phone_number === 'string'
          ? '+' + profile.phone_number.trim().replace(/^\+/, '')
          : '';
        if (profile.phone_number_verified !== true || !validPhone.test(phone) ||
            typeof profile.sub !== 'string' || !profile.sub) {
          throw new AuthError(403, 'number_not_verified');
        }
        const tester = testerFingerprint(phone, testerKey);
        if (!(await allowedTesters()).has(tester)) throw new AuthError(403, 'tester_not_invited');
        const sessionToken = randomToken();
        const account = digest('truecaller:' + profile.sub);
        const expires = Date.now() + sessionLifetime;
        sessions.set(digest(sessionToken), tester, account, expires);
        return authResponse(200, { token: sessionToken, account, expires });
      }
      if (request.method === 'GET' && request.path === '/auth/session') {
        const key = bearer(request);
        activeSession(key);
        const testers = await allowedTesters();
        const session = activeSession(key);
        if (!testers.has(session.tester)) {
          sessions.delete(key);
          throw new AuthError(403, 'tester_not_invited');
        }
        return authResponse(200, { account: session.account, expires: session.expires });
      }
      if (request.method === 'POST' && request.path === '/auth/logout') {
        sessions.delete(bearer(request));
        return authResponse(200, { status: 'signed_out' });
      }
      return authResponse(404, { error: 'not_found' });
    } catch (error) {
      if (error instanceof AuthError) return authResponse(error.status, { error: error.message });
      return authResponse(500, { error: 'sign_in_unavailable' });
    }
  };
}
