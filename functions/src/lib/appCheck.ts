import { defineBoolean } from 'firebase-functions/params';

/**
 * App Check enforcement for every callable (spec 7: "metrics should be
 * reviewed before enforcing App Check"). Off by default; flip with
 * ENFORCE_APP_CHECK=true in functions/.env once the App Check console shows
 * that (almost) all traffic carries valid tokens, then redeploy.
 */
export const ENFORCE_APP_CHECK = defineBoolean('ENFORCE_APP_CHECK', {
  default: false,
  description: 'Reject callable requests without a valid App Check token.',
});

/**
 * Read from the environment at load time (no deploy-time .value() warning).
 * Explicitly false unless the param is exactly "true".
 */
export function enforceAppCheck(): boolean {
  return process.env.ENFORCE_APP_CHECK === 'true';
}
