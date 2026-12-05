import 'package:flutter/material.dart';

import '../requests/request_tracking_screen.dart';

/// Opens the shared request tracking screen (owned by the requests module).
Future<void> openRequestTracking(BuildContext context, String requestId) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => RequestTrackingScreen(requestId: requestId),
    ),
  );
}
