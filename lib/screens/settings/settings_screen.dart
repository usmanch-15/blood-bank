import 'my_reports_screen.dart';
import 'phone_settings_screen.dart';
import '../../widgets/change_password_form.dart';
import '../donor/donor_profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../constants/app_colors.dart';
import '../../controllers/theme_controller.dart';
import '../../controllers/locale_controller.dart';
import '../../services/settings_service.dart';
import '../../services/workflow_service.dart';
import '../auth/login_screen.dart';
import 'help_support_screen.dart';
import 'about_screen.dart';
import 'change_email_screen.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/location_helper.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';

/// ✅ PHASE 1 — Settings Screen
///
/// Covers:
///  - Profile (name, phone, blood group, address)
///  - Account & Security (change password, logout, delete account)
///  - Notifications (master toggle + 3 category toggles)
///  - Donor availability toggle
///  - Location sharing toggle
///
/// Uses SettingsService for all Firestore/Auth reads & writes.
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
        backgroundColor: isError ? Colors.red : Colors.green,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          AppLocalizations.of(context).settings,
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        flexibleSpace: Container(
          decoration: const BoxDecoration(gradient: AppColors.primaryGradient),
        ),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: StreamBuilder<dynamic>(
        stream: _settingsService.profileStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dashboardText(
                      context,
                      'Could not load settings. Check your connection and retry.',
                      'ترتیبات لوڈ نہیں ہو سکیں۔ انٹرنیٹ چیک کریں اور دوبارہ کوشش کریں۔',
                    ),
                    textAlign: TextAlign.center,
                  ),
                  TextButton(
                    onPressed: () => setState(() {}),
                    child: Text(AppLocalizations.of(context).retry),
                  ),
                ],
              ),
            );
          }
          if (!snapshot.hasData || !(snapshot.data.exists as bool)) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dashboardText(
                      context,
                      'Your profile could not be found.',
                      'آپ کا پروفائل نہیں ملا۔',
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {}),
                    child: Text(AppLocalizations.of(context).retry),
                  ),
                ],
              ),
            );
          }

          final data = Map<String, dynamic>.from(snapshot.data.data() ?? {});
          final isDonor = data['isDonor'] == true || data['role'] == 'donor';

          return ListView(
            padding: const EdgeInsets.symmetric(vertical: 12),
            children: [
              _sectionHeader('Profile', Icons.person_outline_rounded),
              _ProfileTile(data: data, settingsService: _settingsService),

              const SizedBox(height: 8),
              _sectionHeader('Notifications', Icons.notifications_outlined),
              _NotificationsTile(
                data: data,
                settingsService: _settingsService,
                onSnack: _showSnack,
              ),

              if (isDonor) ...[
                const SizedBox(height: 8),
                _sectionHeader('Availability', Icons.favorite_outline),
                _AvailabilityTile(
                  data: data,
                  settingsService: _settingsService,
                  onSnack: _showSnack,
                ),
                _EmergencyPhoneCallsTile(
                  data: data,
                  settingsService: _settingsService,
                  onSnack: _showSnack,
                ),
              ],

              const SizedBox(height: 8),
              _sectionHeader('Location & Privacy', Icons.location_on_outlined),
              _LocationSharingTile(
                data: data,
                settingsService: _settingsService,
                onSnack: _showSnack,
              ),

              const SizedBox(height: 8),
              _sectionHeader('Appearance', Icons.palette_outlined),
              const _AppearanceTile(),
              const _LanguageTile(),

              const SizedBox(height: 8),
              _sectionHeader('Support & About', Icons.help_outline_rounded),
              const _SupportAboutTile(),

              const SizedBox(height: 8),
              _sectionHeader('Account & Security', Icons.lock_outline_rounded),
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
    );
  }

  // ✅ POLISH — icon + bolder label instead of a bare line of red text,
  // so each section reads as a distinct group at a glance.
  Widget _sectionHeader(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 16, 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppColors.primaryRed),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryRed,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════ PROFILE ═══════════════════════════

class _ProfileTile extends StatelessWidget {
  final Map<String, dynamic> data;
  final SettingsService settingsService;

  const _ProfileTile({required this.data, required this.settingsService});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(data['name']?.toString() ?? 'No name set'),
            subtitle: Text(data['email']?.toString() ?? ''),
            trailing: IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _openEditProfileSheet(context),
            ),
          ),
          StreamBuilder<String?>(
            stream: settingsService.phoneStream(),
            builder: (context, snapshot) {
              return ListTile(
                leading: const Icon(Icons.phone_outlined),
                title: const Text('Phone'),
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
          ListTile(
            leading: const Icon(Icons.water_drop_outlined),
            title: const Text('Blood Group'),
            subtitle: Text(data['bloodGroup']?.toString() ?? 'Not set'),
          ),
          ListTile(
            leading: const Icon(Icons.home_outlined),
            title: const Text('Address'),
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

class _NotificationsTile extends StatelessWidget {
  final Map<String, dynamic> data;
  final SettingsService settingsService;
  final void Function(String, {bool isError}) onSnack;

  const _NotificationsTile({
    required this.data,
    required this.settingsService,
    required this.onSnack,
  });

  @override
  Widget build(BuildContext context) {
    final masterEnabled = data['notificationsEnabled'] != false; // default true
    final prefs = Map<String, dynamic>.from(data['notificationPrefs'] ?? {});
    final sosAlerts = prefs['sosAlerts'] != false;
    final rewardUpdates = prefs['rewardUpdates'] != false;
    final adminAnnouncements = prefs['adminAnnouncements'] != false;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          SwitchListTile(
            title: const Text('Push Notifications'),
            subtitle: const Text('Master switch for all notifications'),
            value: masterEnabled,
            activeThumbColor: AppColors.primaryRed,
            onChanged: (v) async {
              await settingsService.updateNotificationPref(masterEnabled: v);
              onSnack(
                v
                    ? 'Notifications turned on'
                    : 'Notifications turned off — you will not receive SOS alerts.',
              );
            },
          ),
          const Divider(height: 1),
          SwitchListTile(
            title: const Text('SOS Emergency Alerts'),
            value: masterEnabled && sosAlerts,
            activeThumbColor: AppColors.primaryRed,
            onChanged:
                masterEnabled
                    ? (v) async {
                      await settingsService.updateNotificationPref(
                        sosAlerts: v,
                      );
                    }
                    : null,
          ),
          SwitchListTile(
            title: const Text('Reward Updates'),
            value: masterEnabled && rewardUpdates,
            activeThumbColor: AppColors.primaryRed,
            onChanged:
                masterEnabled
                    ? (v) async {
                      await settingsService.updateNotificationPref(
                        rewardUpdates: v,
                      );
                    }
                    : null,
          ),
          SwitchListTile(
            title: const Text('Admin Announcements'),
            value: masterEnabled && adminAnnouncements,
            activeThumbColor: AppColors.primaryRed,
            onChanged:
                masterEnabled
                    ? (v) async {
                      await settingsService.updateNotificationPref(
                        adminAnnouncements: v,
                      );
                    }
                    : null,
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════ AVAILABILITY ═══════════════════════════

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

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: SwitchListTile(
        title: const Text('Available to Donate'),
        subtitle: Text(
          isAvailable
              ? 'You will appear in nearby donor searches.'
              : 'You are hidden from nearby donor searches.',
        ),
        value: isAvailable,
        activeThumbColor: AppColors.primaryRed,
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

// ═══════════════════════════ LOCATION SHARING ═══════════════════════════

class _EmergencyPhoneCallsTile extends StatefulWidget {
  final Map<String, dynamic> data;
  final SettingsService settingsService;
  final void Function(String, {bool isError}) onSnack;

  const _EmergencyPhoneCallsTile({
    required this.data,
    required this.settingsService,
    required this.onSnack,
  });

  @override
  State<_EmergencyPhoneCallsTile> createState() =>
      _EmergencyPhoneCallsTileState();
}

class _EmergencyPhoneCallsTileState extends State<_EmergencyPhoneCallsTile> {
  late Future<String?> _phoneFuture;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _phoneFuture = widget.settingsService.getVerifiedPhoneOnce();
  }

  Future<void> _openPhoneSettings() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PhoneSettingsScreen()),
    );
    if (mounted) {
      setState(
        () => _phoneFuture = widget.settingsService.getVerifiedPhoneOnce(),
      );
    }
  }

  Future<bool> _confirmConsent() async =>
      await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder:
            (context) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dashboardText(
                        context,
                        'Emergency phone calls',
                        'ہنگامی فون کالز',
                      ),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      dashboardText(
                        context,
                        'When matched for an SOS, the app may call your verified number with a short message. Press 1 to accept. If the call is not answered or your phone has no push token, an SMS fallback may be sent. Your number is shared with the requester only after you accept.',
                        'ایس او ایس کے لیے منتخب ہونے پر ایپ آپ کے تصدیق شدہ نمبر پر مختصر کال کر سکتی ہے۔ قبول کرنے کے لیے 1 دبائیں۔ کال کا جواب نہ ملے یا پش ٹوکن نہ ہو تو ایس ایم ایس بھی بھیجا جا سکتا ہے۔ آپ کا نمبر صرف قبول کرنے کے بعد درخواست کرنے والے کو دیا جائے گا۔',
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(
                          dashboardText(
                            context,
                            'I agree and enable calls',
                            'میں متفق ہوں، کالز فعال کریں',
                          ),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(
                        dashboardText(context, 'Cancel', 'منسوخ کریں'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      ) ??
      false;

  Future<void> _change(bool enabled) async {
    if (_saving) return;
    if (enabled) {
      String? phone;
      try {
        phone = await widget.settingsService.getVerifiedPhoneOnce();
      } catch (error) {
        if (mounted) widget.onSnack(AppFeedback.message(error), isError: true);
        return;
      }
      if (!mounted) return;
      if (phone == null) {
        widget.onSnack(
          dashboardText(
            context,
            'Verify a phone number before enabling emergency calls.',
            'ہنگامی کالز فعال کرنے سے پہلے فون نمبر کی تصدیق کریں۔',
          ),
          isError: true,
        );
        await _openPhoneSettings();
        return;
      }
      if (!await _confirmConsent() || !mounted) return;
      setState(() => _saving = true);
      try {
        await WorkflowService.call('syncVerifiedPhone');
      } catch (error) {
        if (mounted) {
          widget.onSnack(
            '${dashboardText(context, 'Could not verify your phone with the SOS service.', 'ایس او ایس سروس سے فون کی تصدیق نہیں ہو سکی۔')} ${AppFeedback.message(error)}',
            isError: true,
          );
        }
        return;
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }
    setState(() => _saving = true);
    try {
      await widget.settingsService.setEmergencyPhoneCallsAllowed(enabled);
      if (mounted) {
        widget.onSnack(
          enabled
              ? dashboardText(
                context,
                'Emergency calls enabled.',
                'ہنگامی کالز فعال ہیں۔',
              )
              : dashboardText(
                context,
                'Emergency calls disabled.',
                'ہنگامی کالز بند ہیں۔',
              ),
        );
      }
    } catch (error) {
      if (mounted) {
        widget.onSnack(AppFeedback.message(error), isError: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.data['allowEmergencyPhoneCalls'] == true;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: FutureBuilder<String?>(
        future: _phoneFuture,
        builder: (context, snapshot) {
          final hasPhone = snapshot.data?.isNotEmpty == true;
          return Column(
            children: [
              SwitchListTile(
                title: Text(
                  dashboardText(
                    context,
                    'Allow emergency phone calls',
                    'ہنگامی فون کالز کی اجازت دیں',
                  ),
                ),
                subtitle: Text(
                  dashboardText(
                    context,
                    'Off by default. Calls are only for SOS alerts.',
                    'پہلے سے بند ہے۔ کال صرف ایس او ایس کے لیے ہوگی۔',
                  ),
                ),
                value: enabled,
                onChanged: _saving || !hasPhone ? null : _change,
              ),
              if (!hasPhone)
                ListTile(
                  leading: const Icon(Icons.phone_android),
                  title: Text(
                    dashboardText(
                      context,
                      'A verified phone number is required.',
                      'تصدیق شدہ فون نمبر ضروری ہے۔',
                    ),
                  ),
                  trailing: TextButton(
                    onPressed:
                        snapshot.connectionState == ConnectionState.waiting
                            ? null
                            : _openPhoneSettings,
                    child: Text(dashboardText(context, 'Add', 'شامل کریں')),
                  ),
                ),
            ],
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

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          SwitchListTile(
            title: const Text('Share My Location'),
            subtitle: const Text(
              'Needed so nearby blood requests can find you during emergencies.',
            ),
            value: locationEnabled,
            activeThumbColor: AppColors.primaryRed,
            onChanged: (v) async {
              try {
                await settingsService.setLocationSharing(v);
              } catch (e) {
                if (!context.mounted) return;
                onSnack(
                  e is LocationOutsidePakistan
                      ? AppLocalizations.of(context).locationInsidePakistan
                      : AppLocalizations.of(context).operationFailed,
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
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'We only use your location to match you with nearby blood '
              'requests during emergencies. You can turn this off anytime.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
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
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: ListTile(
        leading: const Icon(Icons.language_outlined),
        title: Text(dashboardText(context, 'Language', 'زبان')),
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
                        ListTile(
                          title: Text(
                            dashboardText(
                              context,
                              'Choose language',
                              'زبان منتخب کریں',
                            ),
                          ),
                        ),
                        RadioGroup<String>(
                          groupValue: controller.locale.languageCode,
                          onChanged: (value) {
                            if (value != null) controller.setLanguage(value);
                            Navigator.pop(sheetContext);
                          },
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const RadioListTile<String>(
                                value: 'en',
                                title: Text('English'),
                              ),
                              const RadioListTile<String>(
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

// ═══════════════════════════ APPEARANCE ═══════════════════════════

class _AppearanceTile extends StatelessWidget {
  const _AppearanceTile();

  String _label(BuildContext context, ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return dashboardText(context, 'Light', 'روشن');
      case ThemeMode.dark:
        return dashboardText(context, 'Dark', 'گہرا');
      case ThemeMode.system:
        return dashboardText(context, 'System default', 'سسٹم کی ترتیب');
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    dashboardText(context, 'App theme', 'ایپ کا تھیم'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              for (final mode in ThemeMode.values)
                RadioListTile<ThemeMode>(
                  value: mode,
                  // ignore: deprecated_member_use
                  groupValue: controller.themeMode,
                  activeColor: AppColors.primaryRed,
                  secondary: Icon(_icon(mode)),
                  title: Text(_label(context, mode)),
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
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: ListTile(
        leading: Icon(_icon(themeController.themeMode)),
        title: Text(dashboardText(context, 'Theme', 'تھیم')),
        subtitle: Text(_label(context, themeController.themeMode)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openPicker(context, themeController),
      ),
    );
  }
}

// ═══════════════════════════ SUPPORT & ABOUT ═══════════════════════════

class _SupportAboutTile extends StatelessWidget {
  const _SupportAboutTile();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('My Reports / Support Status'),
            onTap:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const MyReportsScreen()),
                ),
          ),
          ListTile(
            leading: const Icon(Icons.help_outline),
            title: const Text('Help & Support'),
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
            leading: const Icon(Icons.info_outline),
            title: const Text('About'),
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

// ═══════════════════════════ ACCOUNT & SECURITY ═══════════════════════════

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
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Change Password'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openChangePasswordSheet(context),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.alternate_email),
            title: const Text('Change Email'),
            trailing: const Icon(Icons.chevron_right),
            onTap:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ChangeEmailScreen()),
                ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: const Text('Download My Data'),
            subtitle: const Text('Export your profile & donation history'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _downloadMyData(context),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.orange),
            title: const Text('Logout'),
            onTap: () => _confirmLogout(context),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text(
              'Delete Account',
              style: TextStyle(color: Colors.red),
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
      if (context.mounted) Navigator.pop(context); // close loading dialog
      await Share.share(export, subject: 'My Smart Blood Bank Data');
    } catch (e) {
      if (context.mounted) {
        Navigator.pop(context); // close loading dialog
        onSnack('Could not export data: $e', isError: true);
      }
    }
  }

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Logout?'),
            content: const Text('Are you sure you want to logout?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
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
                child: const Text(
                  'Logout',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
    );
  }

  void _confirmDelete(BuildContext context) {
    showDialog(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Delete Account?'),
            content: const Text(
              'This will permanently disable your account. This action cannot '
              'be undone. Are you sure?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () async {
                  Navigator.pop(dialogContext);
                  try {
                    await settingsService.deleteAccount();
                    if (context.mounted) {
                      Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                        (route) => false,
                      );
                    }
                  } catch (e) {
                    onSnack(
                      'Could not delete account: please logout and login '
                      'again, then retry. ($e)',
                      isError: true,
                    );
                  }
                },
                child: const Text(
                  'Delete',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            ],
          ),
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
