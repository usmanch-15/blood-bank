import 'package:flutter/material.dart';

import '../communication/call_history_screen.dart';
import '../communication/chat_screen.dart';
import '../donor/donation_history_screen.dart';
import '../donor/eligibility_status_screen.dart';
import '../receiver/sos_status_screen.dart';
import '../requests/request_tracking_screen.dart';
import 'notification_routing.dart';

/// Pushes the screen for [target] on [navigator]. Returns false when there
/// is nothing to open.
bool openNotificationTarget(NavigatorState navigator, NotificationTarget target) {
  Widget? page;
  switch (target.destination) {
    case NotificationDestination.request:
      page = RequestTrackingScreen(requestId: target.requestId!);
    case NotificationDestination.sos:
      page = SosStatusScreen(
          sosId: target.sosId!, requestId: target.requestId);
    case NotificationDestination.eligibility:
      page = const EligibilityStatusScreen();
    case NotificationDestination.history:
      page = const DonationHistoryScreen();
    case NotificationDestination.chat:
      page = ChatScreen(conversationId: target.conversationId!);
    case NotificationDestination.calls:
      page = const CallHistoryScreen();
    case NotificationDestination.none:
      page = null;
  }
  if (page == null) return false;
  final screen = page;
  navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
  return true;
}
