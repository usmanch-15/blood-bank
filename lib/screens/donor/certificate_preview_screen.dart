import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../models/donation_model.dart';
import '../../services/certificate_service.dart';

class CertificatePreviewScreen extends StatefulWidget {
  const CertificatePreviewScreen({required this.donation, super.key});

  final DonationModel donation;

  @override
  State<CertificatePreviewScreen> createState() =>
      _CertificatePreviewScreenState();
}

class _CertificatePreviewScreenState extends State<CertificatePreviewScreen> {
  final CertificateService _certificateService = CertificateService();
  late final Future<Uint8List> _pdf;

  @override
  void initState() {
    super.initState();
    _pdf = _certificateService.buildPdf(
      donorName: widget.donation.donorName,
      bloodGroup: widget.donation.bloodGroup,
      donationDate: DateFormat.yMMMd().format(widget.donation.donationDate),
      donationId: widget.donation.id,
    );
  }

  Future<void> _runPdfAction(
    Future<void> Function(Uint8List bytes) action,
  ) async {
    try {
      await action(await _pdf);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open certificate: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Donation certificate'),
      actions: [
        IconButton(
          tooltip: 'Print certificate',
          onPressed: () => _runPdfAction(_certificateService.printPdf),
          icon: const Icon(Icons.print),
        ),
        IconButton(
          tooltip: 'Share certificate',
          onPressed:
              () => _runPdfAction(
                (bytes) =>
                    _certificateService.sharePdf(bytes, widget.donation.id),
              ),
          icon: const Icon(Icons.share),
        ),
      ],
    ),
    body: PdfPreview(
      build: (_) => _pdf,
      canChangeOrientation: false,
      canChangePageFormat: false,
      pdfFileName: 'blood-donation-${widget.donation.id}.pdf',
    ),
  );
}
