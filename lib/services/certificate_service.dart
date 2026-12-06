import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../constants/app_constants.dart';
import '../models/donation_model.dart';

/// Prefix of the certificate QR code (contract v4): `BLOODBANK-CERT:<donationId>`.
const String kCertificatePrefix = 'BLOODBANK-CERT:';

const String kCertificateDisclaimer =
    'This acknowledgement records a blood donation coordinated through '
    '${AppConstants.appName}. It is not a medical record and does not certify '
    'medical fitness. Scan the QR code or enter the code in the app to verify it.';

String certificateQrData(String donationId) => '$kCertificatePrefix$donationId';

/// Accepts `BLOODBANK-CERT:<id>` (any case, surrounding spaces) or a bare id.
/// Returns the donation id, or null when the text is not a certificate code.
String? parseCertificateCode(String? raw) {
  var s = (raw ?? '').trim();
  if (s.toUpperCase().startsWith(kCertificatePrefix)) {
    s = s.substring(kCertificatePrefix.length).trim();
  }
  return RegExp(r'^[A-Za-z0-9_-]{1,260}$').hasMatch(s) ? s : null;
}

/// Everything printed on a "Donation Acknowledgement" (pure; unit-tested).
class CertificateContent {
  const CertificateContent({
    required this.appName,
    required this.title,
    required this.donorName,
    required this.bloodGroup,
    required this.dateText,
    required this.hospitalName,
    required this.donationId,
    required this.points,
    required this.qrData,
    required this.disclaimer,
    required this.issuedText,
  });

  final String appName;
  final String title;
  final String donorName;
  final String bloodGroup;
  final String dateText;
  final String hospitalName;
  final String donationId;
  final int points;
  final String qrData;
  final String disclaimer;
  final String issuedText;

  /// Only completed donations have a certificate.
  static bool isEligible(DonationModel d) => d.hasCertificate;

  factory CertificateContent.fromDonation(
    DonationModel d, {
    required String donorName,
    DateTime? issuedAt,
  }) {
    if (!isEligible(d)) {
      throw ArgumentError('Certificates exist only for completed donations.');
    }
    final name = (d.donorName.trim().isNotEmpty ? d.donorName : donorName).trim();
    final fmt = DateFormat('d MMMM yyyy');
    return CertificateContent(
      appName: AppConstants.appName,
      title: 'Donation Acknowledgement',
      donorName: name.isEmpty ? 'Blood donor' : name,
      bloodGroup: d.bloodGroup.isEmpty ? '-' : d.bloodGroup,
      dateText: fmt.format(d.donationDate.toLocal()),
      hospitalName: d.hospitalName.isEmpty ? '-' : d.hospitalName,
      donationId: d.id,
      points: d.pointsEarned,
      qrData: certificateQrData(d.id),
      disclaimer: kCertificateDisclaimer,
      issuedText: 'Issued ${fmt.format((issuedAt ?? DateTime.now()).toLocal())}',
    );
  }

  String get fileName => 'blood-connect-certificate-$donationId.pdf';

  /// Rows shown in the details table (label, value).
  List<(String, String)> get rows => [
        ('Donor', donorName),
        ('Blood group', bloodGroup),
        ('Donation date', dateText),
        ('Hospital', hospitalName),
        ('Points earned', '$points'),
        ('Donation ID', donationId),
      ];
}

/// Builds, prints and shares certificate PDFs.
class CertificateService {
  static const _red = PdfColor.fromInt(0xFFB71C1C);
  static const _grey = PdfColor.fromInt(0xFF616161);

  Future<Uint8List> buildPdf(CertificateContent c,
      {PdfPageFormat format = PdfPageFormat.a4}) {
    final doc = pw.Document(title: c.title, author: c.appName, subject: c.donationId);
    doc.addPage(
      pw.Page(
        pageFormat: format,
        margin: const pw.EdgeInsets.all(36),
        build: (_) => pw.Container(
          padding: const pw.EdgeInsets.all(28),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _red, width: 3),
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(c.appName.toUpperCase(),
                  style: pw.TextStyle(
                      color: _red, fontSize: 14, fontWeight: pw.FontWeight.bold, letterSpacing: 2)),
              pw.SizedBox(height: 16),
              pw.Text(c.title,
                  style: pw.TextStyle(fontSize: 28, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 12),
              pw.Text('This acknowledges that', style: const pw.TextStyle(color: _grey, fontSize: 12)),
              pw.SizedBox(height: 8),
              pw.Text(c.donorName,
                  style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: _red)),
              pw.SizedBox(height: 8),
              pw.Text('donated blood to help a patient in need. Thank you for saving a life.',
                  textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 12)),
              pw.SizedBox(height: 24),
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Table(
                      columnWidths: const {0: pw.FixedColumnWidth(110), 1: pw.FlexColumnWidth()},
                      children: [
                        for (final (k, v) in c.rows)
                          pw.TableRow(children: [
                            pw.Padding(
                              padding: const pw.EdgeInsets.symmetric(vertical: 5),
                              child: pw.Text(k, style: const pw.TextStyle(color: _grey, fontSize: 11)),
                            ),
                            pw.Padding(
                              padding: const pw.EdgeInsets.symmetric(vertical: 5),
                              child: pw.Text(v, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                            ),
                          ]),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 16),
                  pw.Column(children: [
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: c.qrData,
                      width: 120,
                      height: 120,
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text('Scan to verify', style: const pw.TextStyle(color: _grey, fontSize: 9)),
                  ]),
                ],
              ),
              pw.Spacer(),
              pw.Divider(color: _grey),
              pw.Text(c.disclaimer,
                  textAlign: pw.TextAlign.center, style: const pw.TextStyle(color: _grey, fontSize: 9)),
              pw.SizedBox(height: 6),
              pw.Text('${c.issuedText} · Code ${c.qrData}',
                  style: const pw.TextStyle(color: _grey, fontSize: 8)),
            ],
          ),
        ),
      ),
    );
    return doc.save();
  }

  Future<void> share(CertificateContent c) async =>
      Printing.sharePdf(bytes: await buildPdf(c), filename: c.fileName);

  Future<void> printOrSave(CertificateContent c) => Printing.layoutPdf(
        name: c.fileName,
        onLayout: (format) => buildPdf(c, format: format),
      );
}
