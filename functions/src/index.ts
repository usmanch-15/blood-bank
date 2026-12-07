/**
 * Blood Connect Cloud Functions (v2 API, region asia-south1).
 * Binding API: docs/DATA_CONTRACT.md "v2 — Cloud Functions API" and
 * lib/services/functions_service.dart.
 */
import { setGlobalOptions } from 'firebase-functions/v2';
import { REGION } from './lib/admin';
import { enforceAppCheck } from './lib/appCheck';

// enforceAppCheck applies to every callable; false unless ENFORCE_APP_CHECK=true.
setGlobalOptions({ region: REGION, maxInstances: 10, enforceAppCheck: enforceAppCheck() });

export { acceptRequest, declineRequest, updateCommitment, discoverRequests } from './callables/donor';
export { findDonors, inviteDonor, releaseDonor, confirmDonation, closeRequest } from './callables/receiver';
export { syncMyEmail } from './callables/profile';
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
  adminGetUserContact,
  adminUpdateUser,
  adminBackfillPublicProfiles,
} from './callables/adminPanel';
export { deleteAccount, exportMyData } from './callables/account';
// v5 — Privacy hardening (DATA_CONTRACT.md).
export { getRequestPreview } from './callables/requestPreview';
export { submitReport } from './callables/reports';
export { onUserWrittenPublicProfile } from './triggers/publicProfile';
export { onCommitmentWrittenSosMirror, onDonationCreatedAudit } from './triggers/privacyMirrors';
export { createBloodRequest } from './callables/requests';
export { markDonorNotReady } from './callables/notReady';
export {
  verifyCertificate,
  verifyCertificateHttp,
  acknowledgeDonation,
  disputeDonation,
  adminResolveDispute,
} from './callables/donations';
export { manageRewardItem, redeemReward, adminUpdateRedemption } from './callables/rewards';
export { onRequestCreated, onRequestReviewed, onRequestCancelled, onCommitmentEndedDonation } from './triggers/requests';
export { onNotificationCreated } from './triggers/notifications';
export {
  markConversationRead,
  blockUser,
  unblockUser,
  reportConversation,
  sharePhoneNumber,
} from './callables/chat';
export { onCommitmentWrittenChat, onRequestClosedChat, onChatMessageCreated } from './triggers/chat';
export { createVoiceCallSession, getVoiceCallToken, updateVoiceCallSession } from './callables/calls';
export { expireVoiceCalls, onRequestClosedCalls, onConversationClosedCalls } from './triggers/calls';
export { startPreAcceptChat, onDeclineClosePreAcceptChat } from './callables/preAcceptChat';
export { updateTravelStatus } from './callables/travel';
export { onCommitmentWrittenTravel, onRequestClosedTravel } from './triggers/travel';
export {
  expireRequests,
  escalateEmergencyReviews,
  dailyEligibilityCheck,
  sosWidenRadius,
} from './triggers/schedules';
export { createAppointment, cancelAppointment } from './callables/appointments';
export { appointmentReminders } from './triggers/appointments';
export { manageHospital, suggestHospital, manageBloodDrive } from './callables/hospitals';
