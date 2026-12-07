/**
 * public_profiles/{uid} — the only view of another user's profile that
 * clients may read (DATA_CONTRACT "v5 — Privacy hardening", REAUDIT S1).
 * users/{uid} is readable only by its owner and admins.
 *
 * Kept in sync by onUserWrittenPublicProfile; deleted with the user.
 * Backfill existing users with the admin callable adminBackfillPublicProfiles.
 */
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { DocumentData, FieldValue } from 'firebase-admin/firestore';
import { db, REGION } from '../lib/admin';

export interface PublicProfile {
  name: string;
  bloodGroup: string | null;
  profileImageUrl: string | null;
  verified: boolean;
  isDonor: boolean;
}

/** The public projection of a users doc. Nothing else (no email, location, status). */
export function publicProfileOf(u: DocumentData): PublicProfile {
  return {
    name: typeof u.name === 'string' ? u.name : '',
    bloodGroup: typeof u.bloodGroup === 'string' ? u.bloodGroup : null,
    profileImageUrl: typeof u.profileImageUrl === 'string' ? u.profileImageUrl : null,
    verified: u.verificationStatus === 'verified',
    isDonor: u.isDonor === true,
  };
}

export function samePublicProfile(a: PublicProfile, b: PublicProfile): boolean {
  return (
    a.name === b.name &&
    a.bloodGroup === b.bloodGroup &&
    a.profileImageUrl === b.profileImageUrl &&
    a.verified === b.verified &&
    a.isDonor === b.isDonor
  );
}

export const onUserWrittenPublicProfile = onDocumentWritten(
  { region: REGION, document: 'users/{uid}' },
  async (event) => {
    const uid = event.params.uid;
    const ref = db.collection('public_profiles').doc(uid);
    const before = event.data?.before;
    const after = event.data?.after;
    // Skip writes when nothing public changed (e.g. lastLoginAt, location).
    if (before?.exists && after?.exists && samePublicProfile(publicProfileOf(before.data()!), publicProfileOf(after.data()!))) {
      return;
    }
    // Triggers can arrive out of order (e.g. create after delete), so mirror
    // the CURRENT users doc rather than the event snapshot.
    const current = await db.collection('users').doc(uid).get();
    if (!current.exists) {
      await ref.delete();
      return;
    }
    await ref.set({ ...publicProfileOf(current.data()!), updatedAt: FieldValue.serverTimestamp() });
  },
);
