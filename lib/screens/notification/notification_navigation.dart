import 'package:flutter/material.dart';

import 'package:firebase_auth/firebase_auth.dart';

import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../communication/call_history_screen.dart';
import '../communication/chat_screen.dart';
import '../donor/donation_history_screen.dart';
import '../donor/eligibility_status_screen.dart';
import '../donor/rewards_screen.dart';
import '../donor/verification_upload_screen.dart';
import '../settings/my_reports_screen.dart';
import '../receiver/sos_status_screen.dart';
import '../requests/request_tracking_screen.dart';
import 'notification_routing.dart';

/// Pushes the screen for [target] on [navigator]. Returns false when there
/// is nothing to open.
bool openNotificationTarget(
  NavigatorState navigator,
  NotificationTarget target,
) {
  Widget? page;
  switch (target.destination) {
    case NotificationDestination.request:
      page = RequestTrackingScreen(requestId: target.requestId!);
    case NotificationDestination.sos:
      page = SosStatusScreen(sosId: target.sosId!, requestId: target.requestId);
    case NotificationDestination.eligibility:
      page = const EligibilityStatusScreen();
    case NotificationDestination.history:
      page = const DonationHistoryScreen();
    case NotificationDestination.chat:
      page = ChatScreen(conversationId: target.conversationId!);
    case NotificationDestination.calls:
      page = const CallHistoryScreen();
    case NotificationDestination.reports:
      page = const MyReportsScreen();
    case NotificationDestination.verification:
      page = const _VerificationRoute();
    case NotificationDestination.rewards:
      page = const RewardsScreen();
    case NotificationDestination.none:
      page = null;
  }
  if (page == null) return false;
  final screen = page;
  navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
  return true;
}

/// Opens the verification screen with the user's current status.
class _VerificationRoute extends StatelessWidget {
  const _VerificationRoute();

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return StreamBuilder<UserModel?>(
      stream: FirestoreService().streamUser(uid),
      builder: (context, snap) {
        final u = snap.data;
        if (u == null) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        return VerificationUploadScreen(
            verificationStatus: u.verificationStatus);
      },
    );
  }
}
