import 'package:flutter/material.dart';
import '../../services/report_service.dart';
import 'package:share_plus/share_plus.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import 'legal/legal_content.dart';
import 'legal/legal_document_screen.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/responsive_page_content.dart';
import '../../constants/app_spacing.dart';

/// ✅ NEW — About screen: app version, developer credit, share app, and
/// open-source licenses (uses Flutter's built-in license page — no extra
/// dependency needed since every package's LICENSE file is already
/// bundled into the app by the build tool).
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  Future<void> _shareApp(BuildContext context) async {
    await AppFeedback.selectionHaptic();
    if (!context.mounted) return;
    // No public store link yet — update this once the app is published,
    // e.g. 'Download Smart Blood Bank: https://play.google.com/store/apps/details?id=com.usmanch.bloodbank'
    try {
      await Share.share(
        dashboardText(
          context,
          'Check out Smart Blood Bank — an app that connects blood donors with people who need blood, nearby and in emergencies.',
          'اسمارٹ بلڈ بینک دیکھیں — یہ ایپ خون کے عطیہ دہندگان کو قریب اور ہنگامی حالات میں ضرورت مند افراد سے جوڑتی ہے۔',
        ),
        subject: dashboardText(context, 'Smart Blood Bank', 'اسمارٹ بلڈ بینک'),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            dashboardText(
              context,
              'Could not share the app: $error',
              'ایپ شیئر نہیں ہو سکی۔ دوبارہ کوشش کریں۔',
            ),
          ),
        ),
      );
    }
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
                            onPressed: () async {
                              await AppFeedback.selectionHaptic();
                              if (dialogContext.mounted) {
                                setDialogState(() => selectedStars = starIndex);
                              }
                            },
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
                                await AppFeedback.confirmationHaptic();
                                if (!dialogContext.mounted) return;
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
                                            ? dashboardText(
                                              context,
                                              'Thanks for the $selectedStars★ rating!',
                                              '$selectedStars★ درجہ بندی کا شکریہ!',
                                            )
                                            : dashboardText(
                                              context,
                                              'Thanks for the feedback — we\'ll keep improving.',
                                              'رائے دینے کا شکریہ، ہم بہتری جاری رکھیں گے۔',
                                            ),
                                      ),
                                    ),
                                  );
                                } catch (e) {
                                  if (dialogContext.mounted) {
                                    setDialogState(() => saving = false);
                                  }
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          dashboardText(
                                            context,
                                            'Could not save rating: $e',
                                            'درجہ بندی محفوظ نہیں ہو سکی۔ دوبارہ کوشش کریں۔',
                                          ),
                                        ),
                                      ),
                                    );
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
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).about),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      body: ResponsivePageContent(
        maxWidth: 760,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            // ── App identity card ──
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: SizedBox(
                  width: double.infinity,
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
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        AppLocalizations.of(
                          context,
                        ).version(AppConstants.appVersion),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 16),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.share_outlined),
                    title: Text(
                      dashboardText(context, 'Share App', 'ایپ شیئر کریں'),
                    ),
                    onTap: () => _shareApp(context),
                  ),
                  ListTile(
                    leading: const Icon(Icons.star_outline),
                    title: Text(
                      dashboardText(context, 'Rate Us', 'ہمیں درجہ دیں'),
                    ),
                    onTap: () => _showRatingDialog(context),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: Text(
                      dashboardText(
                        context,
                        'Terms of Service',
                        'استعمال کی شرائط',
                      ),
                    ),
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
                    title: Text(
                      dashboardText(
                        context,
                        'Privacy Policy',
                        'رازداری کی پالیسی',
                      ),
                    ),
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
                    title: Text(
                      dashboardText(
                        context,
                        'Open Source Licenses',
                        'اوپن سورس لائسنس',
                      ),
                    ),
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
                dashboardText(
                  context,
                  'Made with ❤️ by ${AppConstants.developerName}',
                  '${AppConstants.developerName} کی جانب سے ❤️ کے ساتھ',
                ),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
