import 'package:flutter/material.dart';
import '../../services/report_service.dart';
import 'package:share_plus/share_plus.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import 'legal/legal_content.dart';
import 'legal/legal_document_screen.dart';
import '../../l10n/app_localizations.dart';

/// ✅ NEW — About screen: app version, developer credit, share app, and
/// open-source licenses (uses Flutter's built-in license page — no extra
/// dependency needed since every package's LICENSE file is already
/// bundled into the app by the build tool).
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  void _shareApp() {
    // No public store link yet — update this once the app is published,
    // e.g. 'Download Smart Blood Bank: https://play.google.com/store/apps/details?id=com.usmanch.bloodbank'
    Share.share(
      'Check out ${AppConstants.appName} — an app that connects blood donors '
      'with people who need blood, nearby and in emergencies.',
      subject: AppConstants.appName,
    );
  }

  void _showRatingDialog(BuildContext context) {
    int selectedStars = 0;
    bool saving = false;
    showDialog(
      context: context,
      builder:
          (dialogContext) => StatefulBuilder(
            builder:
                (dialogContext, setDialogState) => AlertDialog(
                  title: Text(AppLocalizations.of(context).rateApp),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(AppLocalizations.of(context).rateExperience),
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: List.generate(5, (i) {
                          final starIndex = i + 1;
                          return IconButton(
                            onPressed:
                                () => setDialogState(
                                  () => selectedStars = starIndex,
                                ),
                            icon: Icon(
                              starIndex <= selectedStars
                                  ? Icons.star
                                  : Icons.star_border,
                              color: Colors.amber,
                              size: 32,
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: Text(AppLocalizations.of(context).cancelAction),
                    ),
                    ElevatedButton(
                      onPressed:
                          selectedStars == 0 || saving
                              ? null
                              : () async {
                                setDialogState(() => saving = true);
                                try {
                                  await ReportService().submitReport(
                                    reason: 'App rating: $selectedStars/5',
                                    feedback: true,
                                    details: 'Submitted from the About screen.',
                                  );
                                  if (!dialogContext.mounted ||
                                      !context.mounted) {
                                    return;
                                  }
                                  Navigator.pop(dialogContext);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        selectedStars >= 4
                                            ? 'Thanks for the $selectedStars★ rating! 🎉'
                                            : 'Thanks for the feedback — we\'ll keep '
                                                'improving. 🙏',
                                      ),
                                    ),
                                  );
                                } catch (e) {
                                  if (dialogContext.mounted) {
                                    setDialogState(() => saving = false);
                                  }
                                  if (context.mounted) {
                                    AppFeedback.error(context, e);
                                  }
                                }
                              },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryRed,
                        foregroundColor: Colors.white,
                      ),
                      child: Text(AppLocalizations.of(context).submit),
                    ),
                  ],
                ),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).about)),
      body: ListView(
        padding: dashboardInsets(context),
        children: [
          DashboardPanel(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: const BoxDecoration(
                      gradient: AppColors.primaryGradient,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.bloodtype,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    AppConstants.appName,
                    style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppLocalizations.of(context).version(AppConstants.appVersion),
                    style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          DashboardPanel(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.share_outlined),
                  title: const Text('Share App'),
                  onTap: _shareApp,
                ),
                ListTile(
                  leading: const Icon(Icons.star_outline),
                  title: const Text('Rate Us'),
                  onTap: () => _showRatingDialog(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Terms of Service'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => const LegalDocumentScreen(
                                title: 'Terms of Service',
                                content: LegalContent.termsOfService,
                              ),
                        ),
                      ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: const Text('Privacy Policy'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => const LegalDocumentScreen(
                                title: 'Privacy Policy',
                                content: LegalContent.privacyPolicy,
                              ),
                        ),
                      ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.article_outlined),
                  title: const Text('Open Source Licenses'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap:
                      () => showLicensePage(
                        context: context,
                        applicationName: AppConstants.appName,
                        applicationVersion: AppConstants.appVersion,
                        applicationIcon: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(
                            Icons.bloodtype,
                            color: AppColors.primaryRed,
                            size: 40,
                          ),
                        ),
                      ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
          Center(
            child: Text(
              'Made with ❤️ by ${AppConstants.developerName}',
              style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
