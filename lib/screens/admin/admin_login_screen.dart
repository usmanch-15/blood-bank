import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../constants/app_colors.dart';
import '../../services/auth_service.dart';

/// Route name for the admin web login (spec 6.10: /admin/login).
const String kAdminLoginRoute = '/admin/login';

/// Email + password login for the admin web panel.
///
/// After Firebase sign-in the profile's `role` is checked (the server checks
/// it again on every admin callable). Non-admins are signed out.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key, this.message});
  final String? message;

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  late String? _error = widget.message;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final auth = AuthService();
    final l = context.l10n;
    try {
      final user = await auth.signIn(email: _email.text.trim(), password: _password.text);
      final profile = await auth.getUserData(user.uid);
      if (profile == null || !profile.isAdmin) {
        await auth.signOut();
        setState(() => _error = l.t('admin.login.noAccess'));
        return;
      }
      if (profile.accountStatus != 'active') {
        await auth.signOut();
        setState(() => _error = l.t('admin.login.suspended'));
        return;
      }
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil('/admin', (_) => false);
    } on AuthFailure catch (e) {
      setState(() => _error = l.m(e.message));
    } catch (_) {
      if (FirebaseAuth.instance.currentUser != null) await auth.signOut();
      setState(() => _error = l.t('admin.login.failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      backgroundColor: AppColors.backgroundLight,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _form,
                  child: AutofillGroup(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const ExcludeSemantics(
                            child: Icon(Icons.admin_panel_settings, size: 48, color: AppColors.primaryRed)),
                        const SizedBox(height: 8),
                        Text(l.t('admin.panelTitle'),
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall),
                        const SizedBox(height: 4),
                        Text(l.t('admin.login.subtitle'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        const SizedBox(height: 20),
                        if (_error != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Semantics(
                              liveRegion: true,
                              child: Text(_error!,
                                  style: TextStyle(
                                      color: AppColors.readableOn(AppColors.error, Theme.of(context).brightness))),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextFormField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: InputDecoration(labelText: l.t('auth.email'), prefixIcon: const Icon(Icons.email_outlined)),
                          validator: (v) => (v ?? '').trim().contains('@') ? null : l.t('admin.login.enterEmail'),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _password,
                          obscureText: _obscure,
                          autofillHints: const [AutofillHints.password],
                          onFieldSubmitted: (_) => _busy ? null : _submit(),
                          decoration: InputDecoration(
                            labelText: l.t('auth.password'),
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              tooltip: l.t(_obscure ? 'auth.showPassword' : 'auth.hidePassword'),
                              icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                              onPressed: () => setState(() => _obscure = !_obscure),
                            ),
                          ),
                          validator: (v) => (v ?? '').isEmpty ? l.t('admin.login.enterPassword') : null,
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: _busy
                                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                : Text(l.t('admin.login.submit')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
