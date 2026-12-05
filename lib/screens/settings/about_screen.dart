import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../legal/legal_screens.dart';

/// About Blood Connect: version, purpose, legal links, licenses.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final Future<String> _version = _loadVersion();

  static Future<String> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return '${info.version} (${info.buildNumber})';
    } catch (_) {
      return '1.0.0';
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('about.title'))),
      body: FutureBuilder<String>(
        future: _version,
        builder: (context, snap) {
          final version = snap.data ?? '…';
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Center(
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: AppColors.primaryGradient,
                  ),
                  child: const Icon(Icons.bloodtype, size: 44, color: Colors.white),
                ),
              ),
              const SizedBox(height: 12),
              Text(l.t('app.name'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              Text(l.t('about.version', {'version': version}),
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              Text(l.t('about.body'), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(l.t('legal.terms')),
                onTap: () => _push(const TermsScreen()),
              ),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: Text(l.t('legal.privacy')),
                onTap: () => _push(const PrivacyPolicyScreen()),
              ),
              ListTile(
                leading: const Icon(Icons.article_outlined),
                title: Text(l.t('about.licenses')),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: l.t('app.name'),
                  applicationVersion: version,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
