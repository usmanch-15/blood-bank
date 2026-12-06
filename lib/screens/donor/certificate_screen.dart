import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../models/donation_model.dart';
import '../../services/certificate_service.dart';

/// Preview of a donation's PDF "Donation Acknowledgement" with print / share.
class CertificateScreen extends StatelessWidget {
  const CertificateScreen({super.key, required this.donation, required this.donorName});

  final DonationModel donation;
  final String donorName;

  static Future<void> open(BuildContext context, DonationModel d, {required String donorName}) {
    if (!CertificateContent.isEligible(d)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Certificates are available for completed donations only.')));
      return Future.value();
    }
    return Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => CertificateScreen(donation: d, donorName: donorName)));
  }

  @override
  Widget build(BuildContext context) {
    final content = CertificateContent.fromDonation(donation, donorName: donorName);
    final svc = CertificateService();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Donation certificate'),
        actions: [
          IconButton(
            tooltip: 'Share PDF',
            icon: const Icon(Icons.share),
            onPressed: () => _run(context, () => svc.share(content)),
          ),
          IconButton(
            tooltip: 'Print or save as PDF',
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
    try {
      await action();
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not open the certificate. Please try again.')));
    }
  }
}
