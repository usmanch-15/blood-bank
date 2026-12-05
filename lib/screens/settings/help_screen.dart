import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import 'my_reports_screen.dart';

/// Help & support: FAQs (eligibility, phone privacy, SOS, hiding from
/// searches, rewards) and ways to get in touch.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  /// Support inbox. Placeholder: replace with the project's real address
  /// before release.
  static const String supportEmail = 'support@bloodconnect.example';

  /// FAQ ids; each has `help.faq.<id>.q` and `help.faq.<id>.a` strings.
  static const List<String> faqIds = [
    'eligibility',
    'phone',
    'sos',
    'hide',
    'rewards',
    'verify',
    'delete',
  ];

  Future<void> _email(BuildContext context) async {
    final uri = Uri(
      scheme: 'mailto',
      path: supportEmail,
      queryParameters: {'subject': 'Blood Connect support'},
    );
    final messenger = ScaffoldMessenger.of(context);
    final text = context.l10n.t('help.emailFailed', {'email': supportEmail});
    try {
      if (await launchUrl(uri)) return;
    } catch (_) {}
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('help.title'))),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(l.t('help.faqTitle'),
                style: Theme.of(context).textTheme.titleMedium),
          ),
          for (final id in faqIds)
            ExpansionTile(
              title: Text(l.t('help.faq.$id.q')),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(l.t('help.faq.$id.a'))],
            ),
          const Divider(height: 32),
          ListTile(
            leading: const Icon(Icons.email_outlined),
            title: Text(l.t('help.contact')),
            subtitle: const Text(supportEmail),
            onTap: () => _email(context),
          ),
          ListTile(
            leading: const Icon(Icons.flag_outlined),
            title: Text(l.t('reports.title')),
            subtitle: Text(l.t('help.reportsHint')),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const MyReportsScreen())),
          ),
          ListTile(
            leading: const Icon(Icons.local_hospital_outlined),
            title: Text(l.t('help.emergency')),
            subtitle: Text(l.t('help.emergency.subtitle')),
          ),
        ],
      ),
    );
  }
}
