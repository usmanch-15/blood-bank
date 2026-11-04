import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';

class AppFeedback {
  static Future<void> selectionHaptic() =>
      _haptic(HapticFeedback.selectionClick);

  static Future<void> confirmationHaptic() =>
      _haptic(HapticFeedback.mediumImpact);

  static Future<void> _haptic(Future<void> Function() invoke) async {
    if (kIsWeb ||
        !{
          TargetPlatform.android,
          TargetPlatform.iOS,
        }.contains(defaultTargetPlatform)) {
      return;
    }

    try {
      await invoke();
    } on PlatformException catch (error, stackTrace) {
      debugPrint('Haptic feedback unavailable: $error');
      debugPrintStack(stackTrace: stackTrace);
    } on MissingPluginException catch (error, stackTrace) {
      debugPrint('Haptic feedback unavailable: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  static String message(Object error) {
    if (error is TimeoutException) {
      return 'The request timed out. Check your connection and try again.';
    }
    if (error is FirebaseException) {
      switch (error.code) {
        case 'not-found':
          return 'This service or record is currently unavailable. Please retry later or contact support.';
        case 'internal':
        case 'unknown':
          return 'We could not complete this request. Please try again shortly.';
        case 'unavailable':
        case 'network-request-failed':
          return 'Connection unavailable. Check your internet and retry.';
        case 'permission-denied':
          return 'Your account cannot perform this action. Sign in again or contact the administrator.';
        case 'requires-recent-login':
          return 'Please sign in again before this security change.';
        default:
          final message = error.message;
          if (message == null || message.contains('#0') || message.contains('package:') || message.length > 300) {
            return 'The request failed. Please try again.';
          }
          return message;
      }
    }
    final raw = error.toString();
    if (raw.contains('firebase_functions/internal') ||
        raw.contains('firebase_functions: internal')) {
      return 'Blood request service is not available yet. Please try again after the Firebase backend is enabled.';
    }
    return raw
        .replaceFirst('Exception: ', '')
        .replaceFirst('Bad state: ', '');
  }

  static void error(BuildContext context, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message(error)),
        backgroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }
}
