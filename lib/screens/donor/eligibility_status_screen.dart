import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart';
import '../../constants/app_colors.dart';
import '../../services/firestore_service.dart';
import '../../utils/eligibility_checker.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';
import '../../models/user_model.dart';
import 'blood_requests_hub.dart';

/// Donor Eligibility Status Screen
class EligibilityStatusScreen extends StatefulWidget {
  const EligibilityStatusScreen({super.key});

  @override
  State<EligibilityStatusScreen> createState() =>
      _EligibilityStatusScreenState();
}

class _EligibilityStatusScreenState extends State<EligibilityStatusScreen> {
  late FirestoreService _firestoreService;
  late Stream<UserModel?> _userStream;
  final user = FirebaseAuth.instance.currentUser;

  @override
  void initState() {
    super.initState();
    _firestoreService = FirestoreService();
    _userStream =
        user == null
            ? const Stream<UserModel?>.empty()
            : _firestoreService.watchUser(user!.uid);
  }

  void _retry() {
    final uid = user?.uid;
    if (uid == null) return;
    setState(() => _userStream = _firestoreService.watchUser(uid));
  }

  @override
  Widget build(BuildContext context) {
    if (user == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            dashboardText(context, 'Eligibility status', 'عطیہ کی اہلیت'),
          ),
          backgroundColor: AppColors.primaryRed,
        ),
        body: Center(
          child: Text(
            dashboardText(
              context,
              'Please sign in.',
              'براہ کرم سائن اِن کریں۔',
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          dashboardText(context, 'Eligibility status', 'عطیہ کی اہلیت'),
        ),
        backgroundColor: AppColors.primaryRed,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: StreamBuilder<UserModel?>(
        stream: _userStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError || !snapshot.hasData) {
            return PremiumErrorState(
              message:
                  snapshot.hasError
                      ? AppFeedback.message(snapshot.error!)
                      : dashboardText(
                        context,
                        'Donor details are unavailable.',
                        'عطیہ دہندہ کی تفصیل دستیاب نہیں۔',
                      ),
              onRetry: _retry,
            );
          }

          final userModel = snapshot.data!;
          final isEligible = EligibilityChecker.isEligibleForDonation(
            userModel.lastDonationDate,
          );
          final daysLeft = EligibilityChecker.daysUntilEligible(
            userModel.lastDonationDate,
          );
          final message =
              isEligible
                  ? dashboardText(
                    context,
                    'The recorded 90-day interval is complete. Healthcare staff confirm donation eligibility.',
                    'درج شدہ 90 دن کا وقفہ مکمل ہے۔ عطیہ دینے کی حتمی اہلیت طبی عملہ طے کرتا ہے۔',
                  )
                  : dashboardText(
                    context,
                    'You can donate again in $daysLeft days.',
                    'آپ $daysLeft دن بعد دوبارہ خون عطیہ کر سکتے ہیں۔',
                  );

          return SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Status Card
                  Card(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
                    color:
                        isEligible
                            ? AppColors.success.withValues(alpha: 0.1)
                            : AppColors.warning.withValues(alpha: 0.1),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          Container(
                            width: 100,
                            height: 100,
                            decoration: BoxDecoration(
                              color:
                                  isEligible
                                      ? AppColors.success
                                      : AppColors.warning,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              isEligible ? Icons.check : Icons.schedule,
                              color: Colors.white,
                              size: 50,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            dashboardText(
                              context,
                              isEligible
                                  ? 'Eligible to donate'
                                  : 'Not eligible yet',
                              isEligible
                                  ? 'عطیہ دینے کے اہل ہیں'
                                  : 'ابھی اہل نہیں',
                            ),
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color:
                                  isEligible
                                      ? AppColors.success
                                      : AppColors.warning,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            message,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Last Donation Info
                  Text(
                    dashboardText(
                      context,
                      'Donation information',
                      'عطیہ کی معلومات',
                    ),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),

                  // Last Donation Card
                  _buildInfoCard(
                    context: context,
                    icon: Icons.calendar_today,
                    title: dashboardText(context, 'Last donation', 'آخری عطیہ'),
                    value:
                        userModel.lastDonationDate != null
                            ? DateFormat.yMMMd(
                              Localizations.localeOf(context).toLanguageTag(),
                            ).format(userModel.lastDonationDate!)
                            : dashboardText(context, 'Never', 'ابھی تک نہیں'),
                  ),
                  const SizedBox(height: 12),

                  // Next Eligible Date
                  _buildInfoCard(
                    context: context,
                    icon: Icons.check_circle,
                    title: dashboardText(
                      context,
                      'Next eligible date',
                      'اگلی اہل تاریخ',
                    ),
                    value:
                        userModel.lastDonationDate != null
                            ? DateFormat.yMMMd(
                              Localizations.localeOf(context).toLanguageTag(),
                            ).format(
                              userModel.lastDonationDate!.add(
                                const Duration(days: 90),
                              ),
                            )
                            : dashboardText(context, 'Now', 'ابھی'),
                  ),
                  const SizedBox(height: 12),

                  // Days Remaining / Completed
                  if (!isEligible && daysLeft != null && daysLeft > 0)
                    _buildInfoCard(
                      context: context,
                      icon: Icons.hourglass_bottom,
                      title: dashboardText(
                        context,
                        'Days to wait',
                        'انتظار کے دن',
                      ),
                      value: dashboardText(
                        context,
                        '$daysLeft days',
                        '$daysLeft دن',
                      ),
                      valueColor: AppColors.warning,
                    ),
                  if (isEligible)
                    _buildInfoCard(
                      context: context,
                      icon: Icons.thumb_up,
                      title: dashboardText(context, 'Status', 'حالت'),
                      value: dashboardText(
                        context,
                        'Ready to donate',
                        'عطیہ دینے کے لیے تیار',
                      ),
                      valueColor: AppColors.success,
                    ),

                  const SizedBox(height: 32),

                  // Eligibility Criteria
                  Text(
                    dashboardText(
                      context,
                      'Eligibility criteria',
                      'اہلیت کے معیار',
                    ),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  _buildCriteriaItem(
                    context,
                    dashboardText(
                      context,
                      'Minimum interval: 90 days between donations',
                      'عطیات کے درمیان کم از کم وقفہ: 90 دن',
                    ),
                    true,
                  ),
                  const SizedBox(height: 8),
                  _buildCriteriaItem(
                    context,
                    dashboardText(
                      context,
                      'Age: 18–65 years',
                      'عمر: 18 تا 65 سال',
                    ),
                    true,
                  ),
                  const SizedBox(height: 8),
                  _buildCriteriaItem(
                    context,
                    dashboardText(
                      context,
                      'Weight: At least 50 kg',
                      'وزن: کم از کم 50 کلوگرام',
                    ),
                    true,
                  ),
                  const SizedBox(height: 8),
                  _buildCriteriaItem(
                    context,
                    dashboardText(
                      context,
                      'Good overall health',
                      'مجموعی صحت اچھی ہو',
                    ),
                    true,
                  ),
                  const SizedBox(height: 32),

                  // Action Button
                  if (isEligible)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryRed,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const BloodRequestsHub(),
                            ),
                          );
                        },
                        child: Text(
                          dashboardText(
                            context,
                            'Find a request to donate',
                            'عطیہ دینے کے لیے درخواست دیکھیں',
                          ),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Build info card
  Widget _buildInfoCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String value,
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primaryRed, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color:
                        valueColor ?? Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Build criteria item
  Widget _buildCriteriaItem(BuildContext context, String text, bool isMet) {
    return Row(
      children: [
        Icon(
          isMet ? Icons.check_circle : Icons.cancel,
          color: isMet ? AppColors.success : AppColors.error,
          size: 20,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurface,
              decoration:
                  isMet ? TextDecoration.none : TextDecoration.lineThrough,
            ),
          ),
        ),
      ],
    );
  }
}
