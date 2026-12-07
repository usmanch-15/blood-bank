/**
 * Personal-data purge shared by deleteAccount (self) and adminDeleteUser
 * (DATA_CONTRACT "v5 — Privacy hardening", REAUDIT S2).
 *
 * Removes or anonymises everything that identifies the user and is not
 * another user's record: verification evidence (Storage + docs), chat
 * participation (closed + anonymised, shared phone removed), public profile,
 * live locations, devices, notifications, private contact and the profile
 * doc. Donations, commitments and misuse reports are kept (other users'
 * records; they hold only ids and display names).
 */
import { FieldValue, QueryDocumentSnapshot } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { logger } from 'firebase-functions/v2';
import { col, db } from '../lib/admin';

/** Name written over the user's name wherever it is kept for others. */
export const DELETED_USER_NAME = 'Deleted user';

/** Storage prefixes that only ever hold this user's uploads. */
export function userStoragePrefixes(uid: string): string[] {
  return [`users/${uid}/`, `verification/${uid}/`];
}

/** Message types that carry the user's personal data (phone / photo). */
export const PERSONAL_MESSAGE_TYPES = ['phone_share', 'image'];

/** A chat photo path the user may have uploaded (chat/{conversationId}/{file}). */
export function isChatPhotoPath(path: unknown, conversationId: string): path is string {
  return typeof path === 'string' && path.startsWith(`chat/${conversationId}/`) && !path.includes('..');
}

function storageAvailable(): boolean {
  return !(process.env.FUNCTIONS_EMULATOR === 'true' && !process.env.FIREBASE_STORAGE_EMULATOR_HOST);
}

async function deleteDocs(docs: QueryDocumentSnapshot[]): Promise<void> {
  for (let i = 0; i < docs.length; i += 400) {
    const batch = db.batch();
    for (const d of docs.slice(i, i + 400)) batch.delete(d.ref);
    await batch.commit();
  }
}

export interface PurgeResult {
  conversationsClosed: number;
  verificationRequestsDeleted: number;
  liveLocationsDeleted: number;
  storagePrefixesCleared: number;
  chatFilesDeleted: number;
}

/**
 * Deletes / anonymises the user's personal data. Does NOT touch requests or
 * commitments (callers handle those with their own notifications) and does
 * not delete the Auth user. Idempotent.
 */
export async function purgeUserData(uid: string): Promise<PurgeResult> {
  // Chats: anonymise, close, drop the user's shared phone number.
  const chatFiles: string[] = [];
  const convs = await db.collection('conversations').where('participants', 'array-contains', uid).get();
  for (const c of convs.docs) {
    await c.ref.update({
      [`participantNames.${uid}`]: DELETED_USER_NAME,
      [`sharedPhones.${uid}`]: FieldValue.delete(),
      closed: true,
      closedReason: 'account_deleted',
    });
    // The user's shared phone numbers and chat photos (file + message).
    const sent = await c.ref.collection('messages').where('senderId', '==', uid).get();
    const personal = sent.docs.filter((m) => PERSONAL_MESSAGE_TYPES.includes(m.get('type')));
    for (const m of personal) {
      const path = m.get('imagePath');
      if (isChatPhotoPath(path, c.id)) chatFiles.push(path);
    }
    await deleteDocs(personal);
  }

  // Verification evidence: docs (Storage files below).
  const verifications = await db.collection('verification_requests').where('userId', '==', uid).get();
  await deleteDocs(verifications.docs);

  // Live locations where the user is the donor or the requester.
  const [liveAsDonor, liveAsRequester] = await Promise.all([
    db.collection('live_locations').where('donorId', '==', uid).get(),
    db.collection('live_locations').where('requesterId', '==', uid).get(),
  ]);
  await deleteDocs([...liveAsDonor.docs, ...liveAsRequester.docs]);

  const notifications = await col.notifications().where('userId', '==', uid).get();
  await deleteDocs(notifications.docs);

  const batch = db.batch();
  batch.delete(col.users().doc(uid).collection('private').doc('contact'));
  batch.delete(col.users().doc(uid));
  batch.delete(db.collection('public_profiles').doc(uid));
  batch.delete(col.device(uid));
  await batch.commit();

  let cleared = 0;
  let chatFilesDeleted = 0;
  if (storageAvailable()) {
    for (const path of chatFiles) {
      try {
        await getStorage().bucket().file(path).delete({ ignoreNotFound: true });
        chatFilesDeleted++;
      } catch (e) {
        logger.warn('purgeUserData: chat photo not deleted', { uid, path, error: String(e) });
      }
    }
    for (const prefix of userStoragePrefixes(uid)) {
      try {
        await getStorage().bucket().deleteFiles({ prefix });
        cleared++;
      } catch (e) {
        // Nothing uploaded / no bucket configured. Not fatal.
        logger.warn('purgeUserData: storage cleanup skipped', { uid, prefix, error: String(e) });
      }
    }
  }
  return {
    conversationsClosed: convs.size,
    verificationRequestsDeleted: verifications.size,
    liveLocationsDeleted: liveAsDonor.size + liveAsRequester.size,
    storagePrefixesCleared: cleared,
    chatFilesDeleted,
  };
}
