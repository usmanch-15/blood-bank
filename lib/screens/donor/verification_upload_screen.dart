import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../constants/app_colors.dart';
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
        _snack('Please choose a photo (JPG or PNG).');
        return;
      }
      if (bytes.length >= kMaxEvidenceBytes) {
        _snack('That file is larger than 5 MB. Please choose a smaller photo.');
        return;
      }
      setState(() => _files.add(_Picked(x.name, bytes, type)));
    } catch (_) {
      _snack('Could not open the photo. Check camera / photo permissions.');
    }
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _submit() async {
    final uid = _uid;
    if (uid == null || _files.isEmpty) return;
    setState(() => _busy = true);
    try {
      final paths = <String>[];
      final stamp = DateTime.now().millisecondsSinceEpoch;
      for (var i = 0; i < _files.length; i++) {
        setState(() => _progress = 'Uploading ${i + 1} of ${_files.length}…');
        final f = _files[i];
        final ext = f.contentType.split('/').last.replaceAll('jpeg', 'jpg');
        final path = 'verification/$uid/${stamp}_$i.$ext';
        await FirebaseStorage.instance.ref(path).putData(f.bytes, SettableMetadata(contentType: f.contentType));
        paths.add(path);
      }
      setState(() => _progress = 'Submitting…');
      await AdminService().submitVerification(documentType: _type, filePaths: paths, note: _note.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Submitted. An admin will review your documents and notify you.')));
      Navigator.pop(context, true);
    } on FirebaseException {
      _snack('Upload failed. Check your connection and try again.');
    } catch (e) {
      _snack(e.toString());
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
    return Scaffold(
      appBar: AppBar(title: const Text('Get verified')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Verified donors get a badge that helps receivers trust them. Upload a clear photo of an '
            'official document. Only Blood Connect admins can see these files.',
          ),
          const SizedBox(height: 12),
          if (uid != null) _LatestRequest(uid: uid),
          if (!_canSubmit)
            Card(
              child: ListTile(
                leading: Icon(widget.verificationStatus == 'verified' ? Icons.verified : Icons.hourglass_top,
                    color: widget.verificationStatus == 'verified' ? AppColors.success : AppColors.warning),
                title: Text(widget.verificationStatus == 'verified'
                    ? 'You are already verified'
                    : 'Your documents are being reviewed'),
              ),
            )
          else ...[
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Document type'),
              items: [
                for (final e in kVerificationDocumentTypes.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: _busy ? null : (v) => setState(() => _type = v ?? 'cnic'),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < _files.length; i++)
                Stack(children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(_files[i].bytes, width: 100, height: 100, fit: BoxFit.cover),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: IconButton.filledTonal(
                      tooltip: 'Remove photo',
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
                label: const Text('Take photo'),
              ),
              OutlinedButton.icon(
                onPressed: _busy || _files.length >= 3 ? null : () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library),
                label: const Text('Choose from gallery'),
              ),
            ]),
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('Up to 3 photos, each under 5 MB.', style: TextStyle(color: AppColors.textSecondary)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLength: 500,
              maxLines: 2,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Note for the admin (optional)'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy || _files.isEmpty ? null : _submit,
              icon: _busy
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.upload),
              label: Text(_progress ?? 'Submit for verification'),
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
        return Card(
          child: ListTile(
            leading: const Icon(Icons.history),
            title: Text('Last submission: ${status.replaceAll('_', ' ')}'),
            subtitle: Text([
              if (d != null) 'Sent ${d.toLocal().toString().substring(0, 16)}',
              if (note.isNotEmpty) 'Admin note: $note',
            ].join('\n')),
          ),
        );
      },
    );
  }
}
