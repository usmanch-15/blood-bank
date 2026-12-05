import '../../models/blood_request_model.dart';
import '../../models/enums.dart';

/// Pure rules for the request tracking screen (no Firebase / Flutter), so
/// they can be unit-tested.

enum DonorAction { accept, agree, ready, withdraw }

/// Expired by status, or still "open" but past its deadline (the server's
/// expiry job runs every 30 min, so the UI should not wait for it).
bool isRequestExpired(BloodRequestModel r, {DateTime? now}) =>
    r.requestStatus == RequestStatus.expired ||
    (r.requestStatus.isOpen && r.isPastDeadline(now: now));

/// Whether a donor may still commit to the request.
bool isAcceptingDonors(BloodRequestModel r, {DateTime? now}) =>
    r.isDiscoverable(now: now) && r.unitsRemaining > 0;

/// Buttons to show a donor for their own commitment state.
List<DonorAction> donorActionsFor(CommitmentStatus? status,
    {required bool requestOpen}) {
  switch (status) {
    case CommitmentStatus.accepted:
      return const [DonorAction.agree, DonorAction.withdraw];
    case CommitmentStatus.agreed:
      return const [DonorAction.ready, DonorAction.withdraw];
    case CommitmentStatus.awaitingConfirmation:
      return const [DonorAction.withdraw];
    case CommitmentStatus.completed:
      return const [];
    case null:
    case CommitmentStatus.declined:
    case CommitmentStatus.withdrawn:
    case CommitmentStatus.released:
      return requestOpen ? const [DonorAction.accept] : const [];
  }
}

/// The donor may see the requester's contact phone once committed.
bool donorCanSeeContact(CommitmentStatus? status) =>
    status != null &&
    (status.isActive || status == CommitmentStatus.completed);

/// Requester may confirm "Blood received" only after the donor marked ready.
bool canConfirmReceived(CommitmentStatus s) =>
    s == CommitmentStatus.awaitingConfirmation;

/// Requester may release any donor still holding a unit.
bool canReleaseDonor(CommitmentStatus s) => s.isActive;

/// Owner may cancel while the request is open (and not yet fulfilled).
bool canCancelRequest(BloodRequestModel r) => r.requestStatus.isOpen;

String requestStatusLabel(RequestStatus s) {
  switch (s) {
    case RequestStatus.pending:
      return 'Pending';
    case RequestStatus.accepted:
      return 'Donor accepted';
    case RequestStatus.partiallyFulfilled:
      return 'Partially fulfilled';
    case RequestStatus.fulfilled:
      return 'Fulfilled';
    case RequestStatus.cancelled:
      return 'Cancelled';
    case RequestStatus.expired:
      return 'Expired';
  }
}

String commitmentStatusLabel(CommitmentStatus s) {
  switch (s) {
    case CommitmentStatus.accepted:
      return 'Accepted';
    case CommitmentStatus.agreed:
      return 'Agreed to donate';
    case CommitmentStatus.awaitingConfirmation:
      return 'Ready – awaiting your confirmation';
    case CommitmentStatus.completed:
      return 'Donation confirmed';
    case CommitmentStatus.declined:
      return 'Declined';
    case CommitmentStatus.withdrawn:
      return 'Withdrew';
    case CommitmentStatus.released:
      return 'Released';
  }
}

/// Banner text for the admin review gate, or null when none is needed.
String? reviewBannerText(ReviewStatus s) {
  switch (s) {
    case ReviewStatus.pendingReview:
      return 'Critical and urgent requests are checked by an admin before '
          'donors are alerted. You will be notified once it is approved.';
    case ReviewStatus.rejected:
      return 'An admin rejected this request. Donors will not see it.';
    case ReviewStatus.flagged:
      return 'This request was flagged by an admin and is hidden from donors.';
    case ReviewStatus.clarification:
      return 'An admin needs more information about this request. Check your '
          'notifications.';
    case ReviewStatus.approved:
    case ReviewStatus.notRequired:
      return null;
  }
}
