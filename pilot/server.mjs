import { randomBytes } from 'node:crypto';
import { closeSync, openSync } from 'node:fs';
import { readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import {
  AuthError,
  createPilotHandler,
  sessionSchema,
  testerFingerprint,
  validPhone,
} from './auth.mjs';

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
    db.exec(sessionSchema);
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

function createAttempts() {
  const attempts = new Map();
  return {
    set: (state, verifier, expires) => attempts.set(state, { verifier, expires }),
    count: () => attempts.size,
    take(state) {
      const attempt = attempts.get(state);
      attempts.delete(state);
      return attempt;
    },
    prune(now) {
      for (const [state, attempt] of attempts) if (attempt.expires <= now) attempts.delete(state);
    },
  };
}

async function readTesters(testersFile, testerKey) {
  try {
    const { numbers } = JSON.parse(await readFile(testersFile, 'utf8'));
    if (!Array.isArray(numbers) || !numbers.length ||
        numbers.some((number) => typeof number !== 'string' || !validPhone.test(number))) {
      throw new Error();
    }
    return new Set(numbers.map((phone) => testerFingerprint(phone, testerKey)));
  } catch {
    throw new AuthError(503, 'testers_not_configured');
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
  const sessions = openSessionStore(sessionDb);
  const handle = createPilotHandler({
    clientId,
    testerKey,
    allowedTesters: () => readTesters(testersFile, testerKey),
    attempts: createAttempts(),
    sessions,
    requestUpstream,
  });
  const server = createServer({ requestTimeout: 20_000, headersTimeout: 10_000 }, async (request, response) => {
    const result = await handle({
      method: request.method,
      path: request.url,
      header: (name) => request.headers[name],
      body: request,
    });
    response.writeHead(result.status, Object.fromEntries(result.headers));
    response.end(await result.text());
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
