import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';

/// A titled document made of `legal.<doc>.sN.title` / `.body` sections.
class _LegalDocument extends StatelessWidget {
  const _LegalDocument({
    required this.titleKey,
    required this.prefix,
    required this.sections,
  });

  final String titleKey;
  final String prefix;
  final int sections;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.t(titleKey))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(l.t('legal.updated'),
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          for (var i = 1; i <= sections; i++) ...[
            Text(l.t('$prefix.s$i.title'),
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text(l.t('$prefix.s$i.body'), style: const TextStyle(height: 1.5)),
            const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}

/// Terms of use.
class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});
  static const int sectionCount = 6;

  @override
  Widget build(BuildContext context) => const _LegalDocument(
      titleKey: 'legal.terms', prefix: 'legal.terms', sections: sectionCount);
}

/// Privacy policy.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});
  static const int sectionCount = 6;

  @override
  Widget build(BuildContext context) => const _LegalDocument(
      titleKey: 'legal.privacy',
      prefix: 'legal.privacy',
      sections: sectionCount);
}
