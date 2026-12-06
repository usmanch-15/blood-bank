import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../l10n/app_localizations.dart';
import '../services/app_mode_service.dart';
import '../services/auth_service.dart';
import 'auth/auth_gate.dart';

/// Lets a signed-in user choose how they want to use the app right now.
/// The choice is saved locally and can be changed later via
/// [AppModeService.switchMode].
class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key});

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  AppMode? _loadingMode;

  Future<void> _select(AppMode mode) async {
    if (_loadingMode != null) return;
    setState(() => _loadingMode = mode);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final savedOffline = context.l10n.t('role.savedOffline');
    try {
      await AppModeService.setMode(mode);
    } catch (_) {
      // Mode is saved locally; the profile flag is best-effort here.
      messenger.showSnackBar(
        SnackBar(content: Text(savedOffline)),
      );
    }
    if (!mounted) return;
    navigator.pushNamedAndRemoveUntil(mode.route, (_) => false);
  }

  Future<void> _signOut() async {
    final l = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('signOut.title')),
        content: Text(l.t('signOut.body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.t('signOut.stay')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.t('signOut.action')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final navigator = Navigator.of(context);
    await AuthService().signOut();
    navigator.pushNamedAndRemoveUntil(AppRoutes.gate, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(l.t('app.name')),
        actions: [
          TextButton.icon(
            onPressed: _loadingMode == null ? _signOut : null,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            icon: const Icon(Icons.logout, size: 20),
            label: Text(l.t('signOut.action')),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.bloodtype,
                size: 56,
                color: AppColors.primaryRed,
              ),
              const SizedBox(height: 16),
              Text(
                l.t('role.title'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l.t('role.subtitle'),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 32),
              _ModeCard(
                title: l.t('role.donate'),
                subtitle: l.t('role.donate.subtitle'),
                icon: Icons.volunteer_activism,
                color: AppColors.primaryRed,
                loading: _loadingMode == AppMode.donor,
                enabled: _loadingMode == null,
                onTap: () => _select(AppMode.donor),
              ),
              const SizedBox(height: 16),
              _ModeCard(
                title: l.t('role.request'),
                subtitle: l.t('role.request.subtitle'),
                icon: Icons.local_hospital,
                color: AppColors.secondaryBlue,
                loading: _loadingMode == AppMode.receiver,
                enabled: _loadingMode == null,
                onTap: () => _select(AppMode.receiver),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.loading,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool loading;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: color.withValues(alpha: 0.35), width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 30),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              loading
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: color,
                      ),
                    )
                  : Icon(Icons.chevron_right, color: color,
                      textDirection: Directionality.of(context)),
            ],
          ),
        ),
      ),
    );
  }
}
