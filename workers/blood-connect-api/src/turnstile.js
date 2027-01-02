const TURNSTILE_VERIFY_URL = 'https://challenges.cloudflare.com/turnstile/v0/siteverify';

export const TURNSTILE_PROTECTED_WORKFLOWS = new Set([
  'createBloodRequest',
  'createSosAlert',
  'submitReport',
  'suggestHospital',
]);

/**
 * Verifies a Cloudflare Turnstile token when `env.TURNSTILE_SECRET_KEY` is configured.
 * Skips cleanly when `TURNSTILE_SECRET_KEY` is unset so local/emulator tests work without external secrets.
 */
export async function verifyTurnstileIfConfigured(workflowName, token, env, remoteIp = null, fetchImpl = fetch) {
  const secret = String(env?.TURNSTILE_SECRET_KEY || '').trim();
  if (!secret || !TURNSTILE_PROTECTED_WORKFLOWS.has(workflowName)) {
    return { verified: true, enforced: false };
  }
  const cleanToken = typeof token === 'string' ? token.trim() : '';
  if (!cleanToken || cleanToken.length > 2048) {
    const error = new Error('Bot verification required. Please complete the challenge and retry.');
    error.status = 403;
    error.code = 'permission-denied';
    error.publicStatus = true;
    throw error;
  }

  const body = new URLSearchParams({ secret, response: cleanToken });
  if (remoteIp) body.set('remoteip', remoteIp);

  let response;
  try {
    response = await fetchImpl(TURNSTILE_VERIFY_URL, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body,
      signal: typeof AbortSignal?.timeout === 'function' ? AbortSignal.timeout(4000) : undefined,
    });
  } catch (_) {
    const error = new Error('Verification service temporarily unavailable. Please retry.');
    error.status = 503;
    error.code = 'unavailable';
    error.publicStatus = true;
    throw error;
  }

  const result = await response.json().catch(() => null);
  if (!response.ok || result?.success !== true) {
    const error = new Error('Bot verification failed. Please retry.');
    error.status = 403;
    error.code = 'permission-denied';
    error.publicStatus = true;
    throw error;
  }
  return { verified: true, enforced: true };
}
