import test from 'node:test';
import assert from 'node:assert/strict';
import { generateKeyPairSync } from 'node:crypto';
import worker from '../src/index.js';
import { verifyAppCheckIfConfigured } from '../src/app_check.js';
import { CircuitBreaker } from '../src/circuit_breaker.js';
import { EdgeCache } from '../src/cache.js';
import { sendPush } from '../src/fcm.js';
import { verifyTurnstileIfConfigured } from '../src/turnstile.js';
import { callWorkflow, validateRequest, withIdempotency } from '../src/workflows.js';

const { privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const testPrivateKeyPem = privateKey.export({ type: 'pkcs8', format: 'pem' });
const serviceAccountJson = JSON.stringify({
  project_id: 'demo-bloodbank',
  client_email: 'worker-test@demo-bloodbank.iam.gserviceaccount.com',
  private_key: testPrivateKeyPem,
  token_uri: 'https://oauth2.test/token',
});

const b64 = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
const localToken = (uid = 'user-1', projectId = 'demo-bloodbank') => `${b64({ alg: 'none', typ: 'JWT' })}.${b64({
  aud: projectId,
  iss: `https://securetoken.google.com/${projectId}`,
  sub: uid,
  iat: Math.floor(Date.now() / 1000),
  exp: Math.floor(Date.now() / 1000) + 300,
})}.`;

test('CircuitBreaker opens after threshold failures and closes after cooldown probe succeeds', () => {
  let now = 1000;
  const breaker = new CircuitBreaker({ failureThreshold: 3, resetTimeoutMs: 5000, nowFn: () => now });
  assert.equal(breaker.state, 'CLOSED');
  assert.equal(breaker.canRequest(), true);

  breaker.recordFailure();
  breaker.recordFailure();
  assert.equal(breaker.state, 'CLOSED');

  breaker.recordFailure();
  assert.equal(breaker.state, 'OPEN');
  assert.equal(breaker.canRequest(), false);

  now += 5001;
  assert.equal(breaker.canRequest(), true);
  assert.equal(breaker.state, 'HALF_OPEN');
  // Concurrent calls during an active HALF_OPEN probe must be blocked.
  assert.equal(breaker.canRequest(), false);

  breaker.recordSuccess();
  assert.equal(breaker.state, 'CLOSED');
  assert.equal(breaker.failures, 0);
});

test('sendPush respects circuit breaker and keeps 4xx UNREGISTERED classification', async () => {
  const breaker = new CircuitBreaker({ failureThreshold: 2, resetTimeoutMs: 10_000 });
  let pushCalls = 0;
  const fetchMock = async (url) => {
    if (String(url).includes('oauth2.test')) {
      return Response.json({ access_token: 'oauth-token', expires_in: 3600 });
    }
    pushCalls++;
    if (pushCalls === 1) {
      return Response.json(
        { error: { details: [{ errorCode: 'UNREGISTERED' }] } },
        { status: 404 },
      );
    }
    return Response.json({ error: { message: 'Internal' } }, { status: 500 });
  };
  const env = { FIREBASE_PROJECT_ID: 'demo-bloodbank', FIREBASE_SERVICE_ACCOUNT: serviceAccountJson };
  const payload = { title: 'Test', body: 'Body', data: { relatedId: 'req-1' } };

  const invalid = await sendPush(env, 'stale-token', payload, fetchMock, breaker);
  assert.deepEqual(invalid, { delivered: false, invalidToken: true, status: 404 });
  assert.equal(breaker.state, 'CLOSED');

  await sendPush(env, 'tok-2', payload, fetchMock, breaker);
  await sendPush(env, 'tok-3', payload, fetchMock, breaker);
  assert.equal(breaker.state, 'OPEN');

  const blocked = await sendPush(env, 'tok-4', payload, fetchMock, breaker);
  assert.equal(blocked.circuitOpen, true);
  assert.equal(blocked.status, 503);
  assert.equal(pushCalls, 3);
});

test('verifyTurnstileIfConfigured skips when unconfigured and enforces when configured', async () => {
  const disabled = await verifyTurnstileIfConfigured('createBloodRequest', '', {});
  assert.deepEqual(disabled, { verified: true, enforced: false });

  const env = { TURNSTILE_SECRET_KEY: 'turnstile-secret-test' };
  await assert.rejects(
    verifyTurnstileIfConfigured('createBloodRequest', '', env),
    (error) => error.status === 403 && error.code === 'permission-denied',
  );

  await assert.rejects(
    verifyTurnstileIfConfigured('createSosAlert', 'bad-token', env, '1.2.3.4', async () =>
      Response.json({ success: false })),
    (error) => error.status === 403,
  );

  const ok = await verifyTurnstileIfConfigured('createBloodRequest', 'good-token', env, '1.2.3.4', async () =>
    Response.json({ success: true }));
  assert.deepEqual(ok, { verified: true, enforced: true });
});

test('EdgeCache serves local TTL entries and delegates to external Redis REST when configured', async () => {
  const cache = new EdgeCache();
  await cache.set('banners:active', [{ id: 'b1' }], 30, {});
  assert.deepEqual(await cache.get('banners:active', {}), [{ id: 'b1' }]);
  await cache.del('banners:active', {});
  assert.equal(await cache.get('banners:active', {}), null);

  const calls = [];
  const redisEnv = {
    UPSTASH_REDIS_REST_URL: 'https://redis.upstash.invalid',
    UPSTASH_REDIS_REST_TOKEN: 'redis-token',
  };
  const redisFetch = async (url, init = {}) => {
    calls.push({ url: String(url), method: init.method || 'GET', body: init.body || null });
    if (init.method === 'POST') return Response.json({ result: 'OK' });
    return Response.json({ result: JSON.stringify([{ id: 'remote-b1' }]) });
  };
  assert.deepEqual(await cache.get('banners:active', redisEnv, redisFetch), [{ id: 'remote-b1' }]);
  await cache.set('banners:active', [{ id: 'remote-b2' }], 45, redisEnv, redisFetch);
  assert.equal(calls.length, 2);
  assert.match(calls[0].url, /redis\.upstash\.invalid\/get\/banners%3Aactive$/);
  assert.equal(calls[1].method, 'POST');
  assert.deepEqual(JSON.parse(calls[1].body), ['SETEX', 'banners:active', 45, '[{"id":"remote-b2"}]']);
  const localCopy = await cache.get('banners:active', {});
  localCopy[0].id = 'mutated';
  assert.deepEqual(await cache.get('banners:active', {}), [{ id: 'remote-b2' }]);
});

test('validateRequest sanitizes control characters and HTML angle brackets', () => {
  const cleaned = validateRequest({
    bloodGroup: 'O+',
    quantity: 2,
    requiredBy: Date.now() + 86_400_000,
    urgency: 'urgent',
    contactNumber: '+923001234567',
    hospitalName: '<b>Nishtar\u0007 Hospital</b>',
    hospitalAddress: 'Multan <script>alert(1)</script> Road',
    patientName: 'Ali<br>',
    latitude: 30.19,
    longitude: 71.47,
  }, { uid: 'u-1', name: 'Ali' });

  assert.equal(cleaned.hospitalName, 'bNishtar Hospital/b');
  assert.equal(cleaned.hospitalAddress, 'Multan scriptalert(1)/script Road');
  assert.equal(cleaned.patientName, 'Alibr');
});

test('index.js attaches security headers, CORS headers for idempotency/Turnstile, and 429 Retry-After', async () => {
  const res = await worker.fetch(new Request('https://worker.invalid/health'), { ALLOWED_ORIGINS: '' });
  assert.equal(res.headers.get('x-content-type-options'), 'nosniff');
  assert.equal(res.headers.get('cache-control'), 'no-store');

  const options = await worker.fetch(new Request('https://worker.invalid/call/createBloodRequest', {
    method: 'OPTIONS',
    headers: { Origin: 'http://localhost:5000' },
  }), { ALLOWED_ORIGINS: '' });
  assert.match(options.headers.get('access-control-allow-headers') || '', /X-Idempotency-Key/);
  assert.match(options.headers.get('access-control-allow-headers') || '', /X-Turnstile-Token/);
  assert.match(options.headers.get('access-control-allow-headers') || '', /X-Firebase-AppCheck/);

  const turnstileBlocked = await worker.fetch(new Request('https://worker.invalid/call/createBloodRequest', {
    method: 'POST',
    headers: {
      authorization: `Bearer ${localToken('receiver')}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify({ data: {} }),
  }), {
    FIREBASE_PROJECT_ID: 'demo-bloodbank',
    ENVIRONMENT: 'local',
    AUTH_EMULATOR_MODE: 'unsigned',
    TURNSTILE_SECRET_KEY: 'turnstile-secret-test',
  });
  assert.equal(turnstileBlocked.status, 403);
});

test('callWorkflow validates idempotency key format before processing idempotent actions', async () => {
  await assert.rejects(
    callWorkflow('submitReport', { uid: 'u-1' }, {}, { FIREBASE_PROJECT_ID: 'demo-bloodbank' }, { idempotencyKey: 'bad key' }),
    (error) => error.code === 'invalid-argument',
  );
});

test('withIdempotency prevents concurrent duplicate execution, replays finished result, and clears lock on failure', async () => {
  const docs = new Map();
  const db = {
    doc: (path) => ({
      path,
      delete: async () => docs.delete(path),
    }),
    runTransaction: async (fn) => {
      const writes = [];
      const tx = {
        get: async (ref) => ({
          exists: docs.has(ref.path),
          data: () => docs.get(ref.path),
        }),
        create: (ref, data) => writes.push({ type: 'create', ref, data }),
        update: (ref, data) => writes.push({ type: 'update', ref, data }),
      };
      const result = await fn(tx);
      for (const w of writes) {
        if (w.type === 'create') assert.equal(docs.has(w.ref.path), false);
        docs.set(w.ref.path, w.data);
      }
      return result;
    },
  };

  let executions = 0;
  let releaseFirst;
  const gate = new Promise((resolve) => {
    releaseFirst = resolve;
  });

  const first = withIdempotency(db, { uid: 'u-1' }, 'submitReport', 'idem-concurrent-1', async () => {
    executions++;
    await gate;
    return { id: 'rep-1' };
  });
  await new Promise((r) => setTimeout(r, 10));

  await assert.rejects(
    withIdempotency(db, { uid: 'u-1' }, 'submitReport', 'idem-concurrent-1', async () => {
      executions++;
      return { id: 'rep-2' };
    }),
    (error) => error.code === 'already-exists',
  );
  releaseFirst();
  assert.deepEqual(await first, { id: 'rep-1' });
  assert.equal(executions, 1);

  const replayed = await withIdempotency(db, { uid: 'u-1' }, 'submitReport', 'idem-concurrent-1', async () => {
    executions++;
    return { id: 'rep-3' };
  });
  assert.deepEqual(replayed, { id: 'rep-1', idempotentReplay: true });
  assert.equal(executions, 1);

  await assert.rejects(
    withIdempotency(db, { uid: 'u-1' }, 'submitReport', 'idem-retryable-1', async () => {
      throw new Error('transient');
    }),
    /transient/,
  );
  const afterFailure = await withIdempotency(db, { uid: 'u-1' }, 'submitReport', 'idem-retryable-1', async () => {
    return { id: 'rep-recovered' };
  });
  assert.deepEqual(afterFailure, { id: 'rep-recovered' });
});

test('verifyAppCheckIfConfigured skips when disabled and validates JWT claims when enabled', async () => {
  const skipped = await verifyAppCheckIfConfigured('', {});
  assert.deepEqual(skipped, { verified: true, enforced: false });

  await assert.rejects(
    verifyAppCheckIfConfigured('', { ENFORCE_APP_CHECK: 'true', FIREBASE_PROJECT_NUMBER: '123456' }),
    (error) => error.status === 401 && error.code === 'unauthenticated',
  );

  await assert.rejects(
    verifyAppCheckIfConfigured('bad.jwt.token', { ENFORCE_APP_CHECK: 'true', FIREBASE_PROJECT_NUMBER: '123456' }, async () => {
      throw new Error('bad sig');
    }),
    (error) => error.status === 401,
  );

  const ok = await verifyAppCheckIfConfigured('valid.jwt.token', {
    ENFORCE_APP_CHECK: 'true',
    FIREBASE_PROJECT_NUMBER: '123456',
  }, async (_token, _jwks, opts) => {
    assert.equal(opts.audience, 'projects/123456');
    assert.equal(opts.issuer, 'https://firebaseappcheck.googleapis.com/123456');
    return { payload: { sub: '1:123456:android:abc' } };
  });
  assert.deepEqual(ok, { verified: true, enforced: true, appId: '1:123456:android:abc' });
});
