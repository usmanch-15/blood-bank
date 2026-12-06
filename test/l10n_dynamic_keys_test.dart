import 'package:bloodbank/l10n/app_localizations.dart';
import 'package:bloodbank/l10n/enum_labels.dart';
import 'package:bloodbank/l10n/strings_en.dart';
import 'package:bloodbank/l10n/strings_ur.dart';
import 'package:bloodbank/models/call_session_model.dart';
import 'package:bloodbank/models/conversation_model.dart';
import 'package:bloodbank/models/enums.dart';
import 'package:bloodbank/models/misuse_report_model.dart';
import 'package:bloodbank/models/reward_item_model.dart';
import 'package:bloodbank/screens/admin/admin_logic.dart';
import 'package:bloodbank/screens/donor/verification_upload_screen.dart';
import 'package:bloodbank/services/rewards_service.dart';
import 'package:bloodbank/utils/reward_tiers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Keys built at runtime (`t('x.${value}')`) cannot be found by the literal
/// key scan in l10n_test.dart, so every possible value is checked here.
void main() {
  final keys = <String>[
    for (final u in Urgency.values) 'enum.urgency.${u.value}',
    for (final s in RequestStatus.values) 'enum.requestStatus.${s.value}',
    for (final s in ReviewStatus.values) 'enum.reviewStatus.${s.value}',
    for (final s in CommitmentStatus.values) ...[
      'enum.commitment.${s.value}',
      'tracking.commitment.${s.value}',
    ],
    for (final s in DonationStatus.values) 'enum.donation.${s.value}',
    for (final s in VerificationStatus.values) 'enum.verification.${s.value}',
    for (final s in AccountStatus.values) 'enum.account.${s.value}',
    for (final r in UserRole.values) 'enum.role.${r.value}',
    for (final t in RewardTier.values) 'enum.tier.${t.value}',
    for (final c in CallStatus.values) 'enum.call.${c.name}',
    for (final t in ['none', 'on_the_way', 'arrived']) 'enum.travel.$t',
    for (final t in MisuseReportModel.reportTypes) 'reports.type.$t',
    for (final s in AdminSection.values) 'admin.section.${s.name}',
    for (final a in ['all', 'donors', 'receivers']) ...[
      'admin.broadcast.to.$a',
      'admin.broadcast.audience.$a',
    ],
    for (final k in chatReportReasons.keys) 'chat.reason.$k',
    for (final k in kVerificationDocumentTypes.keys) 'verifyUpload.docType.$k',
    for (final k in kDisputeReasons.keys) 'history.dispute.reason.$k',
    for (final s in [Redemption.pending, Redemption.fulfilled, Redemption.cancelled])
      'rewards.redemption.$s',
  ];

  test('every runtime-built key exists in English and Urdu', () {
    final missing = [
      for (final k in keys)
        if (!enStrings.containsKey(k) || !urStrings.containsKey(k)) k,
    ];
    expect(missing, isEmpty);
  });

  test('enum helpers return Urdu text in Urdu', () {
    const ur = AppLocalizations(Locale('ur'));
    const en = AppLocalizations(Locale('en'));
    expect(en.urgency(Urgency.critical), 'Critical');
    expect(ur.urgency(Urgency.critical), isNot('Critical'));
    expect(en.requestStatus(RequestStatus.partiallyFulfilled), 'Partially fulfilled');
    expect(ur.travelStatus('on_the_way'), urStrings['enum.travel.on_the_way']);
    expect(ur.travelStatus('garbage'), urStrings['enum.travel.none']);
    expect(en.rewardTier(RewardTier.gold), 'Gold');
  });
}
