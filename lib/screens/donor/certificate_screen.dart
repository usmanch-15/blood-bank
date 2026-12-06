import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../l10n/app_localizations.dart';
import '../../models/donation_model.dart';
import '../../services/certificate_service.dart';

/// Preview of a donation's PDF "Donation Acknowledgement" with print / share.
class CertificateScreen extends StatelessWidget {
  const CertificateScreen({super.key, required this.donation, required this.donorName});

  final DonationModel donation;
  final String donorName;

  static Future<void> open(BuildContext context, DonationModel d, {required String donorName}) {
    if (!CertificateContent.isEligible(d)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.l10n.t('cert.onlyCompleted'))));
      return Future.value();
    }
    return Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CertificateScreen(donation: d, donorName: donorName)));
  }

  @override
  Widget build(BuildContext context) {
    final content = CertificateContent.fromDonation(donation, donorName: donorName);
    final svc = CertificateService();
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('cert.title')),
        actions: [
          IconButton(
            tooltip: l.t('cert.share'),
            icon: const Icon(Icons.share),
            onPressed: () => _run(context, () => svc.share(content)),
          ),
          IconButton(
            tooltip: l.t('cert.print'),
            icon: const Icon(Icons.print),
            onPressed: () => _run(context, () => svc.printOrSave(content)),
          ),
        ],
      ),
      body: PdfPreview(
        build: (format) => svc.buildPdf(content, format: format),
        pdfFileName: content.fileName,
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        allowPrinting: true,
        allowSharing: true,
      ),
    );
  }

  Future<void> _run(BuildContext context, Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.t('cert.openFailed');
    try {
      await action();
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }
}
