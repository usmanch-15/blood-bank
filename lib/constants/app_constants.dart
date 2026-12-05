import '../models/enums.dart';

/// Application-wide constants. Enum string values live in
/// `lib/models/enums.dart`; the constants below mirror them for code that
/// still works with raw strings.
class AppConstants {
  AppConstants._();

  // App information
  static const String appName = 'Blood Connect';
  static const String appVersion = '1.0.0';

  // ---- Roles (users/{uid}.role) ----
  static const String roleUser = 'user';
  static const String roleAdmin = 'admin';

  /// Legacy: donor/receiver are a local [AppMode], not a stored role.
  /// New user docs must be created with [roleUser].
  static const String roleDonor = 'donor';
  static const String roleReceiver = 'receiver';

  // ---- Blood groups ----
  static const List<String> bloodGroups = [
    'A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', //
  ];

  // ---- Urgency (stored values) ----
  static const String urgencyCritical = 'critical';
  static const String urgencyUrgent = 'urgent';
  static const String urgencyNormal = 'normal';
  static const String urgencyLow = 'low';
  static List<String> get urgencyLevels =>
      [for (final u in Urgency.values) u.value];

  // ---- Request status ----
  static const String statusPending = 'pending';
  static const String statusAccepted = 'accepted';
  static const String statusPartiallyFulfilled = 'partially_fulfilled';
  static const String statusFulfilled = 'fulfilled';
  static const String statusCancelled = 'cancelled';
  static const String statusExpired = 'expired';
  static List<String> get openRequestStatuses =>
      [for (final s in RequestStatus.openStatuses) s.value];

  // ---- Business rules ----
  static const int minDaysBetweenDonations = 90;
  static const int pointsPerDonation = 50;
  static const int minUnitsPerRequest = 1;
  static const int maxUnitsPerRequest = 10;
  static const int locationPrecisionDecimals = 2;

  /// Discovery search radius bounds (km).
  static const double minSearchRadiusKm = 5;
  static const double maxSearchRadiusKm = 1000;
  static const double nearbyRadius = 10.0;

  // ---- Firestore collections ----
  static const String usersCollection = 'users';
  static const String userPrivateCollection = 'private';
  static const String userContactDoc = 'contact';
  static const String bloodRequestsCollection = 'blood_requests';
  static const String requestPrivateCollection = 'private';
  static const String requestDetailsDoc = 'details';
  static const String commitmentsCollection = 'commitments';
  static const String donationsCollection = 'donations';
  static const String notificationsCollection = 'notifications';
  static const String misuseReportsCollection = 'misuse_reports';
  static const String bloodDrivesCollection = 'blood_drives';

  // ---- Storage ----
  /// `users/{uid}/profile/{fileName}` — see storage.rules.
  static String profileImagePath(String uid, String fileName) =>
      'users/$uid/profile/$fileName';
  static const int maxProfileImageBytes = 5 * 1024 * 1024;

  @Deprecated('Use profileImagePath(uid, fileName)')
  static const String profileImagesPath = 'profile_images';
  static const String certificatesPath = 'certificates';


  // ---- Maps ----
  static const double defaultZoom = 14.0;
}
