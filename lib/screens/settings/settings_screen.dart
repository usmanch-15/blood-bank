import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../constants/app_colors.dart';
import '../../controllers/locale_controller.dart';
import '../../controllers/theme_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../services/settings_service.dart';
import '../../utils/feedback.dart';
import '../../utils/location_helper.dart';
import '../../widgets/change_password_form.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';
import '../auth/login_screen.dart';
import '../donor/donor_profile_screen.dart';
import 'about_screen.dart';
import 'change_email_screen.dart';
import 'help_support_screen.dart';
import 'my_reports_screen.dart';
import 'phone_settings_screen.dart';

/// Settings Screen covering profile, notifications, availability, location,
/// theme/language appearance, support, and account security.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SettingsService _settingsService = SettingsService();

  bool _isSaving = false;

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError
                ? AppColors.adaptiveError(context)
                : AppColors.adaptiveSuccess(context),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).settings)),
      body: AmbientBackdrop(
        child: StreamBuilder<dynamic>(
        stream: _settingsService.profileStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Padding(
              padding: dashboardInsets(context),
              child: const PremiumLoading(rows: 4),
            );
          }
          if (snapshot.hasError) {
            return PremiumErrorState(
              message: AppFeedback.message(snapshot.error!),
              onRetry: () => setState(() {}),
            );
          }
          if (!snapshot.hasData || !(snapshot.data.exists as bool)) {
            return PremiumEmptyState(
              icon: Icons.person_off_outlined,
              title: dashboardText(
                context,
                'Profile not found.',
                'پروفائل نہیں ملا۔',
              ),
            );
          }

          final data = Map<String, dynamic>.from(snapshot.data.data() ?? {});
          final isDonor = data['isDonor'] == true || data['role'] == 'donor';

          return ListView(
            padding: dashboardInsets(context),
            children: [
              _sectionHeader(
                dashboardText(context, 'Profile', 'پروفائل'),
                Icons.person_outline_rounded,
              ),
              _ProfileTile(data: data, settingsService: _settingsService),

              const SizedBox(height: 8),
              _sectionHeader(
                dashboardText(context, 'Notifications', 'اطلاعات'),
                Icons.notifications_outlined,
              ),
              _NotificationsTile(
                data: data,
                settingsService: _settingsService,
                onSnack: _showSnack,
              ),

              if (isDonor) ...[
                const SizedBox(height: 8),
                _sectionHeader(
                  dashboardText(context, 'Availability', 'دستیابی'),
                  Icons.favorite_outline,
                ),
                _AvailabilityTile(
                  data: data,
                  settingsService: _settingsService,
                  onSnack: _showSnack,
                ),
              ],

              const SizedBox(height: 8),
              _sectionHeader(
                dashboardText(
                  context,
                  'Location & Privacy',
                  'مقام اور رازداری',
                ),
                Icons.location_on_outlined,
              ),
              _LocationSharingTile(
                data: data,
                settingsService: _settingsService,
                onSnack: _showSnack,
              ),

              const SizedBox(height: 8),
              _sectionHeader(
                dashboardText(context, 'Appearance', 'ظاہری شکل'),
                Icons.palette_outlined,
              ),
              const _AppearanceTile(),
              const _LanguageTile(),

              const SizedBox(height: 8),
              _sectionHeader(
                dashboardText(context, 'Support & About', 'مدد اور معلومات'),
                Icons.help_outline_rounded,
              ),
              const _SupportAboutTile(),

              const SizedBox(height: 8),
              _sectionHeader(
                dashboardText(
                  context,
                  'Account & Security',
                  'اکاؤنٹ اور سیکیورٹی',
                ),
                Icons.lock_outline_rounded,
              ),
              _AccountSecurityTile(
                settingsService: _settingsService,
                onSnack: _showSnack,
                isSaving: _isSaving,
                setSaving: (v) => setState(() => _isSaving = v),
              ),

              const SizedBox(height: 24),
            ],
          );
        },
      ),
      ),
    );
  }

  Widget _sectionHeader(String title, IconData icon) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 14, 4, 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: c.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
              color: c.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  final Map<String, dynamic> data;
  final SettingsService settingsService;

  const _ProfileTile({required this.data, required this.settingsService});

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      child: Column(
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(data['name']?.toString() ?? 'No name set'),
            subtitle: Text(data['email']?.toString() ?? ''),
            trailing: IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: dashboardText(
                context,
                'Edit profile',
                'پروفائل میں ترمیم',
              ),
              onPressed: () => _openEditProfileSheet(context),
            ),
          ),
          const Divider(height: 1),
          StreamBuilder<String?>(
            stream: settingsService.phoneStream(),
            builder: (context, snapshot) {
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.phone_outlined),
                title: Text(dashboardText(context, 'Phone', 'فون')),
                trailing: const Icon(Icons.verified_user_outlined),
                onTap:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PhoneSettingsScreen(),
                      ),
                    ),
                subtitle: Text(
                  (snapshot.data == null || snapshot.data!.isEmpty)
                      ? 'Not set'
                      : snapshot.data!,
                ),
              );
            },
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.water_drop_outlined),
            title: Text(dashboardText(context, 'Blood Group', 'بلڈ گروپ')),
            subtitle: Text(data['bloodGroup']?.toString() ?? 'Not set'),
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.home_outlined),
            title: Text(dashboardText(context, 'Address', 'پتہ')),
            subtitle: Text(data['address']?.toString() ?? 'Not set'),
          ),
        ],
      ),
    );
  }

  Future<void> _openEditProfileSheet(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DonorProfileScreen(userData: Map.of(data)),
      ),
    );
  }
}

class _NotificationsTile extends StatefulWidget {
  final Map<String, dynamic> data;
  final SettingsService settingsService;
  final void Function(String, {bool isError}) onSnack;

  const _NotificationsTile({
    required this.data,
    required this.settingsService,
    required this.onSnack,
  });

  @override
  State<_NotificationsTile> createState() => _NotificationsTileState();
}

class _NotificationsTileState extends State<_NotificationsTile> {
  bool? _masterOverride;
  bool? _sosOverride;
  bool? _rewardsOverride;
  bool? _announcementsOverride;

  @override
  void didUpdateWidget(covariant _NotificationsTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data['notificationsEnabled'] !=
        widget.data['notificationsEnabled']) {
      _masterOverride = null;
    }
    if (oldWidget.data['notificationPrefs'] !=
        widget.data['notificationPrefs']) {
      _sosOverride = null;
      _rewardsOverride = null;
      _announcementsOverride = null;
    }
  }

  Future<void> _toggle({
    bool? masterEnabled,
    bool? sosAlerts,
    bool? rewardUpdates,
    bool? adminAnnouncements,
  }) async {
    setState(() {
      if (masterEnabled != null) _masterOverride = masterEnabled;
      if (sosAlerts != null) _sosOverride = sosAlerts;
      if (rewardUpdates != null) _rewardsOverride = rewardUpdates;
      if (adminAnnouncements != null) {
        _announcementsOverride = adminAnnouncements;
      }
    });
    try {
      await widget.settingsService.updateNotificationPref(
        masterEnabled: masterEnabled,
        sosAlerts: sosAlerts,
        rewardUpdates: rewardUpdates,
        adminAnnouncements: adminAnnouncements,
      );
      if (masterEnabled != null) {
        widget.onSnack(
          masterEnabled
              ? 'Notifications turned on'
              : 'Notifications turned off — you will not receive SOS alerts.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (masterEnabled != null) _masterOverride = null;
        if (sosAlerts != null) _sosOverride = null;
        if (rewardUpdates != null) _rewardsOverride = null;
        if (adminAnnouncements != null) _announcementsOverride = null;
      });
      widget.onSnack(AppFeedback.message(e), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final masterEnabled =
        _masterOverride ?? (widget.data['notificationsEnabled'] != false);
    final prefs =
        Map<String, dynamic>.from(widget.data['notificationPrefs'] ?? {});
    final sosAlerts = _sosOverride ?? (prefs['sosAlerts'] != false);
    final rewardUpdates = _rewardsOverride ?? (prefs['rewardUpdates'] != false);
    final adminAnnouncements =
        _announcementsOverride ?? (prefs['adminAnnouncements'] != false);
    final primary = Theme.of(context).colorScheme.primary;

    return DashboardPanel(
      child: Column(
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              dashboardText(
                context,
                'Push Notifications',
                'پش اطلاعات',
              ),
            ),
            subtitle: Text(
              dashboardText(
                context,
                'Master switch for all notifications',
                'تمام اطلاعات کے لیے بنیادی سوئچ',
              ),
            ),
            value: masterEnabled,
            activeThumbColor: primary,
            onChanged: (v) => _toggle(masterEnabled: v),
          ),
          const Divider(height: 1),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              dashboardText(
                context,
                'SOS Emergency Alerts',
                'ہنگامی SOS الرٹس',
              ),
            ),
            value: masterEnabled && sosAlerts,
            activeThumbColor: primary,
            onChanged:
                masterEnabled ? (v) => _toggle(sosAlerts: v) : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              dashboardText(context, 'Reward Updates', 'انعامات کی اپڈیٹس'),
            ),
            value: masterEnabled && rewardUpdates,
            activeThumbColor: primary,
            onChanged:
                masterEnabled ? (v) => _toggle(rewardUpdates: v) : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              dashboardText(
                context,
                'Admin Announcements',
                'ایڈمن اعلانات',
              ),
            ),
            value: masterEnabled && adminAnnouncements,
            activeThumbColor: primary,
            onChanged:
                masterEnabled
                    ? (v) => _toggle(adminAnnouncements: v)
                    : null,
          ),
        ],
      ),
    );
  }
}

class _AvailabilityTile extends StatelessWidget {
  final Map<String, dynamic> data;
  final SettingsService settingsService;
  final void Function(String, {bool isError}) onSnack;

  const _AvailabilityTile({
    required this.data,
    required this.settingsService,
    required this.onSnack,
  });

  @override
  Widget build(BuildContext context) {
    final isAvailable = data['isAvailable'] == true;

    return DashboardPanel(
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          dashboardText(
            context,
            'Available to Donate',
            'عطیہ کے لیے دستیاب',
          ),
        ),
        subtitle: Text(
          isAvailable
              ? 'You will appear in nearby donor searches.'
              : 'You are hidden from nearby donor searches.',
        ),
        value: isAvailable,
        activeThumbColor: Theme.of(context).colorScheme.primary,
        onChanged: (v) async {
          await settingsService.setAvailability(v);
          onSnack(
            v
                ? 'You are now marked as Available.'
                : 'You are now marked as Unavailable.',
          );
        },
      ),
    );
  }
}

class _LocationSharingTile extends StatelessWidget {
  final Map<String, dynamic> data;
  final SettingsService settingsService;
  final void Function(String, {bool isError}) onSnack;

  const _LocationSharingTile({
    required this.data,
    required this.settingsService,
    required this.onSnack,
  });

  @override
  Widget build(BuildContext context) {
    final locationEnabled = data['locationSharingEnabled'] == true;
    final c = Theme.of(context).colorScheme;

    return DashboardPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              dashboardText(
                context,
                'Share My Location',
                'میرا مقام شیئر کریں',
              ),
            ),
            subtitle: const Text(
              'Needed so nearby blood requests can find you during emergencies.',
            ),
            value: locationEnabled,
            activeThumbColor: c.primary,
            onChanged: (v) async {
              try {
                await settingsService.setLocationSharing(v);
              } catch (e) {
                if (!context.mounted) return;
                onSnack(
                  e is LocationOutsidePakistan
                      ? AppLocalizations.of(context).locationInsidePakistan
                      : AppFeedback.message(e),
                  isError: true,
                );
                return;
              }
              onSnack(
                v
                    ? 'Location sharing enabled.'
                    : 'Location sharing disabled — you will not appear in nearby searches until re-enabled.',
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'We only use your location to match you with nearby blood '
              'requests during emergencies. You can turn this off anytime.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageTile extends StatelessWidget {
  const _LanguageTile();

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<LocaleController>();
    return DashboardPanel(
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.language_outlined),
        title: const Text('Language / زبان'),
        subtitle: Text(controller.isUrdu ? 'اردو' : 'English'),
        trailing: const Icon(Icons.chevron_right),
        onTap:
            () => showModalBottomSheet<void>(
              context: context,
              builder:
                  (sheetContext) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const ListTile(
                          title: Text('Choose language / زبان منتخب کریں'),
                        ),
                        RadioGroup<String>(
                          groupValue: controller.locale.languageCode,
                          onChanged: (value) {
                            if (value != null) controller.setLanguage(value);
                            Navigator.pop(sheetContext);
                          },
                          child: const Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              RadioListTile<String>(
                                value: 'en',
                                title: Text('English'),
                              ),
                              RadioListTile<String>(
                                value: 'ur',
                                title: Text('اردو'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
            ),
      ),
    );
  }
}

class _AppearanceTile extends StatelessWidget {
  const _AppearanceTile();

  String _label(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'Light';
      case ThemeMode.dark:
        return 'Dark';
      case ThemeMode.system:
        return 'System default';
    }
  }

  IconData _icon(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return Icons.light_mode_outlined;
      case ThemeMode.dark:
        return Icons.dark_mode_outlined;
      case ThemeMode.system:
        return Icons.brightness_auto_outlined;
    }
  }

  void _openPicker(BuildContext context, ThemeController controller) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'App Theme',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              for (final mode in ThemeMode.values)
                RadioListTile<ThemeMode>(
                  value: mode,
                  // ignore: deprecated_member_use
                  groupValue: controller.themeMode,
                  activeColor: Theme.of(context).colorScheme.primary,
                  secondary: Icon(_icon(mode)),
                  title: Text(_label(mode)),
                  // ignore: deprecated_member_use
                  onChanged: (v) {
                    if (v != null) controller.setThemeMode(v);
                    Navigator.pop(sheetContext);
                  },
                ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeController = context.watch<ThemeController>();
    return DashboardPanel(
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(_icon(themeController.themeMode)),
        title: Text(dashboardText(context, 'Theme', 'تھیم')),
        subtitle: Text(_label(themeController.themeMode)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openPicker(context, themeController),
      ),
    );
  }
}

class _SupportAboutTile extends StatelessWidget {
  const _SupportAboutTile();

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      child: Column(
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.flag_outlined),
            title: Text(
              dashboardText(
                context,
                'My Reports / Support Status',
                'میری رپورٹس / سپورٹ اسٹیٹس',
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const MyReportsScreen()),
                ),
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.help_outline),
            title: Text(AppLocalizations.of(context).helpSupport),
            subtitle: const Text('FAQs and contact us'),
            trailing: const Icon(Icons.chevron_right),
            onTap:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
                ),
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.info_outline),
            title: Text(AppLocalizations.of(context).about),
            subtitle: const Text('Version, Terms, Privacy Policy'),
            trailing: const Icon(Icons.chevron_right),
            onTap:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AboutScreen()),
                ),
          ),
        ],
      ),
    );
  }
}

class _AccountSecurityTile extends StatelessWidget {
  final SettingsService settingsService;
  final void Function(String, {bool isError}) onSnack;
  final bool isSaving;
  final void Function(bool) setSaving;

  const _AccountSecurityTile({
    required this.settingsService,
    required this.onSnack,
    required this.isSaving,
    required this.setSaving,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return DashboardPanel(
      child: Column(
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.lock_outline),
            title: Text(
              dashboardText(context, 'Change Password', 'پاس ورڈ تبدیل کریں'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openChangePasswordSheet(context),
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.alternate_email),
            title: Text(AppLocalizations.of(context).changeEmail),
            trailing: const Icon(Icons.chevron_right),
            onTap:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ChangeEmailScreen()),
                ),
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.download_outlined),
            title: Text(
              dashboardText(
                context,
                'Download My Data',
                'میرا ڈیٹا ڈاؤن لوڈ کریں',
              ),
            ),
            subtitle: const Text('Export your profile & donation history'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _downloadMyData(context),
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.logout,
              color: AppColors.adaptiveWarning(context),
            ),
            title: Text(dashboardText(context, 'Logout', 'لاگ آؤٹ')),
            onTap: () => _confirmLogout(context),
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: false,
            leading: Icon(Icons.delete_forever, color: c.onSurfaceVariant),
            title: Text(
              'Delete Account (Unavailable)',
              style: TextStyle(color: c.onSurfaceVariant),
            ),
            subtitle: const Text(
              'Requires Firebase Functions backend. Contact support to deactivate.',
            ),
            onTap: () => _confirmDelete(context),
          ),
        ],
      ),
    );
  }

  Future<void> _downloadMyData(BuildContext context) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder:
          (_) => const AlertDialog(
            content: Row(
              children: [
                CircularProgressIndicator(),
                SizedBox(width: 20),
                Expanded(child: Text('Preparing your data...')),
              ],
            ),
          ),
    );
    try {
      final export = await settingsService.exportUserData();
      if (context.mounted) Navigator.pop(context);
      await Share.share(export, subject: 'My Blood Connect Data');
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context);
        onSnack(AppFeedback.message(e), isError: true);
      }
    }
  }

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(dashboardText(context, 'Logout?', 'لاگ آؤٹ؟')),
            content: const Text('Are you sure you want to logout?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(AppLocalizations.of(context).cancel),
              ),
              TextButton(
                onPressed: () async {
                  Navigator.pop(dialogContext);
                  await settingsService.logout();
                  if (context.mounted) {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                      (route) => false,
                    );
                  }
                },
                child: Text(
                  dashboardText(context, 'Logout', 'لاگ آؤٹ'),
                  style: TextStyle(color: AppColors.adaptiveError(context)),
                ),
              ),
            ],
          ),
    );
  }

  void _confirmDelete(BuildContext context) {
    onSnack(
      'Permanent account deletion requires the Firebase Cloud Functions '
      'backend (disabled on Spark plan). Please contact an administrator to '
      'deactivate your account.',
      isError: true,
    );
  }

  Future<void> _openChangePasswordSheet(BuildContext context) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder:
          (_) => ChangePasswordForm(
            onSave:
                (current, next) => settingsService.changePassword(
                  currentPassword: current,
                  newPassword: next,
                ),
          ),
    );
    if (saved == true) onSnack('Password changed successfully.');
  }
}
