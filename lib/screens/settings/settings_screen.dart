import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../models/user_model.dart';
import '../../services/app_mode_service.dart';
import '../../services/auth_service.dart';
import '../../services/firestore_service.dart';
import '../../services/locale_controller.dart';
import '../../services/theme_controller.dart';
import '../../utils/location_helper.dart';
import '../auth/auth_gate.dart';
import '../donor/donor_profile_screen.dart';
import '../legal/legal_screens.dart';
import 'about_screen.dart';
import 'account_security.dart';
import 'help_screen.dart';
import 'my_reports_screen.dart';
import 'settings_logic.dart';

/// App settings (spec 6.9): profile, notifications, availability, location
/// privacy, appearance, language, support, account & security, mode, sign out.
///
/// [embedded] = true renders only the list (for a dashboard tab that has its
/// own AppBar); otherwise a full page with an AppBar.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _db = FirestoreService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late final Stream<UserModel?> _user =
      _uid == null ? Stream.value(null) : _db.streamUser(_uid);
  late final Future<AppMode?> _mode = AppModeService.getMode();

  bool _saving = false;

  Future<void> _write(Map<String, dynamic> data) async {
    final uid = _uid;
    if (uid == null) return;
    setState(() => _saving = true);
    try {
      await _db.updateUser(uid, data);
    } catch (_) {
      if (mounted) _snack(context.l10n.t('settings.saveFailed'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(text)));

  Future<void> _setPref(UserModel u, String key, bool value) =>
      _write({'notificationPrefs': updatedPrefs(u.notificationPrefs, key, value)});

  Future<void> _setShareLocation(bool share) async {
    if (!share) {
      await _write(shareLocationUpdate(false));
      return;
    }
    setState(() => _saving = true);
    ({double lat, double lng})? loc;
    try {
      loc = await LocationHelper.getApproximateLocation();
    } catch (_) {
      loc = null;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    if (loc == null) {
      _snack(context.l10n.t('settings.locationUnavailable'));
    }
    await _write(shareLocationUpdate(true, approxLat: loc?.lat, approxLng: loc?.lng));
  }

  Future<void> _pickTheme() async {
    final controller = context.read<ThemeController>();
    final l = context.l10n;
    final picked = await showDialog<ThemeMode>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l.t('settings.theme')),
        children: [
          for (final m in [ThemeMode.light, ThemeMode.dark, ThemeMode.system])
            _ChoiceOption<ThemeMode>(
              value: m,
              selected: controller.mode == m,
              label: l.t('settings.theme.${m.name}'),
            ),
        ],
      ),
    );
    if (picked != null) await controller.setMode(picked);
  }

  Future<void> _pickLanguage() async {
    final controller = context.read<LocaleController>();
    final l = context.l10n;
    final picked = await showDialog<Locale>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l.t('settings.language')),
        children: [
          for (final loc in LocaleController.supported)
            _ChoiceOption<Locale>(
              value: loc,
              selected: controller.locale.languageCode == loc.languageCode,
              label: l.t('language.${loc.languageCode}'),
            ),
        ],
      ),
    );
    if (picked != null) await controller.setLocale(picked);
  }

  Future<void> _switchMode(AppMode? current) =>
      AppModeService.switchMode(context, to: (current ?? AppMode.receiver).other);

  Future<void> _signOut() async {
    final l = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('signOut.title')),
        content: Text(l.t('signOut.body')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l.t('common.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l.t('signOut.action'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await AuthService().signOut();
    if (mounted) AppRoutes.restart(context);
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final body = StreamBuilder<UserModel?>(
      stream: _user,
      builder: (context, snap) => _list(context, snap.data,
          loading: snap.connectionState == ConnectionState.waiting),
    );
    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('settings.title'))),
      body: body,
    );
  }

  Widget _list(BuildContext context, UserModel? u, {required bool loading}) {
    final l = context.l10n;
    final theme = context.watch<ThemeController>();
    final locale = context.watch<LocaleController>();
    final prefs = u?.notificationPrefs ?? const <String, bool>{};
    final master = prefsEnabled(prefs);
    final canEdit = u != null && !_saving;

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        if (_saving || loading) const LinearProgressIndicator(minHeight: 2),
        // ------------------------------------------------------- profile
        _Header(l.t('settings.section.profile')),
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text(u?.name.isNotEmpty == true ? u!.name : l.t('settings.profile')),
          subtitle: Text(u?.email ?? l.t('settings.profile.subtitle')),
          trailing: const Icon(Icons.chevron_right),
          enabled: u != null,
          onTap: u == null
              ? null
              : () => _push(DonorProfileScreen(user: u, embedded: false)),
        ),
        // ------------------------------------------------- notifications
        _Header(l.t('settings.section.notifications')),
        SwitchListTile(
          secondary: const Icon(Icons.notifications_outlined),
          title: Text(l.t('settings.notifications.all')),
          subtitle: Text(l.t('settings.notifications.all.subtitle')),
          value: master,
          onChanged: canEdit ? (v) => _setPref(u, NotificationPrefKeys.enabled, v) : null,
        ),
        for (final key in NotificationPrefKeys.categories)
          SwitchListTile(
            contentPadding: const EdgeInsetsDirectional.only(start: 72, end: 16),
            title: Text(l.t('settings.notifications.$key')),
            subtitle: Text(l.t('settings.notifications.$key.subtitle')),
            value: master && prefValue(prefs, key),
            onChanged: canEdit && master ? (v) => _setPref(u, key, v) : null,
          ),
        // -------------------------------------------------- availability
        _Header(l.t('settings.section.availability')),
        SwitchListTile(
          secondary: const Icon(Icons.volunteer_activism_outlined),
          title: Text(l.t('settings.available')),
          subtitle: Text(l.t((u?.isAvailable ?? true)
              ? 'settings.available.on'
              : 'settings.available.off')),
          value: u?.isAvailable ?? true,
          onChanged: canEdit ? (v) => _write({'isAvailable': v}) : null,
        ),
        // ----------------------------------------------------- privacy
        _Header(l.t('settings.section.privacy')),
        SwitchListTile(
          secondary: const Icon(Icons.location_on_outlined),
          title: Text(l.t('settings.shareLocation')),
          subtitle: Text(l.t('settings.shareLocation.subtitle')),
          value: u?.shareLocation ?? false,
          onChanged: canEdit ? _setShareLocation : null,
        ),
        // -------------------------------------------------- appearance
        _Header(l.t('settings.section.appearance')),
        ListTile(
          leading: const Icon(Icons.dark_mode_outlined),
          title: Text(l.t('settings.theme')),
          subtitle: Text(l.t('settings.theme.${theme.mode.name}')),
          onTap: _pickTheme,
        ),
        ListTile(
          leading: const Icon(Icons.translate),
          title: Text(l.t('settings.language')),
          subtitle: Text(l.t('language.${locale.locale.languageCode}')),
          onTap: _pickLanguage,
        ),
        // ------------------------------------------------------ support
        _Header(l.t('settings.section.support')),
        ListTile(
          leading: const Icon(Icons.help_outline),
          title: Text(l.t('help.title')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const HelpScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: Text(l.t('reports.title')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const MyReportsScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: Text(l.t('about.title')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const AboutScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: Text(l.t('legal.terms')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const TermsScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.privacy_tip_outlined),
          title: Text(l.t('legal.privacy')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const PrivacyPolicyScreen()),
        ),
        // ---------------------------------------------- account security
        _Header(l.t('settings.section.account')),
        ListTile(
          leading: const Icon(Icons.lock_reset),
          title: Text(l.t('account.changePassword')),
          onTap: () => showChangePasswordDialog(context),
        ),
        ListTile(
          leading: const Icon(Icons.alternate_email),
          title: Text(l.t('account.changeEmail')),
          subtitle: u == null ? null : Text(u.email),
          onTap: () => showChangeEmailDialog(context),
        ),
        ListTile(
          leading: const Icon(Icons.download_outlined),
          title: Text(l.t('account.download')),
          subtitle: Text(l.t('account.download.subtitle')),
          onTap: () => downloadMyData(context),
        ),
        ListTile(
          leading: const Icon(Icons.delete_forever_outlined, color: AppColors.error),
          title: Text(l.t('account.delete'),
              style: const TextStyle(color: AppColors.error)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const DeleteAccountScreen()),
        ),
        const Divider(height: 24),
        FutureBuilder<AppMode?>(
          future: _mode,
          builder: (context, snap) {
            final current = snap.data;
            final toDonor = current != AppMode.donor;
            return ListTile(
              leading: const Icon(Icons.swap_horiz),
              title: Text(l.t(toDonor ? 'mode.switchToDonor' : 'mode.switchToReceiver')),
              onTap: snap.connectionState == ConnectionState.done
                  ? () => _switchMode(current)
                  : null,
            );
          },
        ),
        ListTile(
          leading: const Icon(Icons.logout, color: AppColors.error),
          title: Text(l.t('signOut.action'),
              style: const TextStyle(color: AppColors.error)),
          onTap: _signOut,
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 16, 4),
        child: Text(
          text,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      );
}

class _ChoiceOption<T> extends StatelessWidget {
  const _ChoiceOption({
    required this.value,
    required this.selected,
    required this.label,
  });
  final T value;
  final bool selected;
  final String label;

  @override
  Widget build(BuildContext context) => SimpleDialogOption(
        onPressed: () => Navigator.pop(context, value),
        child: Row(
          children: [
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? Theme.of(context).colorScheme.primary : null),
            const SizedBox(width: 12),
            Expanded(child: Text(label)),
          ],
        ),
      );
}
