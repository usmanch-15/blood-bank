/**
 * Blood Connect Cloud Functions (v2 API, region asia-south1).
 * Binding API: docs/DATA_CONTRACT.md "v2 — Cloud Functions API" and
 * lib/services/functions_service.dart.
 */
import { setGlobalOptions } from 'firebase-functions/v2';
import { REGION } from './lib/admin';

setGlobalOptions({ region: REGION, maxInstances: 10 });

export { acceptRequest, declineRequest, updateCommitment, discoverRequests } from './callables/donor';
export { findDonors, inviteDonor, releaseDonor, confirmDonation } from './callables/receiver';
export { createSosAlert, resolveSos } from './callables/sos';
export { reviewEmergencyRequest } from './callables/admin';
export {
  adminAnalytics,
  adminSetUserStatus,
  adminDeleteUser,
  replyEmergencyClarification,
  adminRequestAction,
  submitVerification,
  reviewVerification,
  revokeVerification,
  adminUpdateReport,
  sendBroadcast,
  manageAwarenessBanner,
  recordBannerEvent,
  exportPage,
} from './callables/adminPanel';
export { deleteAccount, exportMyData } from './callables/account';
export { onRequestCreated, onRequestReviewed, onRequestCancelled } from './triggers/requests';
export { onNotificationCreated } from './triggers/notifications';
export {
  markConversationRead,
  blockUser,
  unblockUser,
  reportConversation,
  sharePhoneNumber,
} from './callables/chat';
export { onCommitmentWrittenChat, onRequestClosedChat, onChatMessageCreated } from './triggers/chat';
export {
  expireRequests,
  escalateEmergencyReviews,
  dailyEligibilityCheck,
  sosWidenRadius,
} from './triggers/schedules';
