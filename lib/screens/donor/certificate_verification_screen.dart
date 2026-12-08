import 'package:flutter/material.dart';

import '../../services/workflow_service.dart';

class CertificateVerificationScreen extends StatefulWidget {
  const CertificateVerificationScreen({super.key});

  @override
  State<CertificateVerificationScreen> createState() =>
      _CertificateVerificationScreenState();
}

class _CertificateVerificationScreenState
    extends State<CertificateVerificationScreen> {
  final TextEditingController _codeController = TextEditingController();
  bool _isLoading = false;
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final code = _codeController.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a certificate ID or QR code text.'),
        ),
      );
      return;
    }
    setState(() {
      _isLoading = true;
      _result = null;
    });
    try {
      final result = await WorkflowService.call('verifyCertificate', {
        'donationId': code,
      });
      if (mounted) setState(() => _result = result);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Certificate verification failed: $error')),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verify certificate')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Enter the donation ID shown on the certificate, or paste its QR code text.',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _codeController,
          decoration: const InputDecoration(
            labelText: 'Certificate ID or QR code',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.qr_code),
          ),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _verify(),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _isLoading ? null : _verify,
          icon:
              _isLoading
                  ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : const Icon(Icons.verified_outlined),
          label: const Text('Verify'),
        ),
        if (_result case final result?) ...[
          const SizedBox(height: 24),
          _VerificationResult(result: result),
        ],
      ],
    ),
  );
}

class _VerificationResult extends StatelessWidget {
  const _VerificationResult({required this.result});

  final Map<String, dynamic> result;

  @override
  Widget build(BuildContext context) {
    final isValid = result['valid'] == true;
    final color = isValid ? Colors.green.shade700 : Colors.red.shade700;
    if (!isValid) {
      final reason =
          result['reason'] == 'not_found'
              ? 'No donation record was found for this certificate.'
              : 'This donation record is not eligible for certificate verification.';
      return Card(
        child: ListTile(
          leading: Icon(Icons.error_outline, color: color),
          title: Text(
            'Certificate not verified',
            style: TextStyle(color: color),
          ),
          subtitle: Text(reason),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.verified, color: color),
                const SizedBox(width: 8),
                Text(
                  'Certificate verified',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            _detail('Donor', result['donorFirstName']),
            _detail('Blood group', result['bloodGroup']),
            _detail('Donation date', result['donationDate']),
            _detail('Hospital', result['hospitalName']),
            const SizedBox(height: 8),
            const Text(
              'This confirms a recorded donation only; it is not a medical credential.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _detail(String label, dynamic value) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      '$label: ${value is String && value.isNotEmpty ? value : 'Not available'}',
    ),
  );
}
