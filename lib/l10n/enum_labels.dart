import '../models/call_session_model.dart';
import '../models/enums.dart';
import '../utils/reward_tiers.dart';
import 'app_localizations.dart';

/// Localised labels for model enums. Keys live in strings/enums.dart.
extension EnumLabels on AppLocalizations {
  String urgency(Urgency u) => t('enum.urgency.${u.value}');
  String requestStatus(RequestStatus s) => t('enum.requestStatus.${s.value}');
  String reviewStatus(ReviewStatus s) => t('enum.reviewStatus.${s.value}');

  /// Donor-perspective commitment label.
  String commitmentStatus(CommitmentStatus s) => t('enum.commitment.${s.value}');
  String donationStatus(DonationStatus s) => t('enum.donation.${s.value}');
  String verificationStatus(VerificationStatus s) =>
      t('enum.verification.${s.value}');
  String accountStatus(AccountStatus s) => t('enum.account.${s.value}');
  String userRole(UserRole r) => t('enum.role.${r.value}');
  String rewardTier(RewardTier tier) => t('enum.tier.${tier.value}');
  String callStatus(CallStatus s) => t('enum.call.${s.name}');

  /// 'none' | 'on_the_way' | 'arrived'.
  String travelStatus(String raw) =>
      t('enum.travel.${const {'on_the_way', 'arrived'}.contains(raw) ? raw : 'none'}');

  /// Misuse report type / status (keys in strings_en 'reports.*').
  String reportType(String raw) => t('reports.type.$raw');
  String reportStatus(String raw) => t('reports.status.$raw');
}
