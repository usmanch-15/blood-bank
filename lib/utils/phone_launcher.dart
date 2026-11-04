import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'feedback.dart';
import '../widgets/dashboard_components.dart';

Future<void> launchPhoneNumber(BuildContext context, String phoneNumber) async {
  await AppFeedback.selectionHaptic();
  if (!context.mounted) return;
  if (kIsWeb) {
    _showCopyFallback(context, phoneNumber);
    return;
  }

  try {
    final opened = await launchUrl(Uri(scheme: 'tel', path: phoneNumber));
    if (!opened && context.mounted) _showCopyFallback(context, phoneNumber);
  } catch (_) {
    if (context.mounted) _showCopyFallback(context, phoneNumber);
  }
}

void _showCopyFallback(BuildContext context, String phoneNumber) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        dashboardText(
          context,
          'The phone dialer is unavailable. Copy the shared number to call: $phoneNumber',
          'فون ڈائلر دستیاب نہیں۔ کال کرنے کے لیے شیئر کیا گیا نمبر کاپی کریں: $phoneNumber',
        ),
      ),
      action: SnackBarAction(
        label: dashboardText(context, 'Copy', 'کاپی کریں'),
        onPressed: () {
          Clipboard.setData(ClipboardData(text: phoneNumber));
        },
      ),
    ),
  );
}
