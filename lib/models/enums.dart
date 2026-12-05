/// Enum values from docs/DATA_CONTRACT.md.
///
/// Firestore always stores [value] (lowercase snake_case). Each enum has a
/// tolerant `parse` that also accepts legacy or capitalised values written by
/// older builds, so existing documents and screens keep working.
library;

String _norm(Object? raw) =>
    (raw ?? '').toString().trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');

/// Request urgency. [weight] feeds the ranking score (weight x 100 - km).
enum Urgency {
  critical('critical', 4, 'Critical'),
  urgent('urgent', 3, 'Urgent'),
  normal('normal', 2, 'Normal'),
  low('low', 1, 'Low');

  const Urgency(this.value, this.weight, this.label);

  final String value;
  final int weight;
  final String label;

  /// Whether a new request with this urgency must be reviewed by an admin.
  bool get needsReview => this == critical || this == urgent;

  /// Maps legacy values: 'emergency', 'life_threatening', 'sos' -> critical;
  /// 'high' -> urgent; 'medium' -> normal. Unknown or empty -> normal.
  static Urgency parse(Object? raw) {
    switch (_norm(raw)) {
      case 'critical':
      case 'emergency':
      case 'life_threatening':
      case 'sos':
        return critical;
      case 'urgent':
      case 'high':
        return urgent;
      case 'low':
        return low;
      default:
        return normal;
    }
  }
}

enum RequestStatus {
  pending('pending'),
  accepted('accepted'),
  partiallyFulfilled('partially_fulfilled'),
  fulfilled('fulfilled'),
  cancelled('cancelled'),
  expired('expired');

  const RequestStatus(this.value);
  final String value;

  /// Requests a donor can still commit to.
  bool get isOpen =>
      this == pending || this == accepted || this == partiallyFulfilled;

  static const List<RequestStatus> openStatuses = [
    pending,
    accepted,
    partiallyFulfilled,
  ];

  /// Legacy: 'completed'/'closed' -> fulfilled, 'canceled' -> cancelled,
  /// 'active'/'open' -> pending. Unknown -> pending.
  static RequestStatus parse(Object? raw) {
    switch (_norm(raw)) {
      case 'accepted':
        return accepted;
      case 'partially_fulfilled':
      case 'partial':
        return partiallyFulfilled;
      case 'fulfilled':
      case 'completed':
      case 'closed':
        return fulfilled;
      case 'cancelled':
      case 'canceled':
        return cancelled;
      case 'expired':
        return expired;
      default:
        return pending;
    }
  }
}

enum ReviewStatus {
  notRequired('not_required'),
  pendingReview('pending_review'),
  approved('approved'),
  rejected('rejected'),
  flagged('flagged'),
  clarification('clarification');

  const ReviewStatus(this.value);
  final String value;

  /// Whether donors may see the request in discovery.
  bool get isVisibleToDonors => this == notRequired || this == approved;

  /// Initial review status the security rules require at create time.
  static ReviewStatus initialFor(Urgency urgency) =>
      urgency.needsReview ? pendingReview : notRequired;

  static ReviewStatus parse(Object? raw) {
    switch (_norm(raw)) {
      case 'pending_review':
      case 'pending':
        return pendingReview;
      case 'approved':
        return approved;
      case 'rejected':
        return rejected;
      case 'flagged':
        return flagged;
      case 'clarification':
      case 'needs_clarification':
        return clarification;
      default:
        return notRequired;
    }
  }
}

enum CommitmentStatus {
  accepted('accepted'),
  agreed('agreed'),
  awaitingConfirmation('awaiting_confirmation'),
  completed('completed'),
  declined('declined'),
  withdrawn('withdrawn'),
  released('released');

  const CommitmentStatus(this.value);
  final String value;

  /// Commitment still holds a unit (donor counts as "active" on the request).
  bool get isActive =>
      this == accepted || this == agreed || this == awaitingConfirmation;

  static CommitmentStatus parse(Object? raw) {
    switch (_norm(raw)) {
      case 'agreed':
        return agreed;
      case 'awaiting_confirmation':
      case 'ready':
        return awaitingConfirmation;
      case 'completed':
      case 'confirmed':
        return completed;
      case 'declined':
        return declined;
      case 'withdrawn':
        return withdrawn;
      case 'released':
        return released;
      default:
        return accepted;
    }
  }
}

enum DonationStatus {
  accepted('accepted'),
  completed('completed'),
  cancelled('cancelled'),
  disputed('disputed');

  const DonationStatus(this.value);
  final String value;

  /// Legacy donation docs had no status; they were only written on
  /// completion, so missing/unknown -> completed.
  static DonationStatus parse(Object? raw) {
    switch (_norm(raw)) {
      case 'accepted':
        return accepted;
      case 'cancelled':
      case 'canceled':
        return cancelled;
      case 'disputed':
        return disputed;
      default:
        return completed;
    }
  }
}

enum UserRole {
  user('user'),
  admin('admin');

  const UserRole(this.value);
  final String value;

  /// Legacy 'donor'/'receiver' roles map to user.
  static UserRole parse(Object? raw) => _norm(raw) == 'admin' ? admin : user;
}

enum AccountStatus {
  active('active'),
  suspended('suspended');

  const AccountStatus(this.value);
  final String value;

  static AccountStatus parse(Object? raw) =>
      _norm(raw) == 'suspended' ? suspended : active;
}

enum VerificationStatus {
  unverified('unverified'),
  pending('pending'),
  verified('verified'),
  rejected('rejected'),
  revoked('revoked');

  const VerificationStatus(this.value);
  final String value;

  static VerificationStatus parse(Object? raw) {
    final n = _norm(raw);
    for (final s in values) {
      if (s.value == n) return s;
    }
    return unverified;
  }
}

/// Local-only UI mode (never stored in Firestore).
enum AppMode {
  donor('donor'),
  receiver('receiver');

  const AppMode(this.value);
  final String value;

  static AppMode parse(Object? raw) =>
      _norm(raw) == 'receiver' ? receiver : donor;
}
