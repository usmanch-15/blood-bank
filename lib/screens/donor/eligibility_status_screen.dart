import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../l10n/app_localizations.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/eligibility_checker.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';
import 'appointments_screen.dart';

/// Donor Eligibility Status Screen
class EligibilityStatusScreen extends StatefulWidget {
  const EligibilityStatusScreen({super.key});

  @override
  State<EligibilityStatusScreen> createState() =>
      _EligibilityStatusScreenState();
}

class _EligibilityStatusScreenState extends State<EligibilityStatusScreen> {
  late FirestoreService _firestoreService;
  final user = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _firestoreService = FirestoreService();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    if (user == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            dashboardText(context, 'Eligibility Status', 'عطیے کی اہلیت'),
          ),
        ),
        body: Center(child: Text(l.pleaseSignIn)),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          dashboardText(context, 'Eligibility Status', 'عطیے کی اہلیت'),
        ),
      ),
      body: SafeArea(
        child: StreamBuilder<UserModel?>(
          stream: _firestoreService.watchUser(user!.uid),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Padding(
                padding: dashboardInsets(context),
                child: const PremiumLoading(rows: 3),
              );
            }
            if (snapshot.hasError) {
              return PremiumErrorState(
                onRetry: () => setState(() {}),
                message: l.unableToLoadRecords,
              );
            }
            if (!snapshot.hasData) {
              return PremiumEmptyState(
                title: l.unableToLoadRecords,
                onAction: () => setState(() {}),
              );
            }

            final userModel = snapshot.data!;
            final isEligible = EligibilityChecker.isEligibleForDonation(
              userModel.lastDonationDate,
            );
            final daysLeft =
                EligibilityChecker.daysUntilEligible(
                  userModel.lastDonationDate,
                ) ??
                0;
            final message = EligibilityChecker.getEligibilityMessage(
              userModel.lastDonationDate,
            );
            final tone =
                isEligible
                    ? AppColors.adaptiveSuccess(context)
                    : AppColors.adaptiveWarning(context);
            final progress =
                isEligible ? 1.0 : ((90 - daysLeft).clamp(0, 90) / 90.0);

            return ListView(
              padding: dashboardInsets(context),
              children: [
                DashboardPanel(
                  tint: tone.withValues(alpha: 0.08),
                  borderColor: tone.withValues(alpha: 0.35),
                  child: Column(
                    children: [
                      Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: tone.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isEligible
                              ? Icons.verified_rounded
                              : Icons.schedule_rounded,
                          color: tone,
                          size: 42,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        isEligible
                            ? dashboardText(
                              context,
                              'Eligible to Donate',
                              'عطیہ دینے کے اہل',
                            )
                            : dashboardText(
                              context,
                              'Not Eligible Yet',
                              'ابھی اہل نہیں ہیں',
                            ),
                        textAlign: TextAlign.center,
                        style: Theme.of(
                          context,
                        ).textTheme.headlineSmall?.copyWith(color: tone),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusFull,
                        ),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          backgroundColor: c.surfaceContainerHighest,
                          valueColor: AlwaysStoppedAnimation<Color>(tone),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        isEligible
                            ? dashboardText(
                              context,
                              '90-day recovery interval complete',
                              '۹۰ دن کا وقفہ مکمل ہو چکا ہے',
                            )
                            : dashboardText(
                              context,
                              '$daysLeft of 90 days remaining',
                              '۹۰ دن میں سے $daysLeft دن باقی ہیں',
                            ),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                DashboardHeading(
                  dashboardText(
                    context,
                    'Donation Information',
                    'عطیے کی معلومات',
                  ),
                ),
                DashboardPanel(
                  child: Column(
                    children: [
                      _infoRow(
                        context,
                        icon: Icons.calendar_today_rounded,
                        title: dashboardText(
                          context,
                          'Last Donation',
                          'آخری عطیہ',
                        ),
                        value:
                            userModel.lastDonationDate != null
                                ? DateFormat(
                                  'MMM dd, yyyy',
                                ).format(userModel.lastDonationDate!)
                                : dashboardText(context, 'Never', 'کبھی نہیں'),
                      ),
                      const Divider(height: 20),
                      _infoRow(
                        context,
                        icon: Icons.event_available_rounded,
                        title: dashboardText(
                          context,
                          'Next Eligible Date',
                          'اگلی اہل تاریخ',
                        ),
                        value:
                            userModel.lastDonationDate != null
                                ? DateFormat('MMM dd, yyyy').format(
                                  userModel.lastDonationDate!.add(
                                    const Duration(days: 90),
                                  ),
                                )
                                : dashboardText(context, 'Now', 'ابھی'),
                      ),
                      const Divider(height: 20),
                      _infoRow(
                        context,
                        icon:
                            isEligible
                                ? Icons.thumb_up_alt_rounded
                                : Icons.hourglass_bottom_rounded,
                        title: dashboardText(context, 'Status', 'صورتحال'),
                        value:
                            isEligible
                                ? dashboardText(
                                  context,
                                  'Ready to Donate',
                                  'عطیہ دینے کے لیے تیار',
                                )
                                : dashboardText(
                                  context,
                                  '$daysLeft days to wait',
                                  '$daysLeft دن انتظار',
                                ),
                        valueColor: tone,
                      ),
                    ],
                  ),
                ),
                DashboardHeading(
                  dashboardText(
                    context,
                    'Eligibility Criteria',
                    'اہلیت کے معیارات',
                  ),
                ),
                DashboardPanel(
                  child: Column(
                    children: [
                      _buildCriteriaItem(
                        context,
                        dashboardText(
                          context,
                          'Minimum interval: 90 days between donations',
                          'عطیات کے درمیان کم از کم وقفہ: ۹۰ دن',
                        ),
                        true,
                      ),
                      const SizedBox(height: 10),
                      _buildCriteriaItem(
                        context,
                        dashboardText(
                          context,
                          'Age: 18 - 65 years',
                          'عمر: ۱۸ سے ۶۵ سال',
                        ),
                        true,
                      ),
                      const SizedBox(height: 10),
                      _buildCriteriaItem(
                        context,
                        dashboardText(
                          context,
                          'Weight: At least 50 kg',
                          'وزن: کم از کم ۵۰ کلوگرام',
                        ),
                        true,
                      ),
                      const SizedBox(height: 10),
                      _buildCriteriaItem(
                        context,
                        dashboardText(
                          context,
                          'Good overall health',
                          'مجموعی طور پر اچھی صحت',
                        ),
                        true,
                      ),
                    ],
                  ),
                ),
                if (isEligible) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton.icon(
                      onPressed:
                          () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const AppointmentsScreen(),
                            ),
                          ),
                      icon: const Icon(Icons.event_available_outlined),
                      label: Text(
                        dashboardText(
                          context,
                          'Schedule Donation',
                          'عطیہ کا وقت طے کریں',
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  l.medicalEligibilityDisclaimer,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _infoRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String value,
    Color? valueColor,
  }) {
    final c = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: c.primaryContainer.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: c.onPrimaryContainer, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: valueColor ?? c.onSurface,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCriteriaItem(BuildContext context, String text, bool isMet) {
    final c = Theme.of(context).colorScheme;
    final color =
        isMet
            ? AppColors.adaptiveSuccess(context)
            : AppColors.adaptiveError(context);
    return Row(
      children: [
        Icon(
          isMet ? Icons.check_circle_rounded : Icons.cancel_rounded,
          color: color,
          size: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: c.onSurface,
              decoration:
                  isMet ? TextDecoration.none : TextDecoration.lineThrough,
            ),
          ),
        ),
      ],
    );
  }
}
