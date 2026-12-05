import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/eligibility_checker.dart';
import 'widgets/donor_widgets.dart';

/// Shows whether the donor may donate again (90-day rule, UTC days) and an
/// honest self-check. Nothing here is stored; hospital staff make the final
/// medical decision.
class EligibilityStatusScreen extends StatefulWidget {
  const EligibilityStatusScreen({super.key});

  @override
  State<EligibilityStatusScreen> createState() =>
      _EligibilityStatusScreenState();
}

class _EligibilityStatusScreenState extends State<EligibilityStatusScreen> {
  final _db = FirestoreService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late Stream<UserModel?>? _stream = _uid == null ? null : _db.streamUser(_uid);

  // Self-check answers (local only).
  bool _age = false;
  bool _weight = false;
  bool _well = false;
  bool _noRecentIllness = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Eligibility')),
      body: _stream == null
          ? const EmptyState(
              icon: Icons.lock_outline, title: 'Please sign in again.')
          : StreamBuilder<UserModel?>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorState(
                    message: friendlyError(snap.error),
                    onRetry: () =>
                        setState(() => _stream = _db.streamUser(_uid!)),
                  );
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final user = snap.data;
                if (user == null) {
                  return const EmptyState(
                      icon: Icons.person_off,
                      title: 'Profile not found',
                      message: 'Please sign out and sign in again.');
                }
                return _body(user);
              },
            ),
    );
  }

  Widget _body(UserModel user) {
    final last = user.lastDonationDate;
    final eligible = EligibilityChecker.isEligible(last);
    final daysLeft = EligibilityChecker.daysUntilEligible(last);
    final next = EligibilityChecker.nextEligibleDate(last);
    final since = EligibilityChecker.daysSinceLastDonation(last);
    final df = DateFormat('EEE, d MMM yyyy');
    final color = eligible ? AppColors.success : AppColors.warning;
    final progress = since == null
        ? 1.0
        : (since / EligibilityChecker.intervalDays).clamp(0.0, 1.0);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: color.withValues(alpha: 0.08),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: color.withValues(alpha: 0.4)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(eligible ? Icons.check_circle : Icons.hourglass_top,
                    size: 56, color: color),
                const SizedBox(height: 8),
                Text(
                  eligible ? 'You can donate' : 'Please wait $daysLeft more day${daysLeft == 1 ? '' : 's'}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold, color: color),
                ),
                const SizedBox(height: 4),
                Text(
                  eligible
                      ? 'At least ${EligibilityChecker.intervalDays} days have passed since your last donation.'
                      : 'Whole blood donors need a ${EligibilityChecker.intervalDays}-day gap between donations.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(8),
                  color: color,
                  backgroundColor: Colors.white,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.history),
                title: const Text('Last confirmed donation'),
                subtitle: Text(last == null ? 'No donation recorded yet' : df.format(last.toLocal())),
              ),
              ListTile(
                leading: const Icon(Icons.event_available),
                title: const Text('Next eligible date'),
                subtitle: Text(next == null
                    ? 'Now'
                    : '${df.format(next)} (UTC)${eligible ? '' : ' · $daysLeft day${daysLeft == 1 ? '' : 's'} to wait'}'),
              ),
              ListTile(
                leading: const Icon(Icons.bloodtype),
                title: const Text('Blood group'),
                subtitle: Text(user.bloodGroup ?? 'Not set'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text('Quick self-check',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        const Text(
          'Tick what applies to you. This is only a reminder for yourself and is not saved.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
        CheckboxListTile(
          value: _age,
          onChanged: (v) => setState(() => _age = v ?? false),
          title: const Text('I am between 18 and 65 years old'),
        ),
        CheckboxListTile(
          value: _weight,
          onChanged: (v) => setState(() => _weight = v ?? false),
          title: const Text('I weigh at least 50 kg'),
        ),
        CheckboxListTile(
          value: _well,
          onChanged: (v) => setState(() => _well = v ?? false),
          title: const Text('I feel healthy and well today'),
        ),
        CheckboxListTile(
          value: _noRecentIllness,
          onChanged: (v) => setState(() => _noRecentIllness = v ?? false),
          title: const Text(
              'No fever, infection, surgery, tattoo or pregnancy recently'),
        ),
        if (_age && _weight && _well && _noRecentIllness)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Looks good. Remember to eat, drink water and rest well before donating.',
              style: TextStyle(color: AppColors.success),
            ),
          ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.info.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.medical_information, color: AppColors.info),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Blood Connect only tracks the 90-day interval. Hospital or '
                  'blood bank staff screen every donor and make the final '
                  'medical decision.',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
