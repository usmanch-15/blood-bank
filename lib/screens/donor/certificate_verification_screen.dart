import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../services/workflow_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';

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
        SnackBar(
          content: Text(
            dashboardText(
              context,
              'Enter a certificate ID or QR code text.',
              'سند کا نمبر یا کیو آر کوڈ متن درج کریں۔',
            ),
          ),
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
      AppFeedback.error(context, error);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          dashboardText(context, 'Verify certificate', 'سند کی تصدیق'),
        ),
      ),
      body: ListView(
        padding: dashboardInsets(context),
        children: [
          DashboardPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  dashboardText(
                    context,
                    'Enter the donation ID shown on the certificate, or paste its QR code text.',
                    'سند پر درج عطیہ نمبر یا کیو آر کوڈ کا متن درج کریں۔',
                  ),
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _codeController,
                  decoration: InputDecoration(
                    labelText: dashboardText(
                      context,
                      'Certificate ID or QR code',
                      'سند نمبر یا کیو آر کوڈ',
                    ),
                    prefixIcon: const Icon(Icons.qr_code_rounded),
                  ),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _verify(),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _isLoading ? null : _verify,
                  icon:
                      _isLoading
                          ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                          : const Icon(Icons.verified_outlined),
                  label: Text(dashboardText(context, 'Verify', 'تصدیق کریں')),
                ),
              ],
            ),
          ),
          if (_result case final result?) _VerificationResult(result: result),
        ],
      ),
    );
  }
}

class _VerificationResult extends StatelessWidget {
  const _VerificationResult({required this.result});

  final Map<String, dynamic> result;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final isValid = result['valid'] == true;
    final color =
        isValid
            ? AppColors.adaptiveSuccess(context)
            : AppColors.adaptiveError(context);
    if (!isValid) {
      final reason =
          result['reason'] == 'not_found'
              ? dashboardText(
                context,
                'No donation record was found for this certificate.',
                'اس سند کے لیے کوئی عطیہ ریکارڈ نہیں ملا۔',
              )
              : dashboardText(
                context,
                'This donation record is not eligible for certificate verification.',
                'یہ عطیہ ریکارڈ سند کی تصدیق کے لیے اہل نہیں ہے۔',
              );
      return DashboardPanel(
        borderColor: color.withValues(alpha: 0.4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dashboardText(
                      context,
                      'Certificate not verified',
                      'سند کی تصدیق نہیں ہو سکی',
                    ),
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    reason,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return DashboardPanel(
      borderColor: color.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.verified_rounded, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dashboardText(
                    context,
                    'Certificate verified',
                    'سند تصدیق شدہ ہے',
                  ),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          _detail(
            context,
            dashboardText(context, 'Donor', 'عطیہ دہندہ'),
            result['donorFirstName'],
          ),
          _detail(
            context,
            dashboardText(context, 'Blood group', 'خون کا گروپ'),
            result['bloodGroup'],
          ),
          _detail(
            context,
            dashboardText(context, 'Donation date', 'عطیہ کی تاریخ'),
            result['donationDate'],
          ),
          _detail(
            context,
            dashboardText(context, 'Hospital', 'ہسپتال'),
            result['hospitalName'],
          ),
          const SizedBox(height: 8),
          Text(
            dashboardText(
              context,
              'This confirms a recorded donation only; it is not a medical credential.',
              'یہ صرف ریکارڈ شدہ عطیے کی تصدیق ہے، کوئی طبی سند نہیں۔',
            ),
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _detail(BuildContext context, String label, dynamic value) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '$label: ${value is String && value.isNotEmpty ? value : dashboardText(context, 'Not available', 'دستیاب نہیں')}',
          ),
        ),
      ],
    ),
  );
}
