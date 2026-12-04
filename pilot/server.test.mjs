import assert from 'node:assert/strict';
import { createHash, createHmac } from 'node:crypto';
import { once } from 'node:events';
import { mkdtemp, rm, rmdir, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { createPilotServer } from './server.mjs';

test('Only allowed verified profiles get sessions, using a single-use PKCE attempt', async (t) => {
  const folder = await mkdtemp(join(tmpdir(), 'attendance-auth-'));
  const testersFile = join(folder, 'testers.json');
  let challenge;
  let upstreamCalls = 0;
  let profile = { sub: 'tester-1', phone_number: '12025550122', phone_number_verified: true };
  const server = createPilotServer({
    clientId: 'test-only-client',
    testersFile,
    async requestUpstream(url, options) {
      upstreamCalls++;
      if (url.endsWith('/token')) {
        assert.equal(options.body.get('client_id'), 'test-only-client');
        assert.equal(
          createHash('sha256').update(options.body.get('code_verifier')).digest('base64url'),
          challenge,
        );
        return Response.json({ access_token: 'test-upstream-response' });
      }
      assert.match(url, /\/userinfo$/);
      assert.equal(options.headers.Authorization, 'Bearer test-upstream-response');
      return Response.json(profile);
    },
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    server.closeAllConnections();
    await new Promise((done) => server.close(done));
    await rm(folder, { recursive: true, force: true });
  });

  const origin = 'http://127.0.0.1:' + server.address().port;
  const post = (path, body) => fetch(origin + path, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  const check = (token) => fetch(origin + '/auth/session', {
    headers: { Authorization: 'Bearer ' + token },
  });
  const saveTesters = (numbers) => writeFile(testersFile, JSON.stringify({ numbers }));
  async function openAttempt() {
    const response = await post('/auth/start', {});
    assert.equal(response.status, 200);
    const data = await response.json();
    challenge = data.challenge;
    return { state: data.state, code: 'authorization-test-code' };
  }

  assert.equal((await post('/auth/start', {})).status, 503);
  assert.equal((await check('a'.repeat(43))).status, 401);
  await saveTesters(['+12025550122']);
  assert.equal((await post('/auth/complete', { state: 'a'.repeat(43), code: 'unsolicited' })).status, 401);
  assert.equal(upstreamCalls, 0);

  const attempt = await openAttempt();
  const accepted = await post('/auth/complete', attempt);
  assert.equal(accepted.status, 200);
  const session = await accepted.json();
  assert.match(session.account, /^[a-f0-9]{64}$/);
  assert.equal((await check(session.token)).status, 200);
  assert.equal((await post('/auth/complete', attempt)).status, 401);
  assert.equal(upstreamCalls, 2);

  profile = { ...profile, phone_number_verified: false };
  const unverified = await post('/auth/complete', await openAttempt());
  assert.equal(unverified.status, 403);
  assert.equal((await unverified.json()).error, 'number_not_verified');

  profile = { ...profile, phone_number_verified: true, phone_number: '12025550123' };
  const uninvited = await post('/auth/complete', await openAttempt());
  assert.equal(uninvited.status, 403);
  assert.equal((await uninvited.json()).error, 'tester_not_invited');

  await saveTesters(['+12025550123']);
  assert.equal((await check(session.token)).status, 403);
  const allowed = await (await post('/auth/complete', await openAttempt())).json();
  assert.equal((await fetch(origin + '/auth/logout', {
    method: 'POST',
    headers: { Authorization: 'Bearer ' + allowed.token },
  })).status, 200);
  assert.equal((await check(allowed.token)).status, 401);
});

test('Persistent sessions survive restart without retaining raw credentials', async (t) => {
  const { DatabaseSync } = await import('node:sqlite');
  const folder = await mkdtemp(join(tmpdir(), 'attendance-persistent-auth-'));
  const testersFile = join(folder, 'testers.json');
  const sessionDb = join(folder, 'sessions.sqlite3');
  const testerHmacKey = 'a8'.repeat(32);
  const phone = '+12025550122';
  const subject = 'persistent-test-sub';
  const hash = (value) => createHash('sha256').update(value).digest('hex');
  const options = {
    clientId: 'test-only-client',
    testersFile,
    sessionDb,
    testerHmacKey,
    async requestUpstream(url) {
      return url.endsWith('/token')
        ? Response.json({ access_token: 'mock-truecaller-token' })
        : Response.json({ sub: subject, phone_number: phone, phone_number_verified: true });
    },
  };
  let server;
  let origin;

  async function start() {
    server = createPilotServer(options);
    server.listen(0, '127.0.0.1');
    await once(server, 'listening');
    origin = 'http://127.0.0.1:' + server.address().port;
  }

  async function stop() {
    if (!server) return;
    const active = server;
    server = undefined;
    await new Promise((resolve, reject) => {
      active.close((error) => error ? reject(error) : resolve());
      active.closeAllConnections();
    });
  }

  t.after(async () => {
    await stop();
    await rm(testersFile, { force: true });
    await rm(sessionDb, { force: true });
    await rmdir(folder);
  });

  const request = (path, token, options = {}) => fetch(origin + path, {
    ...options,
    headers: {
      ...options.headers,
      ...(token && { Authorization: 'Bearer ' + token }),
    },
  });
  const check = (token) => request('/auth/session', token);
  const saveTesters = (numbers) => writeFile(testersFile, JSON.stringify({ numbers }));
  async function signIn() {
    const started = await request('/auth/start', undefined, { method: 'POST' });
    assert.equal(started.status, 200);
    const { state } = await started.json();
    const completed = await request('/auth/complete', undefined, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ state, code: 'persistent-test-code' }),
    });
    assert.equal(completed.status, 200);
    return completed.json();
  }

  assert.throws(
    () => createPilotServer({ ...options, testerHmacKey: undefined }),
    /tester HMAC key/,
  );
  await saveTesters([phone]);
  await start();
  const before = Date.now();
  const original = await signIn();
  const lifetime = 8 * 60 * 60_000;
  assert.ok(original.expires >= before + lifetime);
  assert.ok(original.expires <= Date.now() + lifetime);
  await stop();

  const db = new DatabaseSync(sessionDb, { readOnly: true });
  try {
    const row = db.prepare('SELECT * FROM pilot_sessions').get();
    assert.deepEqual({ ...row }, {
      token_hash: hash(original.token),
      tester_hash: createHmac('sha256', Buffer.from(testerHmacKey, 'hex')).update(phone).digest('hex'),
      account: hash('truecaller:' + subject),
      expires: original.expires,
    });
  } finally {
    db.close();
  }

  await start();
  const restored = await check(original.token);
  assert.equal(restored.status, 200);
  assert.deepEqual(await restored.json(), { account: original.account, expires: original.expires });

  await saveTesters(['+12025550123']);
  const removed = await check(original.token);
  assert.equal(removed.status, 403);
  assert.deepEqual(await removed.json(), { error: 'tester_not_invited' });
  await saveTesters([phone]);
  const signedOut = await signIn();
  const logout = await request('/auth/logout', signedOut.token, { method: 'POST' });
  assert.equal(logout.status, 200);
  const expired = await signIn();
  await stop();

  const writable = new DatabaseSync(sessionDb);
  try {
    const change = writable.prepare('UPDATE pilot_sessions SET expires = ? WHERE token_hash = ?')
      .run(Date.now() - 1, hash(expired.token));
    assert.equal(change.changes, 1);
  } finally {
    writable.close();
  }

  await start();
  for (const { token } of [original, signedOut, expired]) {
    const session = await check(token);
    assert.equal(session.status, 401);
    assert.deepEqual(await session.json(), { error: 'sign_in_required' });
  }
});
