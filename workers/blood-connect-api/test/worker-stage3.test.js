import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {
  SOS_RADIUS_STEPS_KM,
  SOS_VOICE_CALL_COOLDOWN_MS,
  SOS_VOICE_CALL_LIMIT,
  donationTimelineLabel,
} from '../src/workflows.js';
import { buildAgoraRtcToken } from '../src/agora_token.js';

test('Worker schedules request expiry every 15 minutes', () => {
  const config = readFileSync(new URL('../wrangler.toml', import.meta.url), 'utf8');
  assert.match(config, /^\s*crons\s*=\s*\["\*\/15 \* \* \* \*"\]\s*$/m);
  assert.match(config, /^\s*INCLUDE_SAME_CITY_DONORS_WITHOUT_LOCATION\s*=\s*"true"\s*$/m);
  assert.match(config, /^\s*REQUEST_NOTIFY_SCOPE\s*=\s*"nationwide"\s*$/m);
  assert.match(config, /^\s*MAX_DONORS_NOTIFIED_PER_REQUEST\s*=\s*"50"\s*$/m);
  assert.match(config, /^\s*MAX_REQUESTS_PER_DONOR_PER_DAY\s*=\s*"5"\s*$/m);
  assert.match(config, /^\s*SOS_VOICE_CALLS_ENABLED\s*=\s*"false"\s*$/m);
});

test('SOS matching tries only the configured radii in order', () => {
  assert.deepEqual(SOS_RADIUS_STEPS_KM, [5, 10, 25, 50]);
  assert.equal(SOS_VOICE_CALL_COOLDOWN_MS, 24 * 60 * 60 * 1000);
  assert.equal(SOS_VOICE_CALL_LIMIT, 20);
});

test('donation history labels preserve dispute and completion status', () => {
  assert.equal(donationTimelineLabel({ status: 'disputed' }), 'disputed');
  assert.equal(donationTimelineLabel({ disputed: true, status: 'completed' }), 'disputed');
  assert.equal(donationTimelineLabel({ status: 'cancelled' }), 'cancelled');
  assert.equal(donationTimelineLabel({ completedAt: {} }), 'completed');
  assert.equal(donationTimelineLabel({ status: 'accepted' }), 'accepted');
  assert.equal(donationTimelineLabel({}), 'proposed');
});

test('Agora tokens are signed as legacy 006 RTC tokens using Web Crypto', async () => {
  const appId = 'a'.repeat(32);
  const certificate = 'b'.repeat(32);
  const channel = 'bc_test-session';
  const account = 'accepted-donor';
  const issued = await buildAgoraRtcToken({
    AGORA_APP_ID: appId,
    AGORA_APP_CERTIFICATE: certificate,
  }, channel, account);

  assert.equal(issued.appId, appId);
  assert.match(issued.token, new RegExp(`^006${appId}`));
  assert.ok(issued.uid > 0);

  const content = Buffer.from(issued.token.slice(35), 'base64');
  let offset = 0;
  const readPacked = () => {
    const length = content.readUInt16LE(offset);
    offset += 2;
    const value = content.subarray(offset, offset + length);
    offset += length;
    return value;
  };
  const signature = readPacked();
  content.readUInt32LE(offset);
  offset += 4;
  content.readUInt32LE(offset);
  offset += 4;
  const message = readPacked();

  assert.equal(message.readUInt16LE(8), 4);
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(certificate),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['verify'],
  );
  const signingInput = Buffer.concat([
    Buffer.from(appId),
    Buffer.from(channel),
    Buffer.from(String(issued.uid)),
    message,
  ]);
  assert.equal(
    await crypto.subtle.verify('HMAC', key, signature, signingInput),
    true,
  );
});

test('Agora token generation rejects missing server credentials', async () => {
  await assert.rejects(
    buildAgoraRtcToken({}, 'bc_test-session', 'accepted-donor'),
    { code: 'failed-precondition', status: 412 },
  );
});
