import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'auth_service.dart';
import 'functions_service.dart';

/// Account self-service (spec 6.1): change password / email with
/// re-authentication, export my data, delete my account.
///
/// Server side: `exportMyData` and `deleteAccount` callables
/// (functions/src/callables/account.ts, docs/DATA_CONTRACT.md v3).
class AccountService {
  AccountService({FirebaseFunctions? functions, FirebaseAuth? auth})
      : _fn = functions ??
            FirebaseFunctions.instanceFor(region: FunctionsService.region),
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFunctions _fn;
  final FirebaseAuth _auth;

  /// Typed confirmation the server requires for [deleteAccount].
  static const String deleteConfirmation = 'DELETE';

  User get _user {
    final u = _auth.currentUser;
    if (u == null) throw const AuthFailure('Please sign in to continue.');
    return u;
  }

  /// Re-authenticates the signed-in user with their current password.
  Future<void> reauthenticate(String currentPassword) async {
    final user = _user;
    final email = user.email;
    if (email == null || email.isEmpty) {
      throw const AuthFailure('This account has no email password to confirm.');
    }
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: currentPassword),
      );
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(AuthService.messageFor(e.code), code: e.code);
    }
  }

  /// Re-auths, then sets a new password.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await reauthenticate(currentPassword);
    try {
      await _user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(AuthService.messageFor(e.code), code: e.code);
    }
  }

  /// Re-auths, then emails a verification link to [newEmail]. The address
  /// changes only after the link is opened (Firebase `verifyBeforeUpdateEmail`).
  Future<void> changeEmail({
    required String currentPassword,
    required String newEmail,
  }) async {
    await reauthenticate(currentPassword);
    try {
      await _user.verifyBeforeUpdateEmail(newEmail);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(AuthService.messageFor(e.code), code: e.code);
    }
  }

  Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
    try {
      final res = await _fn.httpsCallable(name).call<Object?>(data);
      final out = res.data;
      return out is Map ? Map<String, dynamic>.from(out) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      throw ServerActionException(
          e.code, e.message ?? 'Something went wrong. Please try again.');
    }
  }

  /// Everything stored about the caller (profile, private contact, requests,
  /// commitments, donations, reports) as a JSON-compatible map.
  Future<Map<String, dynamic>> exportMyData() => _call('exportMyData', {});

  /// Pretty-printed JSON of [data] for the downloaded file.
  static String prettyJson(Map<String, dynamic> data) =>
      const JsonEncoder.withIndent('  ').convert(data);

  /// File name for an export taken at [now], e.g. blood-connect-data-2026-12-05.json
  static String exportFileName(DateTime now) {
    String two(int v) => v.toString().padLeft(2, '0');
    return 'blood-connect-data-${now.year}-${two(now.month)}-${two(now.day)}.json';
  }

  /// Re-auths with [currentPassword], then permanently deletes the account
  /// server-side (requests anonymised, open ones closed, Auth user removed).
  Future<void> deleteAccount({required String currentPassword}) async {
    await reauthenticate(currentPassword);
    // Fresh token so the server sees the recent auth_time.
    await _user.getIdToken(true);
    await _call('deleteAccount', {'confirm': deleteConfirmation});
  }
}
