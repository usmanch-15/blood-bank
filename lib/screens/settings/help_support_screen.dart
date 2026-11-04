import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/responsive_page_content.dart';
import '../../constants/app_spacing.dart';

/// ✅ NEW — Help & Support screen: FAQ + Contact Us.
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  List<_FaqItem> _faqs(BuildContext context) => [
    _FaqItem(
      dashboardText(
        context,
        'How do I become eligible to donate again after donating?',
        'عطیہ دینے کے بعد دوبارہ خون دینے کے لیے کب اہل ہوں گا؟',
      ),
      dashboardText(
        context,
        'There must be at least 90 days between donations. Your Eligibility status on the Donor Dashboard shows exactly when you\'ll be eligible again — you\'ll also get a notification on that day.',
        'دو عطیات کے درمیان کم از کم 90 دن ہونے چاہییں۔ عطیہ دہندہ ڈیش بورڈ پر اہلیت کا حصہ دوبارہ عطیہ دینے کی تاریخ دکھاتا ہے، اور اس دن اطلاع بھی ملے گی۔',
      ),
    ),
    _FaqItem(
      dashboardText(
        context,
        'Why can\'t I see a donor\'s phone number directly?',
        'مجھے عطیہ دہندہ کا فون نمبر براہ راست کیوں نہیں دکھائی دیتا؟',
      ),
      dashboardText(
        context,
        'To protect donors, numbers are shared only after acceptance. Every lookup is logged for accountability.',
        'عطیہ دہندگان کے تحفظ کے لیے نمبر صرف درخواست قبول ہونے کے بعد شیئر کیا جاتا ہے۔ جواب دہی کے لیے ہر رسائی کا ریکارڈ رکھا جاتا ہے۔',
      ),
    ),
    _FaqItem(
      dashboardText(
        context,
        'My account is stuck on "Pending" — what does that mean?',
        'میرا اکاؤنٹ "زیرِ التوا" دکھا رہا ہے، اس کا کیا مطلب ہے؟',
      ),
      dashboardText(
        context,
        'New donor and receiver accounts are active immediately. If an older account is pending or your account is restricted, contact support.',
        'نئے عطیہ دہندہ اور درخواست گزار اکاؤنٹس فوراً فعال ہوتے ہیں۔ اگر پرانا اکاؤنٹ زیرِ التوا یا محدود ہے تو معاونت سے رابطہ کریں۔',
      ),
    ),
    _FaqItem(
      dashboardText(
        context,
        'How does the SOS emergency alert work?',
        'ایس او ایس ہنگامی اطلاع کیسے کام کرتی ہے؟',
      ),
      dashboardText(
        context,
        'When a receiver sends an SOS, nearby approved donors with a matching blood group and available status are notified. SMS fallback needs a verified phone and configured provider. Delivery and response are not guaranteed.',
        'ایس او ایس بھیجنے پر قریب کے منظور شدہ اور دستیاب موزوں خون والے عطیہ دہندگان کو اطلاع دی جاتی ہے۔ ایس ایم ایس کے لیے تصدیق شدہ فون اور فراہم کنندہ درکار ہے۔ اطلاع اور جواب کی ضمانت نہیں۔',
      ),
    ),
    _FaqItem(
      dashboardText(
        context,
        'How do I stop appearing in donor searches?',
        'میں عطیہ دہندگان کی تلاش میں آنا کیسے بند کروں؟',
      ),
      dashboardText(
        context,
        'Go to Settings → Availability and turn off Available to Donate. You can also turn off Location Sharing separately.',
        'ترتیبات → دستیابی میں جا کر عطیہ دینے کے لیے دستیاب اختیار بند کریں۔ مقام کی شراکت بھی الگ سے بند کی جا سکتی ہے۔',
      ),
    ),
    _FaqItem(
      dashboardText(
        context,
        'I think someone is misusing the app — what do I do?',
        'اگر کوئی ایپ کا غلط استعمال کر رہا ہو تو کیا کروں؟',
      ),
      dashboardText(
        context,
        'Use the Report flag on the relevant request or profile. Reports go to the admin review queue. Please do not confront other users directly.',
        'متعلقہ درخواست یا پروفائل پر رپورٹ کا نشان استعمال کریں۔ رپورٹ انتظامی جائزے کے لیے بھیجی جاتی ہے۔ براہ راست دوسرے صارفین سے الجھنے سے گریز کریں۔',
      ),
    ),
    _FaqItem(
      dashboardText(
        context,
        'How do reward points work?',
        'انعامی پوائنٹس کیسے کام کرتے ہیں؟',
      ),
      dashboardText(
        context,
        'You earn points when a donation is confirmed by the receiver. Points and your tier are shown on the Rewards screen.',
        'درخواست گزار کی تصدیق کے بعد عطیہ کرنے پر پوائنٹس ملتے ہیں۔ پوائنٹس اور درجہ انعامات کی اسکرین پر دکھائے جاتے ہیں۔',
      ),
    ),
  ];

  Future<void> _contactUs(BuildContext context) async {
    await AppFeedback.selectionHaptic();
    if (!context.mounted) return;
    final user = FirebaseAuth.instance.currentUser;
    if (AppConstants.supportEmail.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            dashboardText(
              context,
              'Support email is not configured. Contact the project administrator.',
              'معاونتی ای میل ترتیب نہیں دی گئی۔ پراجیکٹ منتظم سے رابطہ کریں۔',
            ),
          ),
        ),
      );
      return;
    }
    final subject = Uri.encodeComponent(
      dashboardText(
        context,
        'Smart Blood Bank — Support Request',
        'اسمارٹ بلڈ بینک — معاونت کی درخواست',
      ),
    );
    final body = Uri.encodeComponent(
      '${dashboardText(context, 'Describe your issue here:', 'اپنا مسئلہ یہاں بیان کریں:')}\n\n\n'
      '---\n'
      'App version: ${AppConstants.appVersion}\n'
      'Account email: ${user?.email ?? "not signed in"}\n'
      'User ID: ${user?.uid ?? "n/a"}',
    );
    final uri = Uri.parse(
      'mailto:${AppConstants.supportEmail}?subject=$subject&body=$body',
    );

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            dashboardText(
              context,
              'Could not open your email app. Email us directly at ${AppConstants.supportEmail}',
              'ای میل ایپ نہیں کھل سکی۔ براہ راست اس پتے پر ای میل کریں: ${AppConstants.supportEmail}',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).helpSupport),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      body: ResponsivePageContent(
        maxWidth: 760,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            // ── Contact card ──
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                gradient: AppColors.primaryGradient,
                borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.support_agent,
                    color: Colors.white,
                    size: 36,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dashboardText(context, 'Need help?', 'مدد چاہیے؟'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          dashboardText(
                            context,
                            AppConstants.privacyPolicyContactNote,
                            'رازداری یا اکاؤنٹ سے متعلق سوالات کے لیے پراجیکٹ منتظم سے رابطہ کریں۔',
                          ),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => _contactUs(context),
              icon: const Icon(Icons.email_outlined),
              label: Text(AppLocalizations.of(context).contactUs),
            ),

            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                dashboardText(
                  context,
                  'Frequently Asked Questions',
                  'اکثر پوچھے گئے سوالات',
                ),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Card(
              child: Column(
                children: [
                  for (final faq in _faqs(context)) ...[
                    ExpansionTile(
                      title: Text(
                        faq.question,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      childrenPadding: const EdgeInsets.all(AppSpacing.lg),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          faq.answer,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                    const Divider(height: 1),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _FaqItem {
  final String question;
  final String answer;
  const _FaqItem(this.question, this.answer);
}
