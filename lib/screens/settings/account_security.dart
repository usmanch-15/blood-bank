import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../services/account_service.dart';
import '../../services/app_mode_service.dart';
import '../../services/auth_service.dart';
import '../../services/functions_service.dart';
import '../../utils/validators.dart';
import '../auth/auth_gate.dart';

String _errorText(AppLocalizations l, Object e) {
  if (e is AuthFailure) return l.msg(e.message)!;
  if (e is ServerActionException) return l.msg(e.message)!;
  return l.t('common.error');
}

/// Password field with a show/hide toggle.
class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.controller,
    required this.label,
    this.validator,
    this.enabled = true,
  });
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final bool enabled;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return TextFormField(
      controller: widget.controller,
      obscureText: _obscure,
      enabled: widget.enabled,
      validator: widget.validator,
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: const Icon(Icons.lock_outline),
        errorMaxLines: 3,
        suffixIcon: IconButton(
          tooltip: l.t(_obscure ? 'auth.showPassword' : 'auth.hidePassword'),
          icon: Icon(_obscure
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ change password

Future<void> showChangePasswordDialog(BuildContext context) async {
  final done = await showDialog<bool>(
    context: context,
    builder: (_) => const _ChangePasswordDialog(),
  );
  if (done == true && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.t('account.changePassword.done'))));
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AccountService().changePassword(
          currentPassword: _current.text, newPassword: _next.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = _errorText(context.l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.t('account.changePassword')),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _PasswordField(
                controller: _current,
                label: l.t('account.currentPassword'),
                enabled: !_busy,
                validator: (v) => l.msg(Validators.validateLoginPassword(v)),
              ),
              const SizedBox(height: 12),
              _PasswordField(
                controller: _next,
                label: l.t('account.newPassword'),
                enabled: !_busy,
                validator: (v) {
                  if (v != null && v.isNotEmpty && v == _current.text) {
                    return l.t('account.samePassword');
                  }
                  return Validators.isStrongPassword(v ?? '')
                      ? null
                      : l.t('account.weakPassword');
                },
              ),
              const SizedBox(height: 12),
              _PasswordField(
                controller: _confirm,
                label: l.t('auth.confirmPassword'),
                enabled: !_busy,
                validator: (v) =>
                    l.msg(Validators.validateConfirmPassword(v, _next.text)),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AppColors.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(l.t('common.cancel'))),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy ? const _Spinner() : Text(l.t('common.save')),
        ),
      ],
    );
  }
}

// --------------------------------------------------------------- change email

Future<void> showChangeEmailDialog(BuildContext context) async {
  final sentTo = await showDialog<String>(
    context: context,
    builder: (_) => const _ChangeEmailDialog(),
  );
  if (sentTo != null && context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.l10n.t('account.changeEmail.sentTitle')),
        content: Text(ctx.l10n.t('account.changeEmail.sent', {'email': sentTo})),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(ctx.l10n.t('common.ok'))),
        ],
      ),
    );
  }
}

class _ChangeEmailDialog extends StatefulWidget {
  const _ChangeEmailDialog();

  @override
  State<_ChangeEmailDialog> createState() => _ChangeEmailDialogState();
}

class _ChangeEmailDialogState extends State<_ChangeEmailDialog> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _current = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _current.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final email = Validators.normalizeEmail(_email.text);
    try {
      await AccountService()
          .changeEmail(currentPassword: _current.text, newEmail: email);
      if (mounted) Navigator.pop(context, email);
    } catch (e) {
      if (mounted) setState(() => _error = _errorText(context.l10n, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.t('account.changeEmail')),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.t('account.changeEmail.explain'),
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                enabled: !_busy,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  labelText: l.t('account.newEmail'),
                  prefixIcon: const Icon(Icons.email_outlined),
                ),
                validator: (v) => l.msg(Validators.validateEmail(v)),
              ),
              const SizedBox(height: 12),
              _PasswordField(
                controller: _current,
                label: l.t('account.currentPassword'),
                enabled: !_busy,
                validator: (v) => l.msg(Validators.validateLoginPassword(v)),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AppColors.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(l.t('common.cancel'))),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const _Spinner()
              : Text(l.t('account.changeEmail.send')),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------- download my data

/// Fetches the caller's data export and opens the share sheet with a JSON
/// file (falls back to sharing the JSON as text if no file can be written).
Future<void> downloadMyData(BuildContext context) async {
  final l = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final box = context.findRenderObject() as RenderBox?;
  final origin =
      box == null ? null : box.localToGlobal(Offset.zero) & box.size;
  messenger.showSnackBar(SnackBar(content: Text(l.t('account.download.preparing'))));
  try {
    final data = await AccountService().exportMyData();
    final json = AccountService.prettyJson(data);
    final name = AccountService.exportFileName(DateTime.now());
    ShareParams params;
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$name');
      await file.writeAsString(json);
      params = ShareParams(
        files: [XFile(file.path, mimeType: 'application/json')],
        subject: l.t('account.download.subject'),
        sharePositionOrigin: origin,
      );
    } catch (_) {
      params = ShareParams(
        text: json,
        subject: l.t('account.download.subject'),
        sharePositionOrigin: origin,
      );
    }
    messenger.hideCurrentSnackBar();
    await SharePlus.instance.share(params);
  } catch (e) {
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(content: Text(_errorText(l, e))));
  }
}

// ------------------------------------------------------------ delete account

/// Explains consequences, then requires the password (re-auth) and the typed
/// word DELETE before calling the `deleteAccount` callable.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _confirm.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _typed => _confirm.text.trim() == AccountService.deleteConfirmation;

  Future<void> _delete() async {
    if (!_form.currentState!.validate() || !_typed) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      await AccountService().deleteAccount(currentPassword: _password.text);
      // The Auth user is gone; clear local state.
      await AppModeService.clearMode();
      try {
        await AuthService().signOut();
      } catch (_) {}
      navigator.pushNamedAndRemoveUntil(AppRoutes.gate, (_) => false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _errorText(context.l10n, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('account.delete'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(Icons.warning_amber_rounded,
                size: 56, color: AppColors.error),
            const SizedBox(height: 12),
            Text(l.t('account.delete.heading'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            for (final k in const [
              'account.delete.point1',
              'account.delete.point2',
              'account.delete.point3',
              'account.delete.point4',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  '),
                    Expanded(child: Text(l.t(k))),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _busy ? null : () => downloadMyData(context),
              icon: const Icon(Icons.download_outlined),
              label: Text(l.t('account.delete.downloadFirst')),
            ),
            const SizedBox(height: 16),
            _PasswordField(
              controller: _password,
              label: l.t('account.currentPassword'),
              enabled: !_busy,
              validator: (v) => l.msg(Validators.validateLoginPassword(v)),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _confirm,
              enabled: !_busy,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: l.t('account.delete.typeLabel',
                    {'word': AccountService.deleteConfirmation}),
                prefixIcon: const Icon(Icons.keyboard_outlined),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.error)),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _busy || !_typed ? null : _delete,
              icon: _busy ? const _Spinner() : const Icon(Icons.delete_forever),
              label: Text(l.t('account.delete.action')),
            ),
          ],
        ),
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) => const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
}
