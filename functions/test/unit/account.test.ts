import { test } from 'node:test';
import assert from 'node:assert/strict';
import { isRecentLogin, RECENT_LOGIN_SECONDS } from '../../src/callables/account';

test('isRecentLogin accepts sign-ins inside the window only', () => {
  const now = 1_700_000_000_000;
  const nowSec = now / 1000;
  assert.equal(isRecentLogin(nowSec, now), true);
  assert.equal(isRecentLogin(nowSec - RECENT_LOGIN_SECONDS, now), true);
  assert.equal(isRecentLogin(nowSec - RECENT_LOGIN_SECONDS - 1, now), false);
  assert.equal(isRecentLogin(undefined, now), false);
  assert.equal(isRecentLogin('123', now), false);
  assert.equal(isRecentLogin(Number.NaN, now), false);
});
