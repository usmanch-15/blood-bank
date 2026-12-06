import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../models/model_utils.dart';
import '../../services/admin_service.dart';

const Map<String, String> kVerificationDocumentTypes = {
  'cnic': 'CNIC (front)',
  'donor_card': 'Blood donor card',
  'medical_report': 'Blood test / medical report',
  'other': 'Other document',
};

/// Max evidence size (storage.rules allows < 5 MB).
const int kMaxEvidenceBytes = 5 * 1024 * 1024;

/// Content type from a file name; null when not an allowed image.
String? evidenceContentType(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.heic')) return 'image/heic';
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  return null;
}

/// Donor uploads verification evidence (spec 6.2 "Profile verification").
/// Files go to Storage `verification/{uid}/…`, then `submitVerification`
/// creates the review request and sets the profile to "pending".
class VerificationUploadScreen extends StatefulWidget {
  const VerificationUploadScreen({super.key, required this.verificationStatus});
  final String verificationStatus;

  @override
  State<VerificationUploadScreen> createState() => _VerificationUploadScreenState();
}

class _Picked {
  _Picked(this.name, this.bytes, this.contentType);
  final String name;
  final Uint8List bytes;
  final String contentType;
}

class _VerificationUploadScreenState extends State<VerificationUploadScreen> {
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  final _note = TextEditingController();
  String _type = 'cnic';
  final List<_Picked> _files = [];
  bool _busy = false;
  String? _progress;

  bool get _canSubmit =>
      widget.verificationStatus != 'pending' && widget.verificationStatus != 'verified';

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    if (_files.length >= 3) return;
    try {
      final x = await ImagePicker().pickImage(source: source, maxWidth: 2400, imageQuality: 85);
      if (x == null) return;
      final bytes = await x.readAsBytes();
      final type = x.mimeType ?? evidenceContentType(x.name) ?? 'image/jpeg';
      if (!type.startsWith('image/')) {
        _snack('verifyUpload.notPhoto');
        return;
      }
      if (bytes.length >= kMaxEvidenceBytes) {
        _snack('verifyUpload.tooLarge');
        return;
      }
      setState(() => _files.add(_Picked(x.name, bytes, type)));
    } catch (_) {
      _snack('verifyUpload.openFailed');
    }
  }

  /// [m] is a `verifyUpload.*` key, or other text translated when known.
  void _snack(String m) {
    if (!mounted) return;
    final l = context.l10n;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(m.startsWith('verifyUpload.') ? l.t(m) : l.m(m))));
  }

  Future<void> _submit() async {
    final uid = _uid;
    if (uid == null || _files.isEmpty) return;
    final l = context.l10n;
    setState(() => _busy = true);
    try {
      final paths = <String>[];
      final stamp = DateTime.now().millisecondsSinceEpoch;
      for (var i = 0; i < _files.length; i++) {
        setState(() => _progress =
            l.t('verifyUpload.uploading', {'n': i + 1, 'total': _files.length}));
        final f = _files[i];
        final ext = f.contentType.split('/').last.replaceAll('jpeg', 'jpg');
        final path = 'verification/$uid/${stamp}_$i.$ext';
        await FirebaseStorage.instance.ref(path).putData(f.bytes, SettableMetadata(contentType: f.contentType));
        paths.add(path);
      }
      setState(() => _progress = l.t('verifyUpload.submitting'));
      await AdminService().submitVerification(documentType: _type, filePaths: paths, note: _note.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.t('verifyUpload.submitted'))));
      Navigator.pop(context, true);
    } on FirebaseException {
      _snack('verifyUpload.uploadFailed');
    } catch (e) {
      _snack(e is ServerActionException ? e.message : e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('profile.getVerified'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(l.t('verifyUpload.intro')),
          const SizedBox(height: 12),
          if (uid != null) _LatestRequest(uid: uid),
          if (!_canSubmit)
            Card(
              child: ListTile(
                leading: Icon(widget.verificationStatus == 'verified' ? Icons.verified : Icons.hourglass_top,
                    color: widget.verificationStatus == 'verified' ? AppColors.success : AppColors.warning),
                title: Text(l.t(widget.verificationStatus == 'verified'
                    ? 'verifyUpload.alreadyVerified'
                    : 'verifyUpload.underReview')),
              ),
            )
          else ...[
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: InputDecoration(labelText: l.t('verifyUpload.docType')),
              items: [
                for (final e in kVerificationDocumentTypes.entries)
                  DropdownMenuItem(
                      value: e.key, child: Text(l.t('verifyUpload.docType.${e.key}'))),
              ],
              onChanged: _busy ? null : (v) => setState(() => _type = v ?? 'cnic'),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < _files.length; i++)
                Stack(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(_files[i].bytes,
                        width: 100,
                        height: 100,
                        fit: BoxFit.cover,
                        semanticLabel: l.t('verifyUpload.photoN', {'n': i + 1})),
                  ),
                  PositionedDirectional(
                    end: 0,
                    top: 0,
                    child: IconButton.filledTonal(
                      tooltip: l.t('verifyUpload.removePhoto'),
                      iconSize: 16,
                      onPressed: _busy ? null : () => setState(() => _files.removeAt(i)),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ]),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              OutlinedButton.icon(
                onPressed: _busy || _files.length >= 3 ? null : () => _pick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera),
                label: Text(l.t('verifyUpload.takePhoto')),
              ),
              OutlinedButton.icon(
                onPressed: _busy || _files.length >= 3 ? null : () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library),
                label: Text(l.t('verifyUpload.gallery')),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(l.t('verifyUpload.limits'),
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLength: 500,
              maxLines: 2,
              enabled: !_busy,
              decoration: InputDecoration(labelText: l.t('verifyUpload.note')),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy || _files.isEmpty ? null : _submit,
              icon: _busy
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.upload),
              label: Text(_progress ?? l.t('verifyUpload.submit')),
            ),
          ],
        ],
      ),
    );
  }
}

/// The donor's most recent verification request (status + admin note).
class _LatestRequest extends StatelessWidget {
  const _LatestRequest({required this.uid});
  final String uid;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('verification_requests')
          .where('userId', isEqualTo: uid)
          .orderBy('createdAt', descending: true)
          .limit(1)
          .snapshots(),
      builder: (context, snap) {
        final docs = snap.data?.docs ?? const [];
        if (docs.isEmpty) return const SizedBox.shrink();
        final v = docs.first.data();
        final status = (v['status'] ?? 'pending').toString();
        final note = (v['adminNote'] ?? v['revokeNote'] ?? '').toString();
        final d = parseDate(v['createdAt']);
        final l = context.l10n;
        const known = {'pending', 'approved', 'rejected', 'revoked'};
        final statusText = known.contains(status)
            ? l.t('verifyUpload.status.$status')
            : status.replaceAll('_', ' ');
        return Card(
          child: ListTile(
            leading: const Icon(Icons.history),
            title: Text(l.t('verifyUpload.lastSubmission', {'status': statusText})),
            subtitle: Text([
              if (d != null)
                l.t('verifyUpload.sent', {'date': d.toLocal().toString().substring(0, 16)}),
              if (note.isNotEmpty) '${l.t('reports.adminNote')}: $note',
            ].join('\n')),
          ),
        );
      },
    );
  }
}
