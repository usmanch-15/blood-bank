/// Pure mapping from a notification's `type` + `data` to where a tap should
/// go. Shared by the inbox and push-notification taps (PushService).
/// Types come from docs/DATA_CONTRACT.md (v2).
library;

enum NotificationDestination {
  /// RequestTrackingScreen(requestId)
  request,

  /// SOS status screen (sosId), falling back to the linked request.
  sos,

  /// Donor eligibility screen.
  eligibility,

  /// Donor donation history.
  history,

  /// ChatScreen(conversationId)
  chat,

  /// CallHistoryScreen (missed calls, v4).
  calls,

  /// MyReportsScreen (`report_update`).
  reports,

  /// Verification upload / status screen (`verification_update`).
  verification,

  /// RewardsScreen (`redemption_update`).
  rewards,

  /// Nothing to open (e.g. admin broadcast) — just mark read.
  none,
}

class NotificationTarget {
  const NotificationTarget(
    this.destination, {
    this.requestId,
    this.sosId,
    this.conversationId,
  });

  final NotificationDestination destination;
  final String? requestId;
  final String? sosId;
  final String? conversationId;

  @override
  String toString() =>
      'NotificationTarget($destination, requestId: $requestId, sosId: $sosId)';
}

String? _str(Object? v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

/// Legacy notification types that carried a request id in `relatedId`.
const Set<String> _legacyRequestTypes = {'blood_request', 'commitment', 'sos'};

NotificationTarget notificationTargetFor(
  String type,
  Map<String, dynamic> data,
) {
  final t = type.trim().toLowerCase();
  final sosId = _str(data['sosId']);
  var requestId = _str(data['requestId']);
  if (requestId == null && _legacyRequestTypes.contains(t)) {
    requestId = _str(data['relatedId']);
  }

  if (t == 'chat_message') {
    final conversationId = _str(data['conversationId']);
    if (conversationId != null) {
      return NotificationTarget(
        NotificationDestination.chat,
        conversationId: conversationId,
        requestId: requestId,
      );
    }
  }
  if (t == 'missed_call') {
    return NotificationTarget(
      NotificationDestination.calls,
      requestId: requestId,
    );
  }
  // sos_update: owner progress ("SOS sent — N donors alerted").
  if (t == 'sos_alert' || t == 'sos' || t == 'sos_update') {
    if (sosId != null) {
      return NotificationTarget(
        NotificationDestination.sos,
        sosId: sosId,
        requestId: requestId,
      );
    }
  }
  if (t == 'eligible_again' ||
      t == 'eligibility' ||
      t == 'appointment_reminder') {
    return const NotificationTarget(NotificationDestination.eligibility);
  }
  if (t == 'report_update') {
    return const NotificationTarget(NotificationDestination.reports);
  }
  if (t == 'verification_update') {
    return const NotificationTarget(NotificationDestination.verification);
  }
  if (t == 'redemption_update') {
    return const NotificationTarget(NotificationDestination.rewards);
  }
  if (requestId != null) {
    return NotificationTarget(
      NotificationDestination.request,
      requestId: requestId,
    );
  }
  if (t == 'donation_confirmed' || t == 'donation') {
    return const NotificationTarget(NotificationDestination.history);
  }
  if (sosId != null) {
    return NotificationTarget(NotificationDestination.sos, sosId: sosId);
  }
  return const NotificationTarget(NotificationDestination.none);
}
