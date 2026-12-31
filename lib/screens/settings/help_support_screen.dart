import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../widgets/dashboard_components.dart';

/// ✅ NEW — Help & Support screen: FAQ + Contact Us.
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  static const List<_FaqItem> _faqs = [
    _FaqItem(
      'How do I become eligible to donate again after donating?',
      'There must be at least 90 days between donations. Your Eligibility '
          'status on the Donor Dashboard shows exactly when you\'ll be '
          'eligible again — you\'ll also get a notification on that day.',
    ),
    _FaqItem(
      'Why can\'t I see a donor\'s phone number directly?',
      'To protect donors from having their number visible to everyone, '
          'numbers are only shared when you tap "Call Donor" on a specific '
          'match. Every lookup is logged for accountability.',
    ),
    _FaqItem(
      'My account is stuck on "Pending" — what does that mean?',
      'New donor and receiver accounts are active immediately. If an older '
          'account is pending or your account is restricted, contact support.',
    ),
    _FaqItem(
      'How does the SOS emergency alert work?',
      'When a receiver sends an SOS, nearby approved donors with a '
          'matching blood group and "Available" status are notified '
          'through server notifications. SMS fallback requires a verified '
          'phone and configured provider. Delivery and response are not guaranteed.',
    ),
    _FaqItem(
      'How do I stop appearing in donor searches?',
      'Go to Settings → Availability and turn off "Available to Donate." '
          'You can also turn off Location Sharing separately if you don\'t '
          'want to appear in nearby searches at all.',
    ),
    _FaqItem(
      'I think someone is misusing the app — what do I do?',
      'Use the "Report" flag icon on the relevant request or profile. '
          'Reports go straight to our admin review queue — please don\'t '
          'confront other users directly.',
    ),
    _FaqItem(
      'How do reward points work?',
      'You earn points each time a donation you made is confirmed by the '
          'receiver. Points are shown on your Rewards screen along with '
          'your current tier/level.',
    ),
  ];

  Future<void> _contactUs(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (AppConstants.supportEmail.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Support email is not configured. Contact the project administrator.',
          ),
        ),
      );
      return;
    }
    final subject = Uri.encodeComponent('Smart Blood Bank — Support Request');
    final body = Uri.encodeComponent(
      'Describe your issue here:\n\n\n'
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
            'Could not open your email app. Email us directly at '
            '${AppConstants.supportEmail}',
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
      body: ListView(
        padding: dashboardInsets(context),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: AppColors.primaryGradient,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.support_agent, color: Colors.white, size: 36),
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
                        AppConstants.privacyPolicyContactNote,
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
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
            ),
          ),

          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
            child: Text(
              dashboardText(
                context,
                'Frequently Asked Questions',
                'اکثر پوچھے جانے والے سوالات',
              ),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          DashboardPanel(
            child: Column(
              children: [
                for (int i = 0; i < _faqs.length; i++) ...[
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      _faqs[i].question,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    childrenPadding: const EdgeInsets.only(bottom: 14),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _faqs[i].answer,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                  if (i != _faqs.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _FaqItem {
  final String question;
  final String answer;
  const _FaqItem(this.question, this.answer);
}
