import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';
import '../../models/donation_model.dart';
import '../../models/enums.dart';
import '../../services/firestore_service.dart';
import '../../services/rewards_service.dart';
import 'certificate_screen.dart';
import 'donor_navigation.dart';
import 'widgets/donor_widgets.dart';

/// Donations (`donations` where donorId == me), newest first, with status
/// labels, certificate, acknowledge and dispute actions (spec 6.2).
class DonationHistoryScreen extends StatefulWidget {
  const DonationHistoryScreen({super.key, this.embedded = false, this.actions});

  /// True when shown as a dashboard tab (no back arrow).
  final bool embedded;
  final List<Widget>? actions;

  @override
  State<DonationHistoryScreen> createState() => _DonationHistoryScreenState();
}

Color donationStatusColor(DonationStatus s) {
  switch (s) {
    case DonationStatus.completed:
      return AppColors.success;
    case DonationStatus.accepted:
      return AppColors.info;
    case DonationStatus.cancelled:
      return AppColors.textSecondary;
    case DonationStatus.disputed:
      return AppColors.warning;
  }
}

class _DonationHistoryScreenState extends State<DonationHistoryScreen> {
  final _db = FirestoreService();
  final _rewards = RewardsService();
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late Stream<List<DonationModel>>? _stream =
      _uid == null ? null : _db.streamDonationHistory(_uid);
  final Set<String> _busy = {};

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('history.title')),
        automaticallyImplyLeading: !widget.embedded,
        actions: widget.actions,
      ),
      body: _stream == null
          ? EmptyState(
              icon: Icons.lock_outline, title: l.t('history.signInAgain'))
          : StreamBuilder<List<DonationModel>>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return ErrorState(
                    message: l.m(friendlyError(snap.error)),
                    onRetry: () => setState(
                        () => _stream = _db.streamDonationHistory(_uid!)),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snap.data!;
                if (items.isEmpty) {
                  return EmptyState(
                    icon: Icons.volunteer_activism,
                    title: l.t('history.empty.title'),
                    message: l.t('history.empty.body'),
                  );
                }
                final confirmed = items.where((d) => d.isCompleted).toList();
                final points =
                    confirmed.fold<int>(0, (sum, d) => sum + d.pointsEarned);
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _stat('${confirmed.length}', l.t('history.stat.confirmed')),
                            _stat('$points', l.t('history.stat.points')),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final d in items) _tile(d),
                  ],
                );
              },
            ),
    );
  }

  Widget _stat(String value, String label) => Column(
        children: [
          Text(value,
              style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryRed)),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      );

  Widget _tile(DonationModel d) {
    final l = context.l10n;
    final s = d.donationStatus;
    final requestId = d.requestId;
    final uid = _uid!;
    final busy = _busy.contains(d.id);
    String? note;
    if (s == DonationStatus.disputed) {
      note = d.disputedBy == uid
          ? l.t('history.note.youDisputed')
          : l.t('history.note.requesterDisputed');
    } else if (d.disputeResolvedAt != null) {
      note = s == DonationStatus.cancelled
          ? l.t(d.pointsReversed
              ? 'history.note.cancelledPointsRemoved'
              : 'history.note.cancelled')
          : l.t('history.note.kept');
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            leading: BloodGroupBadge(d.bloodGroup, size: 40),
            title: Text(d.hospitalName.isEmpty ? l.t('history.donation') : d.hospitalName),
            subtitle: Text(
              '${DateFormat('d MMM yyyy', l.localeName).format(d.donationDate.toLocal())}'
              '${s == DonationStatus.completed ? ' · ${l.t('history.plusPoints', {'points': d.pointsEarned})}' : ''}'
              '${d.isAcknowledged ? ' · ${l.t('history.acknowledged')}' : ''}',
            ),
            trailing: StatusChip(
                label: l.donationStatus(s), color: donationStatusColor(s)),
            onTap: requestId == null
                ? null
                : () => openRequestTracking(context, requestId),
          ),
          if (note != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 4),
              child: Text(note,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
            ),
          if (d.hasCertificate || d.canDispute(uid))
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 4),
              child: Wrap(
                spacing: 4,
                children: [
                  if (d.hasCertificate)
                    TextButton.icon(
                      onPressed: () => _certificate(d),
                      icon: const Icon(Icons.card_membership, size: 18),
                      label: Text(l.t('history.certificate')),
                    ),
                  if (d.canAcknowledge(uid))
                    TextButton.icon(
                      onPressed: busy ? null : () => _acknowledge(d),
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(l.t('history.acknowledge')),
                    ),
                  if (d.canDispute(uid))
                    TextButton.icon(
                      onPressed: busy ? null : () => _dispute(d),
                      style: TextButton.styleFrom(foregroundColor: AppColors.warning),
                      icon: const Icon(Icons.report_gmailerrorred, size: 18),
                      label: Text(l.t('history.dispute')),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _certificate(DonationModel d) async {
    var name = d.donorName;
    if (name.trim().isEmpty) {
      name = (await _db.getUser(_uid!).catchError((_) => null))?.name ?? '';
    }
    if (!mounted) return;
    await CertificateScreen.open(context, d, donorName: name);
  }

  Future<void> _guard(String id, Future<void> Function() action, String ok) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    setState(() => _busy.add(id));
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(ok)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(l.m(friendlyError(e))), backgroundColor: AppColors.error));
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _acknowledge(DonationModel d) => _guard(
      d.id,
      () => _rewards.acknowledgeDonation(d.id),
      context.l10n.t('history.acknowledgedSnack'));

  Future<void> _dispute(DonationModel d) async {
    final r = await showDisputeDialog(context);
    if (r == null || !mounted) return;
    await _guard(
        d.id,
        () => _rewards.disputeDonation(d.id, reason: r.reason, details: r.details),
        context.l10n.t('history.disputeSent'));
  }
}

/// Asks for a dispute reason + details. Returns null when cancelled.
Future<({String reason, String details})?> showDisputeDialog(BuildContext context) {
  return showDialog<({String reason, String details})>(
    context: context,
    builder: (_) => const _DisputeDialog(),
  );
}

class _DisputeDialog extends StatefulWidget {
  const _DisputeDialog();
  @override
  State<_DisputeDialog> createState() => _DisputeDialogState();
}

class _DisputeDialogState extends State<_DisputeDialog> {
  String _reason = kDisputeReasons.keys.first;
  final _details = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.t('history.dispute.title')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.t('history.dispute.body')),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v ?? _reason),
              child: Column(children: [
                for (final e in kDisputeReasons.entries)
                  RadioListTile<String>(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: e.key,
                    title: Text(l.t('history.dispute.reason.${e.key}')),
                  ),
              ]),
            ),
            TextField(
              controller: _details,
              maxLines: 3,
              maxLength: 2000,
              decoration: InputDecoration(
                labelText: l.t(_reason == 'other'
                    ? 'history.dispute.detailsRequired'
                    : 'history.dispute.detailsOptional'),
                errorText: _error,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.t('common.cancel'))),
        FilledButton(
          onPressed: () {
            final details = _details.text.trim();
            if (_reason == 'other' && details.isEmpty) {
              setState(() => _error = l.t('history.dispute.describe'));
              return;
            }
            Navigator.pop(context, (reason: _reason, details: details));
          },
          child: Text(l.t('history.dispute.send')),
        ),
      ],
    );
  }
}
