import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/eligibility_checker.dart';
import 'schedule_donation_screen.dart';
import 'widgets/donor_widgets.dart';

/// Shows whether the donor may donate again (90-day rule, UTC days), the
/// donor's upcoming donation appointments with a "Schedule donation" button
/// (ScheduleDonationScreen), and an honest self-check. The checklist here is
/// not stored; age and weight are declared when booking. Hospital staff make
/// the final medical decision.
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
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('eligibility.title'))),
      body: _stream == null
          ? EmptyState(
              icon: Icons.lock_outline,
              title: l.t('donor.signInAgain'),
            )
          : StreamBuilder<UserModel?>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorState(
                    message: l.m(friendlyError(snap.error)),
                    onRetry: () =>
                        setState(() => _stream = _db.streamUser(_uid!)),
                  );
                }
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final user = snap.data;
                if (user == null) {
                  return EmptyState(
                    icon: Icons.person_off,
                    title: l.t('donor.profileNotFound'),
                    message: l.t('donor.profileNotFound.body'),
                  );
                }
                return _body(user);
              },
            ),
    );
  }

  Widget _body(UserModel user) {
    final l = context.l10n;
    final last = user.lastDonationDate;
    final eligible = EligibilityChecker.isEligible(last);
    final daysLeft = EligibilityChecker.daysUntilEligible(last);
    final next = EligibilityChecker.nextEligibleDate(last);
    final since = EligibilityChecker.daysSinceLastDonation(last);
    final df = DateFormat('EEE, d MMM yyyy', l.localeName);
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
                ExcludeSemantics(
                  child: Icon(
                    eligible ? Icons.check_circle : Icons.hourglass_top,
                    size: 56,
                    color: color,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  eligible
                      ? l.t('eligibility.canDonate')
                      : l.tp('eligibility.waitDays', daysLeft),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.readableOn(
                      color,
                      Theme.of(context).brightness,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  l.t(eligible ? 'eligibility.passed' : 'eligibility.gap', {
                    'days': EligibilityChecker.intervalDays,
                  }),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  semanticsLabel: l.t('eligibility.progress'),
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
                title: Text(l.t('eligibility.last')),
                subtitle: Text(
                  last == null
                      ? l.t('eligibility.noDonation')
                      : df.format(last.toLocal()),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.event_available),
                title: Text(l.t('eligibility.next')),
                subtitle: Text(
                  next == null
                      ? l.t('eligibility.now')
                      : '${df.format(next)} (UTC)${eligible ? '' : ' · ${l.tp('eligibility.daysToWait', daysLeft)}'}',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.bloodtype),
                title: Text(l.t('signup.bloodGroup')),
                subtitle: Text(user.bloodGroup ?? l.t('donor.notSet')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppointmentsSection(uid: user.uid, lastDonationDate: last),
        const SizedBox(height: 16),
        Text(
          l.t('eligibility.selfCheck'),
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          l.t('eligibility.selfCheck.hint'),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        CheckboxListTile(
          value: _age,
          onChanged: (v) => setState(() => _age = v ?? false),
          title: Text(l.t('eligibility.check.age')),
        ),
        CheckboxListTile(
          value: _weight,
          onChanged: (v) => setState(() => _weight = v ?? false),
          title: Text(l.t('eligibility.check.weight')),
        ),
        CheckboxListTile(
          value: _well,
          onChanged: (v) => setState(() => _well = v ?? false),
          title: Text(l.t('eligibility.check.well')),
        ),
        CheckboxListTile(
          value: _noRecentIllness,
          onChanged: (v) => setState(() => _noRecentIllness = v ?? false),
          title: Text(l.t('eligibility.check.illness')),
        ),
        if (_age && _weight && _well && _noRecentIllness)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              l.t('eligibility.looksGood'),
              style: TextStyle(
                color: AppColors.readableOn(
                  AppColors.success,
                  Theme.of(context).brightness,
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.info.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.medical_information, color: AppColors.info),
              const SizedBox(width: 8),
              Expanded(child: Text(l.t('eligibility.disclaimer'))),
            ],
          ),
        ),
      ],
    );
  }
}
