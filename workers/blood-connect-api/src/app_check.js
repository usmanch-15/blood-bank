import { createRemoteJWKSet, jwtVerify } from 'jose';

const APP_CHECK_JWKS_URL = 'https://firebaseappcheck.googleapis.com/v1/jwks';
let cachedJwks = null;

function jwks() {
  if (!cachedJwks) {
    cachedJwks = createRemoteJWKSet(new URL(APP_CHECK_JWKS_URL));
  }
  return cachedJwks;
}

/**
 * Verifies a Firebase App Check JWT (`X-Firebase-AppCheck`) when `env.ENFORCE_APP_CHECK === 'true'`.
 * Skips cleanly when `ENFORCE_APP_CHECK` is disabled so unconfigured dev/emulator builds keep running.
 */
export async function verifyAppCheckIfConfigured(token, env = {}, verifier = jwtVerify) {
  if (String(env?.ENFORCE_APP_CHECK || '').toLowerCase() !== 'true') {
    return { verified: true, enforced: false };
  }
  const projectNumber = String(env?.FIREBASE_PROJECT_NUMBER || '').trim();
  if (!projectNumber) {
    const error = new Error('App Check enforcement requires FIREBASE_PROJECT_NUMBER.');
    error.status = 503;
    error.code = 'unavailable';
    error.publicStatus = true;
    throw error;
  }
  const rawToken = typeof token === 'string' ? token.trim() : '';
  if (!rawToken) {
    const error = new Error('App attestation token required.');
    error.status = 401;
    error.code = 'unauthenticated';
    error.publicStatus = true;
    throw error;
  }
  try {
    const keySource = verifier === jwtVerify ? jwks() : undefined;
    const { payload } = await verifier(rawToken, keySource, {
      issuer: `https://firebaseappcheck.googleapis.com/${projectNumber}`,
      audience: `projects/${projectNumber}`,
    });
    if (!payload?.sub) {
      throw new Error('Missing App Check subject claim.');
    }
    return { verified: true, enforced: true, appId: payload.sub };
  } catch (error) {
    const failure = new Error('Invalid or expired App Check token.');
    failure.status = 401;
    failure.code = 'unauthenticated';
    failure.publicStatus = true;
    throw failure;
  }
}
