/// Pure helpers for the donor screens (no Flutter / Firebase), unit-tested
/// in test/donor_logic_test.dart.
library;

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../models/blood_request_model.dart';
import '../../models/commitment_model.dart';
import '../../models/enums.dart';
import '../../models/notification_model.dart';

/// Radius choices offered in "For you" (km). Spec: starts at 5 km and can be
/// widened up to 1,000 km (inside Pakistan). The server accepts 5–1000.
const List<double> discoveryRadiiKm = [5, 10, 25, 50, 100, 250, 500, 1000];

/// Urgency filter chips: label → contract value (null = all).
const Map<String, String?> discoveryUrgencyFilters = {
  'All': null,
  'Critical': 'critical',
  'Urgent': 'urgent',
  'Normal': 'normal',
};

/// Converts a date sent by a callable into something [BloodRequestModel]
/// understands. Callables serialise Firestore Timestamps as
/// `{_seconds, _nanoseconds}` (or `{seconds, nanoseconds}`); ISO strings and
/// epoch millis pass through unchanged.
Object? normalizeServerDate(Object? v) {
  if (v is Map) {
    final s = v['_seconds'] ?? v['seconds'];
    final n = v['_nanoseconds'] ?? v['nanoseconds'] ?? 0;
    if (s is num) {
      return Timestamp(s.toInt(), n is num ? n.toInt() : 0);
    }
    return null;
  }
  return v;
}

/// One row returned by the `discoverRequests` callable.
///
/// Discovery is a redacted preview (spec 5.1 step 5): only blood group,
/// urgency, units, hospital name/city, rounded coordinates, approximate
/// distance and dates. Patient and requester details are only available
/// after accepting, so any such keys are dropped here even if present.
class DiscoveredRequest {
  DiscoveredRequest(this.request, this.distanceKm, {this.hospitalCity});

  final BloodRequestModel request;

  /// Approximate distance from the donor (server-computed), if known.
  final double? distanceKm;

  /// City / area of the hospital, when the server knows it.
  final String? hospitalCity;

  static const _dateKeys = ['createdAt', 'updatedAt', 'requiredBy'];

  /// Keys that must never come from discovery (privacy before acceptance).
  static const privateKeys = [
    'patientName',
    'patientAge',
    'patientGender',
    'notes',
    'hospitalAddress',
    'requesterName',
    'requesterId',
    'contactPhone',
  ];

  factory DiscoveredRequest.fromMap(Map<String, dynamic> raw) {
    final m = Map<String, dynamic>.from(raw);
    for (final k in privateKeys) {
      m.remove(k);
    }
    for (final k in _dateKeys) {
      if (m.containsKey(k)) m[k] = normalizeServerDate(m[k]);
    }
    final id = (m['id'] ?? m['requestId'] ?? '').toString();
    final d = m['distanceKm'];
    final city = m['hospitalCity'];
    return DiscoveredRequest(
      BloodRequestModel.fromMap(m, id),
      d is num ? d.toDouble() : null,
      hospitalCity: city is String && city.trim().isNotEmpty ? city.trim() : null,
    );
  }
}

/// "3.4 km" / "<1 km" / "" (unknown).
String formatDistance(double? km) {
  if (km == null) return '';
  if (km < 1) return '<1 km away';
  return km < 10
      ? '${km.toStringAsFixed(1)} km away'
      : '${km.round()} km away';
}

/// Short label for a commitment status chip.
String commitmentStatusLabel(CommitmentStatus s) {
  switch (s) {
    case CommitmentStatus.accepted:
      return 'Accepted';
    case CommitmentStatus.agreed:
      return 'Agreed to donate';
    case CommitmentStatus.awaitingConfirmation:
      return 'Waiting for confirmation';
    case CommitmentStatus.completed:
      return 'Donation confirmed';
    case CommitmentStatus.declined:
      return 'Declined';
    case CommitmentStatus.withdrawn:
      return 'Withdrawn';
    case CommitmentStatus.released:
      return 'Released';
  }
}

/// What the donor should do next for an active commitment.
String commitmentNextStep(CommitmentStatus s) {
  switch (s) {
    case CommitmentStatus.accepted:
      return 'Call the requester, then tap "I agree to donate".';
    case CommitmentStatus.agreed:
      return 'Go to the hospital. Tap "I\'m ready" when you are there.';
    case CommitmentStatus.awaitingConfirmation:
      return 'The requester will confirm once the blood is received.';
    case CommitmentStatus.completed:
      return 'Thank you! Your donation was confirmed.';
    case CommitmentStatus.declined:
    case CommitmentStatus.withdrawn:
    case CommitmentStatus.released:
      return 'This commitment is closed.';
  }
}

/// 0..3 position in the accepted → agreed → ready → completed flow, or -1
/// for closed (declined / withdrawn / released) commitments.
int commitmentStep(CommitmentStatus s) {
  switch (s) {
    case CommitmentStatus.accepted:
      return 0;
    case CommitmentStatus.agreed:
      return 1;
    case CommitmentStatus.awaitingConfirmation:
      return 2;
    case CommitmentStatus.completed:
      return 3;
    case CommitmentStatus.declined:
    case CommitmentStatus.withdrawn:
    case CommitmentStatus.released:
      return -1;
  }
}

/// The donor's single active commitment (the server allows at most one).
/// [commitments] is newest first, as streamed.
CommitmentModel? activeCommitment(List<CommitmentModel> commitments) {
  for (final c in commitments) {
    if (c.isActive) return c;
  }
  return null;
}

/// Label for a donation's status.
String donationStatusLabel(DonationStatus s) {
  switch (s) {
    case DonationStatus.accepted:
      return 'In progress';
    case DonationStatus.completed:
      return 'Confirmed';
    case DonationStatus.cancelled:
      return 'Cancelled';
    case DonationStatus.disputed:
      return 'Under review';
  }
}

/// "Good morning" etc. for the local hour.
String greetingFor(DateTime now) {
  final h = now.hour;
  if (h < 12) return 'Good morning';
  if (h < 17) return 'Good afternoon';
  return 'Good evening';
}

/// First word of a name, or "there" when empty.
String firstName(String name) {
  final t = name.trim();
  if (t.isEmpty) return 'there';
  return t.split(RegExp(r'\s+')).first;
}

int unreadCount(List<NotificationModel> items) =>
    items.where((n) => !n.read).length;

/// Profile photo limit from storage.rules.
const int maxAvatarBytes = 5 * 1024 * 1024;

/// Content type for an avatar file name; null if not an accepted image.
String? avatarContentType(String fileName) {
  final n = fileName.toLowerCase();
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.heic')) return 'image/heic';
  return null;
}

/// Error message for a picked avatar, or null if it can be uploaded.
String? validateAvatar({required int bytes, required String fileName}) {
  if (avatarContentType(fileName) == null) {
    return 'Please choose a JPG or PNG photo.';
  }
  if (bytes <= 0) return 'That photo could not be read.';
  if (bytes >= maxAvatarBytes) return 'Photo must be smaller than 5 MB.';
  return null;
}

/// Whether two optional strings differ after trimming (unsaved changes).
bool trimmedChanged(String? a, String? b) =>
    (a ?? '').trim() != (b ?? '').trim();
