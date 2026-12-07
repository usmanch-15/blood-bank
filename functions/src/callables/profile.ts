/**
 * syncMyEmail (REAUDIT B6): after an email change (verifyBeforeUpdateEmail
 * link), Firebase Auth holds the new address but users/{uid}.email is not
 * client-writable. The app calls this on session check / sign-in; the server
 * copies the Auth email into the profile when they differ.
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { getAuth } from 'firebase-admin/auth';
import { col, REGION } from '../lib/admin';
import { payload } from '../lib/guard';

/** New email to store, or null when nothing should change. */
export function emailToSync(authEmail: unknown, storedEmail: unknown): string | null {
  if (typeof authEmail !== 'string' || !authEmail.trim()) return null;
  const next = authEmail.trim();
  return storedEmail === next ? null : next;
}

export const syncMyEmail = onCall({ region: REGION }, async (req) => {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Please sign in to continue.');
  payload(req.data ?? {}, []);
  const ref = col.users().doc(uid);
  const [authUser, snap] = await Promise.all([getAuth().getUser(uid), ref.get()]);
  if (!snap.exists) return { email: authUser.email ?? null, updated: false };
  const next = emailToSync(authUser.email, snap.get('email'));
  if (next === null) return { email: snap.get('email') ?? null, updated: false };
  await ref.update({
    email: next,
    ...(snap.get('emailLower') !== undefined ? { emailLower: next.toLowerCase() } : {}),
    emailSyncedAt: FieldValue.serverTimestamp(),
  });
  return { email: next, updated: true };
});
