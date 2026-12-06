import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../services/certificate_service.dart';
import '../../services/rewards_service.dart';

/// "Verify a certificate": enter or paste `BLOODBANK-CERT:<id>` (or the id).
class CertificateVerifyScreen extends StatefulWidget {
  const CertificateVerifyScreen({super.key, this.initialCode});
  final String? initialCode;

  @override
  State<CertificateVerifyScreen> createState() => _CertificateVerifyScreenState();
}

class _CertificateVerifyScreenState extends State<CertificateVerifyScreen> {
  late final _code = TextEditingController(text: widget.initialCode ?? '');
  final _svc = RewardsService();
  bool _busy = false;
  String? _error;
  CertificateVerification? _result;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null) setState(() => _code.text = data!.text!.trim());
  }

  Future<void> _verify() async {
    final l = context.l10n;
    final id = parseCertificateCode(_code.text);
    if (id == null) {
      setState(() {
        _error = l.t('cert.verify.badCode', {'example': 'BLOODBANK-CERT:abc123_xyz'});
        _result = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });
    try {
      final r = await _svc.verifyCertificate(id);
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) setState(() => _error = e is ServerActionException ? l.m(e.message) : l.t('cert.verify.failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('rewards.verifyCertificate'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l.t('cert.verify.intro')),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            decoration: InputDecoration(
              labelText: l.t('cert.verify.code'),
              hintText: 'BLOODBANK-CERT:…',
              errorText: _error,
              suffixIcon: IconButton(tooltip: l.t('cert.verify.paste'), icon: const Icon(Icons.content_paste), onPressed: _paste),
            ),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _verify(),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _verify,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.verified_outlined),
            label: Text(l.t('cert.verify.action')),
          ),
          if (_result != null) ...[
            const SizedBox(height: 16),
            CertificateVerificationCard(result: _result!),
          ],
        ],
      ),
    );
  }
}

/// Shows a verifyCertificate result (also used by the admin donation detail).
class CertificateVerificationCard extends StatelessWidget {
  const CertificateVerificationCard({super.key, required this.result});
  final CertificateVerification result;

  @override
  Widget build(BuildContext context) {
    final r = result;
    final l = context.l10n;
    final color = AppColors.readableOn(
        r.valid ? AppColors.success : AppColors.error, Theme.of(context).brightness);
    return Card(
      shape: RoundedRectangleBorder(
          side: BorderSide(color: color), borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(r.valid ? Icons.verified : Icons.gpp_bad_outlined,
                  color: color),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(l.m(r.message),
                      style: TextStyle(fontWeight: FontWeight.bold, color: color))),
            ]),
            if (r.valid) ...[
              const SizedBox(height: 12),
              _row(context, l.t('cert.verify.donor'), r.donorFirstName.isEmpty ? '—' : r.donorFirstName),
              _row(context, l.t('signup.bloodGroup'), r.bloodGroup),
              _row(context, l.t('cert.verify.date'), r.donationDate == null ? '—' : DateFormat('d MMM yyyy', l.localeName).format(r.donationDate!.toLocal())),
              _row(context, l.t('cert.verify.hospital'), r.hospitalName),
            ],
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          SizedBox(width: 110, child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          Expanded(child: Text(v)),
        ]),
      );
}
