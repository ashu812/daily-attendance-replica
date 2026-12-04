import { Buffer } from 'node:buffer';
import { authResponse, createPilotHandler, sessionSchema, validFingerprint } from './auth.mjs';

function configuredTesters(value) {
  try {
    const fingerprints = JSON.parse(value);
    if (!Array.isArray(fingerprints) || fingerprints.some((id) => typeof id !== 'string' || !validFingerprint.test(id))) {
      return null;
    }
    return new Set(fingerprints);
  } catch {
    return null;
  }
}

export function createHostedPilot({ sql, clientId, testerHmacKey, testerFingerprints, requestUpstream }) {
  const testers = configuredTesters(testerFingerprints);
  if (!clientId || !validFingerprint.test(testerHmacKey ?? '') || !testers) {
    return async () => authResponse(503, { error: 'testers_not_configured' });
  }

  sql.exec(sessionSchema);
  sql.exec(`
    CREATE TABLE IF NOT EXISTS pilot_attempts (
      state TEXT PRIMARY KEY,
      verifier TEXT NOT NULL,
      expires INTEGER NOT NULL
    ) STRICT;
    CREATE INDEX IF NOT EXISTS pilot_attempts_expiry ON pilot_attempts(expires);
  `);

  return createPilotHandler({
    clientId,
    testerKey: Buffer.from(testerHmacKey, 'hex'),
    allowedTesters: () => testers,
    requestUpstream,
    attempts: {
      set: (...values) => sql.exec('INSERT INTO pilot_attempts VALUES (?, ?, ?)', ...values),
      count: () => sql.exec('SELECT count(*) AS total FROM pilot_attempts').one().total,
      take: (state) => sql.exec(
        'DELETE FROM pilot_attempts WHERE state = ? RETURNING verifier, expires', state,
      ).toArray()[0],
      prune: (now) => sql.exec('DELETE FROM pilot_attempts WHERE expires <= ?', now),
    },
    sessions: {
      set: (...values) => sql.exec('INSERT INTO pilot_sessions VALUES (?, ?, ?, ?)', ...values),
      get: (id) => sql.exec(
        'SELECT tester_hash AS tester, account, expires FROM pilot_sessions WHERE token_hash = ?', id,
      ).toArray()[0],
      delete: (id) => sql.exec('DELETE FROM pilot_sessions WHERE token_hash = ?', id),
      prune: (now) => sql.exec('DELETE FROM pilot_sessions WHERE expires <= ?', now),
    },
  });
}

export function hostedRequest(request) {
  const { pathname, search } = new URL(request.url);
  return {
    method: request.method,
    path: pathname + search,
    header: (name) => request.headers.get(name),
    body: request.body,
  };
}
