import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../constants/app_constants.dart';
import '../models/user_model.dart';
import 'app_mode_service.dart';
import 'push_service.dart';

/// Error with a message that is safe to show to the user.
class AuthFailure implements Exception {
  final String message;
  final String? code;
  const AuthFailure(this.message, {this.code});

  @override
  String toString() => message;
}

/// Outcome of [AuthService.checkSession].
enum SessionState {
  /// No user, or the user was signed out (suspended / deleted / no profile).
  signedOut,

  /// User and profile verified with the server.
  active,

  /// Signed in, but the server could not be reached; [SessionResult.user]
  /// may come from the local cache or be null.
  offline,
}

class SessionResult {
  final SessionState state;
  final UserModel? user;

  /// Why the user was signed out, if they were.
  final String? message;

  const SessionResult(this.state, {this.user, this.message});
}

/// Firebase Auth + the `users/{uid}` profile lifecycle.
class AuthService {
  AuthService({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  /// Set while sign-up is writing the profile, so a session check triggered
  /// by the auth state change waits instead of seeing a "missing" profile.
  static Future<void>? _pendingSignUp;

  /// Why the last session check signed the user out. The login screen shows
  /// it once and clears it. Set *before* signing out to avoid a race with
  /// the auth state stream.
  static String? forcedSignOutMessage;

  Future<SessionResult> _forceSignOut(String message) async {
    forcedSignOutMessage = message;
    await signOut();
    return SessionResult(SessionState.signedOut, message: message);
  }

  User? get currentUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _firestore.collection(AppConstants.usersCollection).doc(uid);

  DocumentReference<Map<String, dynamic>> _contactDoc(String uid) =>
      _userDoc(uid).collection('private').doc('contact');

  // ------------------------------------------------------------------ sign up

  /// Creates the Auth user, writes `users/{uid}` and
  /// `users/{uid}/private/contact`, and sends a verification email
  /// (non-blocking). If the profile write fails the Auth user is deleted.
  Future<User> signUp({
    required String name,
    required String email,
    required String password,
    required String phone, // normalized +923XXXXXXXXX
    String? cnic, // normalized 13 digits
    required String bloodGroup,
    required bool isDonor,
    required bool isReceiver,
  }) async {
    final completer = Completer<void>();
    _pendingSignUp = completer.future;
    try {
      final UserCredential cred;
      try {
        cred = await _auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        throw AuthFailure(messageFor(e.code), code: e.code);
      }
      final user = cred.user!;

      try {
        final batch = _firestore.batch();
        batch.set(
          _userDoc(user.uid),
          UserModel.newUserDoc(
            uid: user.uid,
            email: email,
            name: name,
            bloodGroup: bloodGroup,
            isDonor: isDonor,
            isReceiver: isReceiver,
          ),
        );
        batch.set(
          _contactDoc(user.uid),
          UserContact(phone: phone, cnic: cnic).toMap(),
        );
        await batch.commit();
      } catch (e) {
        debugPrint('AuthService: profile write failed, rolling back');
        try {
          await user.delete();
        } catch (_) {
          // Ignore: we still sign out below.
        }
        await _auth.signOut();
        throw const AuthFailure(
          'We could not create your profile. Please check your connection '
          'and try again.',
          code: 'profile-write-failed',
        );
      }

      unawaited(user.updateDisplayName(name).catchError((_) {}));
      unawaited(
        user.sendEmailVerification().catchError((_) {
          debugPrint('AuthService: verification email not sent');
        }),
      );
      return user;
    } finally {
      completer.complete();
      _pendingSignUp = null;
    }
  }

  // ------------------------------------------------------------------ sign in

  Future<User> signIn({required String email, required String password}) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = cred.user!;
      unawaited(_touchLastLogin(user.uid));
      return user;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(messageFor(e.code), code: e.code);
    }
  }

  Future<void> _touchLastLogin(String uid) async {
    try {
      await _userDoc(uid).update({'lastLoginAt': FieldValue.serverTimestamp()});
    } catch (_) {
      debugPrint('AuthService: lastLoginAt not updated');
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      // Don't reveal whether an account exists.
      if (e.code == 'user-not-found') return;
      throw AuthFailure(messageFor(e.code), code: e.code);
    }
  }

  Future<void> sendEmailVerification() async {
    final user = _auth.currentUser;
    if (user == null || user.emailVerified) return;
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(messageFor(e.code), code: e.code);
    }
  }

  /// Signs out and forgets the saved donor/receiver mode.
  Future<void> signOut() async {
    await AppModeService.clearMode();
    // Remove this device's push token while the owner can still write it.
    await PushService.instance.stopForCurrentUser();
    await _auth.signOut();
  }

  // ---------------------------------------------------------------- session

  /// Verifies the signed-in user on app start.
  ///
  /// Signs out if the Auth account is gone/disabled, the profile doc does
  /// not exist, or `accountStatus == 'suspended'`. Network errors never sign
  /// the user out.
  Future<SessionResult> checkSession() async {
    final pending = _pendingSignUp;
    if (pending != null) await pending;

    final user = _auth.currentUser;
    if (user == null) return const SessionResult(SessionState.signedOut);

    try {
      await user.reload();
    } on FirebaseAuthException catch (e) {
      const fatal = {
        'user-not-found',
        'user-disabled',
        'user-token-expired',
        'invalid-user-token',
      };
      if (fatal.contains(e.code)) {
        return _forceSignOut(messageFor(e.code));
      }
      // network-request-failed etc.: keep the session.
    } catch (_) {
      // Unknown/network error: keep the session.
    }

    final uid = _auth.currentUser?.uid;
    if (uid == null) return const SessionResult(SessionState.signedOut);

    DocumentSnapshot<Map<String, dynamic>> doc;
    try {
      doc = await _userDoc(uid).get();
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        return _forceSignOut('Your session has expired. Please sign in again.');
      }
      return const SessionResult(SessionState.offline);
    } catch (_) {
      return const SessionResult(SessionState.offline);
    }

    if (!doc.exists) {
      if (doc.metadata.isFromCache) {
        return const SessionResult(SessionState.offline);
      }
      return _forceSignOut(
        'Your profile could not be found. Please sign up '
        'again or contact support.',
      );
    }

    final model = UserModel.fromSnapshot(doc);
    if (model.isSuspended) {
      return _forceSignOut(
        'Your account has been suspended. Please contact support.',
      );
    }
    if (doc.metadata.isFromCache) {
      return SessionResult(SessionState.offline, user: model);
    }
    unawaited(_touchLastLogin(uid));
    return SessionResult(SessionState.active, user: model);
  }

  // -------------------------------------------------------------- phone OTP

  /// Starts phone verification for the signed-in user.
  ///
  /// [onCodeSent] receives the verificationId and a resend token.
  /// On Android auto-retrieval the credential is linked automatically and
  /// [onAutoVerified] is called.
  Future<void> verifyPhone({
    required String phone,
    int? forceResendingToken,
    required void Function(String verificationId, int? resendToken) onCodeSent,
    required void Function(String message) onFailed,
    void Function()? onAutoVerified,
  }) async {
    await _auth.verifyPhoneNumber(
      phoneNumber: phone,
      forceResendingToken: forceResendingToken,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (credential) async {
        try {
          await _linkPhoneCredential(credential);
          onAutoVerified?.call();
        } on AuthFailure catch (e) {
          onFailed(e.message);
        }
      },
      verificationFailed: (e) => onFailed(messageFor(e.code)),
      codeSent: onCodeSent,
      codeAutoRetrievalTimeout: (_) {},
    );
  }

  /// Confirms the SMS code and links the phone to the current user.
  Future<void> confirmPhoneCode({
    required String verificationId,
    required String smsCode,
  }) {
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode,
    );
    return _linkPhoneCredential(credential);
  }

  Future<void> _linkPhoneCredential(PhoneAuthCredential credential) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw const AuthFailure('Please sign in again to verify your phone.');
    }
    try {
      await user.linkWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'provider-already-linked') {
        await user.updatePhoneNumber(credential);
      } else {
        throw AuthFailure(messageFor(e.code), code: e.code);
      }
    }
    try {
      // Refresh the ID token so Firestore rules see the phone_number claim.
      await user.getIdToken(true);
      await _contactDoc(
        user.uid,
      ).set({'phoneVerified': true}, SetOptions(merge: true));
    } catch (_) {
      throw const AuthFailure(
        'Phone verified, but we could not save it. Please try again.',
      );
    }
  }

  // --------------------------------------------------------------- profile

  Future<UserModel?> getUserData(String uid) async {
    final doc = await _userDoc(uid).get();
    if (!doc.exists) return null;
    return UserModel.fromSnapshot(doc);
  }

  Future<UserContact?> getContact(String uid) async {
    final doc = await _contactDoc(uid).get();
    final data = doc.data();
    return data == null ? null : UserContact.fromMap(data);
  }

  /// Writes `users/{uid}/private/contact`. [phone] must be normalized
  /// (+923XXXXXXXXX); [cnic] 13 digits or null. `phoneVerified` stays true
  /// only if the phone is the one linked to the Auth account; otherwise the
  /// caller should run phone OTP verification.
  Future<void> updateContact(
    String uid, {
    required String phone,
    String? cnic,
  }) {
    final verified = _auth.currentUser?.phoneNumber == phone;
    return _contactDoc(uid).set(
      UserContact(phone: phone, cnic: cnic, phoneVerified: verified).toMap(),
    );
  }

  Future<void> updateUserData(String uid, Map<String, dynamic> data) =>
      _userDoc(uid).update(data);

  // ---------------------------------------------------------------- errors

  /// Maps Firebase Auth error codes to friendly messages.
  static String messageFor(String code) {
    switch (code) {
      case 'invalid-email':
        return 'That email address is not valid.';
      case 'user-disabled':
        return 'This account has been disabled. Please contact support.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account already exists with this email. Try signing in.';
      case 'weak-password':
        return 'Please choose a stronger password.';
      case 'operation-not-allowed':
        return 'This sign-in method is not enabled.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait a few minutes and try again.';
      case 'network-request-failed':
        return 'No internet connection. Please check your network.';
      case 'requires-recent-login':
        return 'Please sign in again to continue.';
      case 'user-token-expired':
      case 'invalid-user-token':
        return 'Your session has expired. Please sign in again.';
      case 'invalid-phone-number':
        return 'That phone number is not valid.';
      case 'invalid-verification-code':
        return 'The code is incorrect. Please check and try again.';
      case 'invalid-verification-id':
      case 'session-expired':
      case 'code-expired':
        return 'The code has expired. Please request a new one.';
      case 'quota-exceeded':
        return 'SMS limit reached. Please try again later.';
      case 'credential-already-in-use':
      case 'account-exists-with-different-credential':
        return 'This phone number is already linked to another account.';
      case 'missing-email':
        return 'Please enter your email.';
      default:
        return 'Something went wrong. Please try again.';
    }
  }
}
