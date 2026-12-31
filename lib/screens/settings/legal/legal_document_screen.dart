import 'package:flutter/material.dart';

import '../../../widgets/dashboard_components.dart';

/// Generic reader screen for legal/plain text (Terms of Service & Privacy Policy).
class LegalDocumentScreen extends StatelessWidget {
  final String title;
  final String content;

  const LegalDocumentScreen({
    super.key,
    required this.title,
    required this.content,
  });

  @override
  Widget build(BuildContext context) {
    final isUrdu = Localizations.localeOf(context).languageCode == 'ur';
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Directionality(
      textDirection: isUrdu ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SingleChildScrollView(
          padding: dashboardInsets(context),
          child: DashboardPanel(
            child: SelectableText(
              content,
              style: t.bodyMedium?.copyWith(
                height: 1.65,
                color: c.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
