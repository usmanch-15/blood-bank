import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

import '../../models/donation_model.dart';
import '../../services/certificate_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';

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
      AppFeedback.error(context, error);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(
        dashboardText(context, 'Donation certificate', 'عطیہ کی سند'),
      ),
      actions: [
        IconButton(
          tooltip: dashboardText(context, 'Print certificate', 'پرنٹ کریں'),
          onPressed: () => _runPdfAction(_certificateService.printPdf),
          icon: const Icon(Icons.print_outlined),
        ),
        IconButton(
          tooltip: dashboardText(context, 'Share certificate', 'شیئر کریں'),
          onPressed:
              () => _runPdfAction(
                (bytes) =>
                    _certificateService.sharePdf(bytes, widget.donation.id),
              ),
          icon: const Icon(Icons.share_outlined),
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
