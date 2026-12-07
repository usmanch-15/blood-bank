/// Pure helpers for the settings screen (unit-tested).
library;

/// Notification preference keys stored in `users/{uid}.notificationPrefs`.
///
/// The backend (functions/src/domain/workflow.ts `prefKeysFor`) mutes:
/// - `sos_alert`        when `sos` is false
/// - `new_request`      when `bloodRequests` is false
/// - `eligible_again`   when `rewards` or legacy `donationUpdates` is false
/// - `admin_broadcast`  when `announcements` or legacy `bloodDrives` is false
/// Transactional notifications (your own requests/commitments) always arrive.
class NotificationPrefKeys {
  NotificationPrefKeys._();
  static const String enabled = 'enabled';
  static const String sos = 'sos';
  static const String bloodRequests = 'bloodRequests';
  static const String rewards = 'rewards';
  static const String announcements = 'announcements';

  /// Categories shown as individual switches, in display order.
  static const List<String> categories = [
    sos,
    bloodRequests,
    rewards,
    announcements,
  ];

  /// Legacy keys (written at sign-up) kept in sync with the new ones.
  static const Map<String, String> legacyAlias = {
    rewards: 'donationUpdates',
    announcements: 'bloodDrives',
  };
}

/// Effective value of a category (missing = on, legacy alias respected).
bool prefValue(Map<String, bool> prefs, String key) {
  if (prefs[key] == false) return false;
  final legacy = NotificationPrefKeys.legacyAlias[key];
  if (legacy != null && prefs[legacy] == false && !prefs.containsKey(key)) {
    return false;
  }
  return true;
}

/// Master switch: on unless explicitly disabled.
bool prefsEnabled(Map<String, bool> prefs) =>
    prefs[NotificationPrefKeys.enabled] != false;

/// The full map to write after toggling [key] to [value].
///
/// Turning the master off also turns every category off; turning it back on
/// restores every category to on. Server side (onNotificationCreated /
/// domain/notificationPrefs.ts) `enabled == false` blocks every push except
/// incoming voice calls; inbox documents are still written.
/// Legacy alias keys always mirror their new key.
Map<String, bool> updatedPrefs(
    Map<String, bool> current, String key, bool value) {
  final out = <String, bool>{
    NotificationPrefKeys.enabled: prefsEnabled(current),
    for (final k in NotificationPrefKeys.categories) k: prefValue(current, k),
  };
  if (key == NotificationPrefKeys.enabled) {
    out[NotificationPrefKeys.enabled] = value;
    for (final k in NotificationPrefKeys.categories) {
      out[k] = value;
    }
  } else {
    out[key] = value;
    if (value) out[NotificationPrefKeys.enabled] = true;
    if (NotificationPrefKeys.categories.every((k) => out[k] == false)) {
      out[NotificationPrefKeys.enabled] = false;
    }
  }
  NotificationPrefKeys.legacyAlias.forEach((k, legacy) => out[legacy] = out[k]!);
  return out;
}

/// Fields to write when "Share my location" changes. Turning it off clears
/// the stored approximate coordinates.
Map<String, Object?> shareLocationUpdate(bool share,
    {double? approxLat, double? approxLng}) {
  if (!share) return {'shareLocation': false, 'approxLat': null, 'approxLng': null};
  return {
    'shareLocation': true,
    if (approxLat != null && approxLng != null) ...{
      'approxLat': approxLat,
      'approxLng': approxLng,
    },
  };
}
