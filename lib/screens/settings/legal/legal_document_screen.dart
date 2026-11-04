import 'package:flutter/material.dart';
import '../../../constants/app_spacing.dart';
import '../../../utils/app_animations.dart';
import '../../../widgets/dashboard_components.dart';
import '../../../widgets/responsive_page_content.dart';

/// ✅ NEW — generic reader screen for a block of legal/plain text.

/// Used for both Terms of Service and Privacy Policy so we don't need

/// two near-identical screens.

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
    final normalizedTitle = title.toLowerCase();
    final localizedTitle =
        normalizedTitle.contains('privacy')
            ? dashboardText(context, 'Privacy Policy', 'رازداری کی پالیسی')
            : normalizedTitle.contains('terms')
            ? dashboardText(context, 'Terms of Service', 'استعمال کی شرائط')
            : title;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(localizedTitle),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: FadeInAnimation(
          child: ResponsivePageContent(
            maxWidth: 840,
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: SelectableText(
                    content,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
