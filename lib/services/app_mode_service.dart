import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_constants.dart';
import '../models/enums.dart';

export '../models/enums.dart' show AppMode;

/// Navigation helpers for the local [AppMode] (defined in models/enums.dart).
extension AppModeX on AppMode {
  /// Named route of the mode's dashboard.
  String get route => this == AppMode.donor ? '/donor' : '/receiver';

  AppMode get other => this == AppMode.donor ? AppMode.receiver : AppMode.donor;
}

AppMode? _modeFromValue(String? value) {
  for (final m in AppMode.values) {
    if (m.value == value) return m;
  }
  return null;
}

/// Persists the donor/receiver mode and switches between dashboards.
///
/// Usage from any screen (e.g. a "Switch mode" button in an AppBar):
/// ```dart
/// await AppModeService.switchMode(context); // toggles donor <-> receiver
/// await AppModeService.switchMode(context, to: AppMode.receiver);
/// ```
class AppModeService {
  AppModeService._();

  static const String _prefsKey = 'app_mode';

  /// The saved mode, or null if the user has never picked one.
  static Future<AppMode?> getMode() async {
    final prefs = await SharedPreferences.getInstance();
    return _modeFromValue(prefs.getString(_prefsKey));
  }

  /// Saves [mode] locally and marks the signed-in user as donor/receiver in
  /// `users/{uid}` (isDonor / isReceiver set to true, never cleared).
  /// The local save always happens; a failed Firestore write is rethrown.
  static Future<void> setMode(AppMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, mode.value);

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await FirebaseFirestore.instance
        .collection(AppConstants.usersCollection)
        .doc(user.uid)
        .update({mode == AppMode.donor ? 'isDonor' : 'isReceiver': true});
  }

  /// Removes the saved mode (called on sign-out).
  static Future<void> clearMode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }

  /// Saves [to] (or the opposite of the current mode) and replaces the whole
  /// navigation stack with that mode's dashboard.
  static Future<void> switchMode(BuildContext context, {AppMode? to}) async {
    final navigator = Navigator.of(context);
    final target = to ?? ((await getMode())?.other ?? AppMode.donor);
    try {
      await setMode(target);
    } catch (e) {
      // Local mode is saved; the profile flag can be retried later.
      debugPrint('AppModeService: profile flag update failed');
    }
    navigator.pushNamedAndRemoveUntil(target.route, (_) => false);
  }
}
