import { createHash, createHmac, randomBytes } from 'node:crypto';
import { closeSync, openSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const truecaller = 'https://oauth-account-noneu.truecaller.com/v1/';
const challengeLifetime = 5 * 60_000;
const sessionLifetime = 8 * 60 * 60_000;
const maxRequests = 128;
const randomToken = () => randomBytes(32).toString('base64url');
const digest = (value, encoding = 'hex') =>
  createHash('sha256').update(value).digest(encoding);
const validPhone = /^\+[1-9]\d{6,14}$/;
const validToken = /^[A-Za-z0-9_-]{43}$/;
const require = createRequire(import.meta.url);

function openSessionStore(filename) {
  if (!filename) {
    const rows = new Map();
    return {
      set: (id, tester, account, expires) => rows.set(id, { tester, account, expires }),
      get: (id) => rows.get(id),
      delete: (id) => rows.delete(id),
      prune(now) {
        for (const [id, row] of rows) if (row.expires <= now) rows.delete(id);
      },
      close: () => rows.clear(),
    };
  }

  const { DatabaseSync } = require('node:sqlite');
  closeSync(openSync(filename, 'a', 0o600));
  const db = new DatabaseSync(filename);
  try {
    db.exec('PRAGMA busy_timeout = 3000');
    db.exec(`
      CREATE TABLE IF NOT EXISTS pilot_sessions (
        token_hash TEXT PRIMARY KEY,
        tester_hash TEXT NOT NULL,
        account TEXT NOT NULL,
        expires INTEGER NOT NULL
      ) STRICT;
      CREATE INDEX IF NOT EXISTS pilot_sessions_expiry ON pilot_sessions(expires);
    `);
    const set = db.prepare('INSERT INTO pilot_sessions VALUES (?, ?, ?, ?)');
    const get = db.prepare('SELECT tester_hash AS tester, account, expires FROM pilot_sessions WHERE token_hash = ?');
    const remove = db.prepare('DELETE FROM pilot_sessions WHERE token_hash = ?');
    const prune = db.prepare('DELETE FROM pilot_sessions WHERE expires <= ?');
    return {
      set: (...values) => set.run(...values),
      get: (id) => get.get(id),
      delete: (id) => remove.run(id),
      prune: (now) => prune.run(now),
      close: () => db.close(),
    };
  } catch (error) {
    db.close();
    throw error;
  }
}

class AuthError extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
  }
}

function respond(response, status, value) {
  response.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
  });
  response.end(JSON.stringify(value));
}

async function readAuthBody(request) {
  if (request.headers['content-type']?.split(';')[0] !== 'application/json') {
    throw new AuthError(415, 'invalid_request');
  }
  let body = '';
  for await (const chunk of request) {
    body += chunk.toString('utf8');
    if (body.length > 8192) throw new AuthError(413, 'invalid_request');
  }
  try {
    const value = JSON.parse(body);
    if (!value || typeof value !== 'object' || Array.isArray(value)) {
      throw new Error();
    }
    return value;
  } catch {
    throw new AuthError(400, 'invalid_request');
  }
}

async function readTesters(testersFile) {
  try {
    const { numbers } = JSON.parse(await readFile(testersFile, 'utf8'));
    if (!Array.isArray(numbers) || !numbers.length ||
        numbers.some((number) => typeof number !== 'string' || !validPhone.test(number))) {
      throw new Error();
    }
    return new Set(numbers);
  } catch {
    throw new AuthError(503, 'testers_not_configured');
  }
}

function bearer(request) {
  const match = /^Bearer ([A-Za-z0-9_-]{43})$/.exec(request.headers.authorization ?? '');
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

export function createPilotServer({
  clientId,
  testersFile,
  sessionDb,
  testerHmacKey,
  requestUpstream = fetch,
}) {
  if (!clientId || !testersFile) throw new Error('Configure the Android Client ID and private tester file.');
  if (sessionDb && !/^[a-f0-9]{64}$/i.test(testerHmacKey ?? '')) {
    throw new Error('Configure a 32-byte hexadecimal tester HMAC key for persistent sessions.');
  }
  const testerKey = sessionDb ? Buffer.from(testerHmacKey, 'hex') : randomBytes(32);
  const testerFingerprint = (phone) => createHmac('sha256', testerKey).update(phone).digest('hex');
  const pending = new Map();
  const sessions = openSessionStore(sessionDb);
  let nextSweep = 0;
  function activeSession(id) {
    const session = sessions.get(id);
    if (!session || session.expires <= Date.now()) {
      throw new AuthError(401, 'sign_in_required');
    }
    return session;
  }

  const server = createServer({ requestTimeout: 20_000, headersTimeout: 10_000 }, async (request, response) => {
    try {
      const now = Date.now();
      for (const [token, value] of pending) if (value.expires <= now) pending.delete(token);
      if (now >= nextSweep) {
        sessions.prune(now);
        nextSweep = now + 60_000;
      }

      if (request.method === 'GET' && request.url === '/health') {
        respond(response, 200, { status: 'ready' });
        return;
      }
      if (request.method === 'POST' && request.url === '/auth/start') {
        await readTesters(testersFile);
        if (pending.size >= maxRequests) throw new AuthError(429, 'try_again');
        const state = randomToken();
        const verifier = randomToken();
        pending.set(state, { verifier, expires: now + challengeLifetime });
        respond(response, 200, { state, challenge: digest(verifier, 'base64url') });
        return;
      }
      if (request.method === 'POST' && request.url === '/auth/complete') {
        const { state, code } = await readAuthBody(request);
        if (typeof state !== 'string' || !validToken.test(state) ||
            typeof code !== 'string' || !code || code.length > 4096) {
          throw new AuthError(400, 'invalid_request');
        }
        const attempt = pending.get(state);
        pending.delete(state);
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
        if (!(await readTesters(testersFile)).has(phone)) {
          throw new AuthError(403, 'tester_not_invited');
        }
        const sessionToken = randomToken();
        const account = digest('truecaller:' + profile.sub);
        const expires = Date.now() + sessionLifetime;
        sessions.set(digest(sessionToken), testerFingerprint(phone), account, expires);
        respond(response, 200, { token: sessionToken, account, expires });
        return;
      }
      if (request.method === 'GET' && request.url === '/auth/session') {
        const key = bearer(request);
        activeSession(key);
        const testers = await readTesters(testersFile);
        const session = activeSession(key);
        if (![...testers].some((phone) => testerFingerprint(phone) === session.tester)) {
          sessions.delete(key);
          throw new AuthError(403, 'tester_not_invited');
        }
        respond(response, 200, { account: session.account, expires: session.expires });
        return;
      }
      if (request.method === 'POST' && request.url === '/auth/logout') {
        sessions.delete(bearer(request));
        respond(response, 200, { status: 'signed_out' });
        return;
      }
      respond(response, 404, { error: 'not_found' });
    } catch (error) {
      if (error instanceof AuthError) {
        respond(response, error.status, { error: error.message });
      } else {
        respond(response, 500, { error: 'sign_in_unavailable' });
      }
    }
  });
  server.once('close', () => sessions.close());
  return server;
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const server = createPilotServer({
    clientId: process.env.TRUECALLER_ANDROID_CLIENT_ID,
    testersFile: process.env.DAILY_ATTENDANCE_TESTERS_FILE,
    sessionDb: process.env.DAILY_ATTENDANCE_SESSION_DB,
    testerHmacKey: process.env.DAILY_ATTENDANCE_TESTER_HMAC_KEY,
  });
  const port = Number(process.env.DAILY_ATTENDANCE_PILOT_PORT || 8787);
  server.listen(port, '127.0.0.1', () => {
    console.log('Daily Attendance pilot authentication is listening on loopback.');
  });
}
