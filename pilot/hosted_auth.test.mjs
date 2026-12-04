import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { DatabaseSync } from 'node:sqlite';
import test from 'node:test';
import { testerFingerprint } from './auth.mjs';
import { createHostedPilot, hostedRequest } from './hosted_auth.mjs';

const testPhone = '+12025550122';
const testKey = 'be'.repeat(32);
const allowed = (...phones) => JSON.stringify(phones.map((phone) => testerFingerprint(phone, Buffer.from(testKey, 'hex'))));

function hostedStore(t) {
  const db = new DatabaseSync(':memory:');
  t.after(() => db.close());
  return {
    db,
    sql: {
      exec(statement, ...values) {
        if (statement.trimStart().startsWith('CREATE TABLE')) return db.exec(statement);
        const query = db.prepare(statement);
        if (!query.columns().length) return query.run(...values);
        const rows = query.all(...values);
        return { toArray: () => rows, one: () => rows[0] };
      },
    },
  };
}

function client(handler) {
  return (path, options) => handler(hostedRequest(new Request('https://pilot.example' + path, options)));
}

test('Hosted PKCE and sessions persist across instances and distinguish approved testers', async (t) => {
  const { sql, db } = hostedStore(t);
  let expectedChallenge;
  let upstreamCalls = 0;
  const settings = {
    sql,
    clientId: 'hosted-test-client',
    testerHmacKey: testKey,
    testerFingerprints: allowed(testPhone),
    async requestUpstream(url, options) {
      upstreamCalls++;
      if (url.endsWith('/token')) {
        assert.equal(options.body.get('client_id'), 'hosted-test-client');
        assert.equal(createHash('sha256').update(options.body.get('code_verifier')).digest('base64url'), expectedChallenge);
        return Response.json({ access_token: 'test-upstream-token' });
      }
      return Response.json({ sub: 'hosted-test-sub', phone_number: testPhone, phone_number_verified: true });
    },
  };
  function open(testerFingerprints = settings.testerFingerprints) {
    return client(createHostedPilot({ ...settings, testerFingerprints }));
  }
  async function start(request) {
    const response = await request('/auth/start', { method: 'POST' });
    assert.equal(response.status, 200);
    const { state, challenge } = await response.json();
    expectedChallenge = challenge;
    return {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ state, code: 'hosted-test-code' }),
    };
  }

  const attempt = await start(open());
  const resumed = open();
  const completed = await Promise.all([
    resumed('/auth/complete', attempt),
    resumed('/auth/complete', attempt),
  ]);
  const accepted = completed.find((response) => response.status === 200);
  const replayed = completed.find((response) => response.status === 401);
  assert.ok(accepted);
  assert.deepEqual(await replayed.json(), { error: 'expired_attempt' });
  assert.equal(upstreamCalls, 2);

  const session = await accepted.json();
  const authentication = { headers: { Authorization: 'Bearer ' + session.token } };
  assert.deepEqual({ ...db.prepare('SELECT * FROM pilot_sessions').get() }, {
    token_hash: createHash('sha256').update(session.token).digest('hex'),
    tester_hash: testerFingerprint(testPhone, Buffer.from(testKey, 'hex')),
    account: session.account,
    expires: session.expires,
  });
  assert.equal((await open()('/auth/session', authentication)).status, 200);

  const revoked = open(allowed('+12025550123'));
  const response = await revoked('/auth/session', authentication);
  assert.equal(response.status, 403);
  assert.deepEqual(await response.json(), { error: 'tester_not_invited' });
  assert.equal((await open()('/auth/session', authentication)).status, 401);

  const denied = await revoked('/auth/complete', await start(revoked));
  assert.equal(denied.status, 403);
  assert.deepEqual(await denied.json(), { error: 'tester_not_invited' });
  assert.equal(db.prepare('SELECT count(*) AS total FROM pilot_sessions').get().total, 0);
});

test('Hosted authentication fails closed when encrypted configuration is missing or invalid', async (t) => {
  const { sql } = hostedStore(t);
  const request = client(createHostedPilot({
    sql,
    clientId: 'hosted-test-client',
    testerHmacKey: testKey,
    testerFingerprints: JSON.stringify([testPhone]),
  }));
  const health = await request('/health');
  assert.equal(health.status, 503);
  assert.deepEqual(await health.json(), { error: 'testers_not_configured' });
});
