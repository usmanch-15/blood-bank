import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/enum_labels.dart';
import '../../models/blood_request_model.dart';
import '../../models/commitment_model.dart';
import '../../models/conversation_model.dart';
import '../../models/enums.dart';
import '../../services/firestore_service.dart';
import '../../services/functions_service.dart';
import '../../services/admin_service.dart';
import '../../widgets/osm_map.dart';
import '../communication/chat_screen.dart';
import '../communication/voice_call_screen.dart';
import '../maps/nearby_donors_map_screen.dart';
import '../receiver/sos_status_screen.dart';
import 'request_tracking_logic.dart';
import 'widgets/donor_travel_panel.dart';
import 'widgets/live_donor_tracker.dart';

/// Live view of one blood request, shared by the requester and donors.
///
/// - Requester: units progress, committed donors with "Blood received" /
///   "Release", cancel request.
/// - Donor: own commitment state with Accept → Agree → I'm ready / Withdraw,
///   and the requester's phone once committed.
class RequestTrackingScreen extends StatefulWidget {
  const RequestTrackingScreen({super.key, required this.requestId});

  final String requestId;

  @override
  State<RequestTrackingScreen> createState() => _RequestTrackingScreenState();
}

class _RequestTrackingScreenState extends State<RequestTrackingScreen> {
  final _firestore = FirestoreService();
  final _functions = FunctionsService();
  late final Stream<BloodRequestModel?> _request =
      _firestore.streamRequest(widget.requestId);
  late final Stream<List<CommitmentModel>> _commitments =
      _firestore.streamCommitments(widget.requestId);
  Stream<CommitmentModel?>? _myCommitment;

  /// Key of the action currently running (disables all action buttons).
  String? _busy;

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  /// Chat between the requester and one donor (conversations/{rid}_{did}).
  void _openChat(String requestId, String donorId) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ChatScreen(
              conversationId: ConversationModel.idFor(requestId, donorId))));

  Stream<CommitmentModel?> _myCommitmentStream(String uid) => _myCommitment ??=
      _firestore.streamMyCommitment(widget.requestId, uid);

  Future<void> _run(String key, Future<void> Function() action,
      {required String success}) async {
    if (_busy != null) return;
    setState(() => _busy = key);
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(success)));
    } on ServerActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.m(e.message))));
    } on FirestoreServiceException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.m(e.message))));
    } on FirebaseException catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(e.code == 'permission-denied'
              ? l.t('tracking.notAllowed')
              : l.t('tracking.actionFailed', {'code': e.code}))));
    } catch (_) {
      messenger.showSnackBar(
          SnackBar(content: Text(l.t('common.error'))));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<bool> _confirm(String title, String body, String action,
      {bool destructive = false}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(ctx.l10n.t('tracking.goBack'))),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(backgroundColor: AppColors.error)
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('tracking.title'))),
      body: StreamBuilder<BloodRequestModel?>(
        stream: _request,
        builder: (context, snap) {
          if (snap.hasError) {
            return _Message(
              icon: Icons.error_outline,
              text: l.t('tracking.loadError'),
            );
          }
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final r = snap.data;
          if (r == null) {
            return _Message(
              icon: Icons.search_off,
              text: l.t('tracking.notFound'),
            );
          }
          final uid = _uid;
          final isOwner = uid != null && r.requesterId == uid;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _HeaderCard(request: r),
              ..._banners(r),
              const SizedBox(height: 12),
              _ProgressCard(request: r),
              const SizedBox(height: 12),
              _HospitalCard(request: r),
              const SizedBox(height: 16),
              if (isOwner)
                ..._ownerSection(r)
              else if (uid != null)
                _donorSection(r, uid),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _banners(BloodRequestModel r) {
    final l = context.l10n;
    final out = <Widget>[];
    if (isRequestExpired(r)) {
      out.add(_Banner(
        color: AppColors.textSecondary,
        icon: Icons.timer_off_outlined,
        text: l.t('tracking.expiredBanner'),
      ));
    }
    final review = reviewBannerText(r.review);
    if (review != null && r.requestStatus.isOpen) {
      out.add(_Banner(
        color: r.review == ReviewStatus.pendingReview
            ? AppColors.warning
            : AppColors.error,
        icon: Icons.admin_panel_settings_outlined,
        text: l.m(review),
      ));
    }
    if (r.requestStatus == RequestStatus.fulfilled) {
      out.add(_Banner(
        color: AppColors.success,
        icon: Icons.check_circle_outline,
        text: l.t('tracking.fulfilledBanner'),
      ));
    }
    return [
      for (final w in out) ...[const SizedBox(height: 12), w],
    ];
  }

  // ------------------------------------------------------------- requester

  Future<void> _replyToAdmin(BloodRequestModel r) async {
    final l = context.l10n;
    final ctrl = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('tracking.replyTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.t('tracking.replyBody')),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLines: 4,
              maxLength: 1000,
              decoration: InputDecoration(
                labelText: l.t('tracking.replyAnswer'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l.t('common.cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: Text(l.t('tracking.replySend'))),
        ],
      ),
    );
    ctrl.dispose();
    if (note == null || note.isEmpty || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AdminService().replyEmergencyClarification(r.id, note);
      messenger.showSnackBar(
          SnackBar(content: Text(l.t('tracking.replySent'))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.m(e.toString()))));
    }
  }

  /// Owner "Close request" (spec 5.2 step 7): optional reason, then the
  /// closeRequest callable (fulfilled if a unit was received, else cancelled).
  Future<void> _closeRequest(BloodRequestModel r) async {
    final l = context.l10n;
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('tracking.closeTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.t('tracking.closeBody')),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLength: 300,
              decoration: InputDecoration(
                labelText: l.t('tracking.closeReason'),
                hintText: l.t('tracking.closeReasonHint'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l.t('tracking.goBack'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: Text(l.t('tracking.closeAction'))),
        ],
      ),
    );
    ctrl.dispose();
    if (reason == null || !mounted) return;
    await _run('close', () => _functions.closeRequest(r.id, reason: reason),
        success: l.t('tracking.closed'));
  }

  List<Widget> _ownerSection(BloodRequestModel r) {
    final l = context.l10n;
    return [
      if (r.isSos) ...[
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => SosStatusScreen(sosId: r.id, requestId: r.id),
          )),
          icon: const Icon(Icons.sos),
          label: Text(l.t('tracking.viewSos')),
        ),
        const SizedBox(height: 16),
      ],
      if (r.review == ReviewStatus.clarification && r.requestStatus.isOpen) ...[
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => _replyToAdmin(r),
          icon: const Icon(Icons.reply_outlined),
          label: Text(l.t('tracking.replyTitle')),
        ),
        const SizedBox(height: 16),
      ],
      Row(
        children: [
          Expanded(
            child: Text(l.t('tracking.donors'),
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
          ),
          if (isAcceptingDonors(r))
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => NearbyDonorsMapScreen(requestId: r.id),
              )),
              icon: const Icon(Icons.person_search),
              label: Text(l.t('tracking.findDonors')),
            ),
        ],
      ),
      StreamBuilder<List<CommitmentModel>>(
        stream: _commitments,
        builder: (context, snap) {
          if (snap.hasError) {
            return _Message(
              icon: Icons.error_outline,
              text: l.t('tracking.donorsLoadError'),
              compact: true,
            );
          }
          if (!snap.hasData) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final list = [...snap.data!]..sort((a, b) =>
              _commitOrder(a.commitmentStatus).compareTo(_commitOrder(b.commitmentStatus)));
          if (list.isEmpty) {
            return _Message(
              icon: Icons.hourglass_empty,
              text: r.review.isVisibleToDonors
                  ? l.t('tracking.noDonorsYet')
                  : l.t('tracking.alertAfterApproval'),
              compact: true,
            );
          }
          return Column(
            children: [for (final c in list) _commitmentTile(r, c)],
          );
        },
      ),
      const SizedBox(height: 16),
      if (canCancelRequest(r)) ...[
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: _busy != null ? null : () => _closeRequest(r),
          icon: const Icon(Icons.task_alt_outlined),
          label: Text(l.t('tracking.closeAction')),
        ),
        const SizedBox(height: 8),
      ],
      if (canCancelRequest(r))
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: _busy != null
              ? null
              : () async {
                  final ok = await _confirm(
                    l.t('tracking.cancelTitle'),
                    l.t('tracking.cancelBody'),
                    l.t('tracking.cancelAction'),
                    destructive: true,
                  );
                  if (!ok || !mounted) return;
                  await _run('cancel', () => _firestore.cancelRequest(r.id),
                      success: l.t('tracking.cancelled'));
                },
          icon: const Icon(Icons.cancel_outlined),
          label: Text(l.t('tracking.cancelAction')),
        ),
    ];
  }

  static int _commitOrder(CommitmentStatus s) {
    switch (s) {
      case CommitmentStatus.awaitingConfirmation:
        return 0;
      case CommitmentStatus.agreed:
        return 1;
      case CommitmentStatus.accepted:
        return 2;
      case CommitmentStatus.completed:
        return 3;
      default:
        return 4;
    }
  }

  /// Spec 6.4: requester marks a committed donor "not ready". Releases the
  /// commitment and hides the donor from donor search for this request.
  Future<void> _markNotReady(String requestId, String donorId, String name) async {
    final l = context.l10n;
    final ok = await _confirm(
      l.t('tracking.notReadyTitle', {'name': name}),
      l.t('tracking.notReadyBody', {'name': name}),
      l.t('tracking.notReadyAction'),
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _run(
      'not-ready-$donorId',
      () => _functions.markDonorNotReady(requestId: requestId, donorId: donorId),
      success: l.t('tracking.notReadyDone', {'name': name}),
    );
  }

  Widget _commitmentTile(BloodRequestModel r, CommitmentModel c) {
    final s = c.commitmentStatus;
    final l = context.l10n;
    final busy = _busy != null;
    final name = c.donorName.isEmpty ? l.t('tracking.donorFallback') : c.donorName;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                BloodGroupBadge(
                    bloodGroup: c.donorBloodGroup, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(l.t('tracking.commitment.${s.value}'),
                          style: TextStyle(
                              color: AppColors.readableOn(commitmentColor(s),
                                  Theme.of(context).brightness),
                              fontSize: 13)),
                    ],
                  ),
                ),
                if (s.isActive && r.requestStatus.isOpen)
                  IconButton(
                    tooltip: l.t('tracking.callName', {'name': name}),
                    onPressed: () => startVoiceCall(context,
                        requestId: r.id, calleeId: c.donorId, calleeName: name),
                    icon: const Icon(Icons.call, color: AppColors.success),
                  ),
                if (s != CommitmentStatus.declined)
                  IconButton(
                    tooltip: l.t('tracking.chatWith', {'name': name}),
                    onPressed: () => _openChat(r.id, c.donorId),
                    icon: const Icon(Icons.chat_bubble_outline),
                  ),
                if (s.isActive && r.requestStatus.isOpen)
                  PopupMenuButton<String>(
                    tooltip: l.t('common.more'),
                    enabled: !busy,
                    onSelected: (v) {
                      if (v == 'not_ready') _markNotReady(r.id, c.donorId, name);
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'not_ready',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.person_off_outlined),
                          title: Text(l.t('tracking.notReadyAction')),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            if (s.isActive) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: busy || !canConfirmReceived(s)
                          ? null
                          : () async {
                              final ok = await _confirm(
                                l.t('tracking.confirmTitle'),
                                l.t('tracking.confirmBody', {'name': name}),
                                l.t('tracking.bloodReceived'),
                              );
                              if (!ok || !mounted) return;
                              await _run(
                                'confirm-${c.donorId}',
                                () => _functions.confirmDonation(
                                    requestId: r.id, donorId: c.donorId),
                                success: l.t('tracking.confirmedSnack'),
                              );
                            },
                      icon: _busy == 'confirm-${c.donorId}'
                          ? const _Spinner()
                          : const Icon(Icons.check),
                      label: Text(l.t('tracking.bloodReceived')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: busy || !canReleaseDonor(s)
                        ? null
                        : () async {
                            final ok = await _confirm(
                              l.t('tracking.releaseTitle', {'name': name}),
                              l.t('tracking.releaseBody'),
                              l.t('tracking.release'),
                              destructive: true,
                            );
                            if (!ok || !mounted) return;
                            await _run(
                              'release-${c.donorId}',
                              () => _functions.releaseDonor(
                                  requestId: r.id, donorId: c.donorId),
                              success: l.t('tracking.releasedSnack', {'name': name}),
                            );
                          },
                    child: Text(l.t('tracking.release')),
                  ),
                ],
              ),
              if (!canConfirmReceived(s))
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 6),
                  child: Text(
                    l.t('tracking.receivedHint'),
                    style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
              // v4: donor on the way / arrived, live map + ETA.
              LiveDonorTracker(
                  key: ValueKey('live-${c.donorId}'), request: r, commitment: c),
            ],
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------------- donor

  Widget _donorSection(BloodRequestModel r, String uid) {
    return StreamBuilder<CommitmentModel?>(
      stream: _myCommitmentStream(uid),
      builder: (context, snap) {
        final l = context.l10n;
        if (snap.hasError) {
          return _Message(
            icon: Icons.error_outline,
            text: l.t('tracking.myCommitmentError'),
            compact: true,
          );
        }
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final status = snap.data?.commitmentStatus;
        final actions =
            donorActionsFor(status, requestOpen: isAcceptingDonors(r));
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l.t('tracking.yourResponse'),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(_donorStatusText(status, r)),
                if (donorCanSeeContact(status)) ...[
                  const SizedBox(height: 12),
                  _ContactPhoneTile(
                    key: ValueKey('phone-${status?.value}'),
                    requestId: r.id,
                    firestore: _firestore,
                  ),
                ],
                if (status != null && status != CommitmentStatus.declined) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _openChat(r.id, uid),
                          icon: const Icon(Icons.chat_bubble_outline),
                          label: Text(l.t('tracking.chat')),
                        ),
                      ),
                      if (status.isActive && r.requestStatus.isOpen) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => startVoiceCall(context,
                                requestId: r.id,
                                calleeId: r.requesterId,
                                calleeName: r.requesterName.isEmpty
                                    ? l.t('tracking.requesterFallback')
                                    : r.requesterName),
                            icon: const Icon(Icons.call),
                            label: Text(l.t('common.call')),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
                // v4: "I'm on my way" / live location / "I've arrived".
                if (snap.data != null)
                  DonorTravelPanel(request: r, commitment: snap.data!),
                for (final a in actions) ...[
                  const SizedBox(height: 10),
                  _donorButton(r, a),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  String _donorStatusText(CommitmentStatus? s, BloodRequestModel r) {
    final l = context.l10n;
    switch (s) {
      case CommitmentStatus.accepted:
        return l.t('tracking.donor.accepted');
      case CommitmentStatus.agreed:
        return l.t('tracking.donor.agreed');
      case CommitmentStatus.awaitingConfirmation:
        return l.t('tracking.donor.awaiting');
      case CommitmentStatus.completed:
        return l.t('tracking.donor.completed');
      case CommitmentStatus.released:
        return l.t('tracking.donor.released');
      case CommitmentStatus.withdrawn:
        return l.t('tracking.donor.withdrawn');
      case CommitmentStatus.declined:
      case null:
        return isAcceptingDonors(r)
            ? l.t('tracking.donor.canCommit')
            : l.t('tracking.donor.notAccepting');
    }
  }

  Widget _donorButton(BloodRequestModel r, DonorAction a) {
    final l = context.l10n;
    final busy = _busy != null;
    final spinning = _busy == a.name;
    switch (a) {
      case DonorAction.accept:
        return FilledButton.icon(
          onPressed: busy
              ? null
              : () => _run(a.name, () => _functions.acceptRequest(r.id),
                  success: l.t('tracking.acceptedSnack')),
          icon: spinning ? const _Spinner() : const Icon(Icons.volunteer_activism),
          label: Text(l.t('tracking.accept')),
        );
      case DonorAction.agree:
        return FilledButton.icon(
          onPressed: busy
              ? null
              : () => _run(a.name, () => _functions.agreeToDonate(r.id),
                  success: l.t('tracking.agreedSnack')),
          icon: spinning ? const _Spinner() : const Icon(Icons.handshake_outlined),
          label: Text(l.t('tracking.agree')),
        );
      case DonorAction.ready:
        return FilledButton.icon(
          onPressed: busy
              ? null
              : () => _run(a.name, () => _functions.markReady(r.id),
                  success: l.t('tracking.readySnack')),
          icon: spinning ? const _Spinner() : const Icon(Icons.check_circle_outline),
          label: Text(l.t('tracking.ready')),
        );
      case DonorAction.withdraw:
        return OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
          onPressed: busy
              ? null
              : () async {
                  final ok = await _confirm(
                    l.t('tracking.withdrawTitle'),
                    l.t('tracking.withdrawBody'),
                    l.t('tracking.withdraw'),
                    destructive: true,
                  );
                  if (!ok || !mounted) return;
                  await _run(a.name, () => _functions.withdraw(r.id),
                      success: l.t('tracking.donor.withdrawn'));
                },
          icon: spinning ? const _Spinner() : const Icon(Icons.undo),
          label: Text(l.t('tracking.withdraw')),
        );
    }
  }
}

// ======================================================================
// Shared bits (also used by the receiver dashboard).
// ======================================================================

Color requestStatusColor(RequestStatus s) {
  switch (s) {
    case RequestStatus.pending:
      return AppColors.warning;
    case RequestStatus.accepted:
      return AppColors.info;
    case RequestStatus.partiallyFulfilled:
      return Colors.teal;
    case RequestStatus.fulfilled:
      return AppColors.success;
    case RequestStatus.cancelled:
    case RequestStatus.expired:
      return AppColors.textSecondary;
  }
}

Color commitmentColor(CommitmentStatus s) {
  switch (s) {
    case CommitmentStatus.accepted:
    case CommitmentStatus.agreed:
      return AppColors.info;
    case CommitmentStatus.awaitingConfirmation:
      return AppColors.warning;
    case CommitmentStatus.completed:
      return AppColors.success;
    default:
      return AppColors.textSecondary;
  }
}

/// Small coloured status pill for a request (expired shown when the
/// deadline passed, even before the server job runs).
class RequestStatusChip extends StatelessWidget {
  const RequestStatusChip({super.key, required this.request});
  final BloodRequestModel request;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = isRequestExpired(request) ? RequestStatus.expired : request.requestStatus;
    final underReview = s.isOpen && !request.review.isVisibleToDonors;
    final label = underReview
        ? (request.review == ReviewStatus.pendingReview
            ? l.t('tracking.inReview')
            : l.t('tracking.onHold'))
        : l.requestStatus(s);
    final color = underReview ? AppColors.warning : requestStatusColor(s);
    final textColor = AppColors.readableOn(color, Theme.of(context).brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(label,
          style: TextStyle(
              color: textColor, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.request});
  final BloodRequestModel request;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final theme = Theme.of(context);
    final l = context.l10n;
    final gender = r.patientGender.toLowerCase();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            BloodGroupBadge(bloodGroup: r.bloodGroup, size: 56),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.patientName.isEmpty ? l.t('tracking.patient') : r.patientName,
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  if (r.patientAge > 0 || r.patientGender.isNotEmpty)
                    Text([
                      if (r.patientAge > 0)
                        l.t('tracking.ageYears', {'age': r.patientAge}),
                      if (r.patientGender.isNotEmpty)
                        const {'male', 'female', 'other'}.contains(gender)
                            ? l.t('tracking.gender.$gender')
                            : r.patientGender,
                    ].join(' · ')),
                  if (r.requesterName.isNotEmpty)
                    Text(l.t('tracking.requestedBy', {'name': r.requesterName}),
                        style: theme.textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      RequestStatusChip(request: r),
                      _Pill(text: l.urgency(r.urgencyLevel), color: _urgencyColor(r.urgencyLevel)),
                      if (r.isSos)
                        _Pill(text: l.t('common.sos'), color: AppColors.primaryDarkRed),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Color _urgencyColor(Urgency u) => switch (u) {
        Urgency.critical => AppColors.primaryDarkRed,
        Urgency.urgent => AppColors.error,
        Urgency.normal => AppColors.warning,
        Urgency.low => AppColors.success,
      };
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.request});
  final BloodRequestModel request;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final needed = r.unitsNeeded <= 0 ? 1 : r.unitsNeeded;
    final done = r.unitsFulfilled.clamp(0, needed);
    final expired = isRequestExpired(r);
    final left = r.requiredBy.difference(DateTime.now());
    final l = context.l10n;
    final date = DateFormat('EEE d MMM, h:mm a', l.isUrdu ? 'ur' : null).format(r.requiredBy);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.tp('tracking.unitsReceived', r.unitsNeeded, {'done': done}),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: done / needed,
                minHeight: 10,
                backgroundColor: Colors.grey.shade200,
                color: AppColors.success,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.schedule,
                    size: 18,
                    color: expired ? AppColors.error : AppColors.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    expired
                        ? l.t('tracking.neededByPassed', {'date': date})
                        : l.t('tracking.neededByLeft',
                            {'date': date, 'time': _formatLeft(l, left)}),
                    style: TextStyle(color: expired ? AppColors.error : null),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _formatLeft(AppLocalizations l, Duration d) {
    if (d.inDays >= 1) {
      return l.t('tracking.dur.dh', {'d': d.inDays, 'h': d.inHours % 24});
    }
    if (d.inHours >= 1) {
      return l.t('tracking.dur.hm', {'h': d.inHours, 'm': d.inMinutes % 60});
    }
    return l.t('tracking.dur.m', {'m': d.inMinutes.clamp(0, 59)});
  }
}

class _HospitalCard extends StatelessWidget {
  const _HospitalCard({required this.request});
  final BloodRequestModel request;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final l = context.l10n;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.local_hospital, color: AppColors.primaryRed),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(r.hospitalName.isEmpty ? l.t('tracking.hospital') : r.hospitalName,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            if (r.hospitalAddress.isNotEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 4, start: 32),
                child: Text(r.hospitalAddress),
              ),
            if (r.notes != null && r.notes!.isNotEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 8, start: 32),
                child: Text(l.t('tracking.notes', {'notes': r.notes}),
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
            if (r.hasHospitalLocation) ...[
              const SizedBox(height: 12),
              Semantics(
                label: l.t('tracking.mapLabel', {'hospital': r.hospitalName}),
                child: ExcludeSemantics(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: StaticPinMap(
                        point: LatLng(r.hospitalLat!, r.hospitalLng!)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await OsmMap.openDirections(
                      r.hospitalLat!, r.hospitalLng!,
                      label: r.hospitalName);
                  if (!ok) {
                    messenger.showSnackBar(SnackBar(
                        content: Text(l.t('tracking.noMapsApp'))));
                  }
                },
                icon: const Icon(Icons.directions),
                label: Text(l.t('tracking.directions')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ContactPhoneTile extends StatefulWidget {
  const _ContactPhoneTile({super.key, required this.requestId, required this.firestore});
  final String requestId;
  final FirestoreService firestore;

  @override
  State<_ContactPhoneTile> createState() => _ContactPhoneTileState();
}

class _ContactPhoneTileState extends State<_ContactPhoneTile> {
  late final Future<String?> _phone =
      widget.firestore.getRequestContactPhone(widget.requestId);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _phone,
      builder: (context, snap) {
        final l = context.l10n;
        if (snap.connectionState != ConnectionState.done) {
          return ListTile(
            leading: const _Spinner(),
            title: Text(l.t('tracking.loadingContact')),
            dense: true,
          );
        }
        final phone = snap.data;
        if (snap.hasError || phone == null || phone.isEmpty) {
          return ListTile(
            leading: const Icon(Icons.phone_disabled_outlined),
            title: Text(l.t('tracking.noContact')),
            subtitle: Text(l.t('tracking.noContactSub')),
            dense: true,
          );
        }
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.phone, color: AppColors.success),
          // Phone numbers read left-to-right even in Urdu.
          title: Text(phone, textDirection: TextDirection.ltr,
              textAlign: TextAlign.start),
          subtitle: Text(l.t('tracking.requesterContact')),
          trailing: IconButton.filledTonal(
            tooltip: l.t('common.call'),
            icon: const Icon(Icons.call),
            onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
          ),
        );
      },
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.color, required this.icon, required this.text});
  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          // Darkened so white text keeps >= 4.5:1 contrast (orange/green).
          color: AppColors.readableOn(color, Brightness.light),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: const TextStyle(
                color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
      );
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.compact = false});
  final IconData icon;
  final String text;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: EdgeInsets.all(compact ? 12 : 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: compact ? 32 : 48, color: AppColors.textSecondary),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center),
        ],
      ),
    );
    return compact ? body : Center(child: body);
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();
  @override
  Widget build(BuildContext context) => const SizedBox(
      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2));
}
