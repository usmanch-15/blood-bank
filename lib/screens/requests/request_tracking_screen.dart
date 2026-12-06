import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants/app_colors.dart';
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
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(success)));
    } on ServerActionException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } on FirestoreServiceException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } on FirebaseException catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(e.code == 'permission-denied'
              ? 'You are not allowed to do that.'
              : 'Action failed (${e.code}). Please try again.')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(
          content: Text('Something went wrong. Please try again.')));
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
              child: const Text('Go back')),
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
    return Scaffold(
      appBar: AppBar(title: const Text('Request details')),
      body: StreamBuilder<BloodRequestModel?>(
        stream: _request,
        builder: (context, snap) {
          if (snap.hasError) {
            return const _Message(
              icon: Icons.error_outline,
              text: 'Could not load this request. Check your connection.',
            );
          }
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final r = snap.data;
          if (r == null) {
            return const _Message(
              icon: Icons.search_off,
              text: 'This request no longer exists.',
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
    final out = <Widget>[];
    if (isRequestExpired(r)) {
      out.add(const _Banner(
        color: AppColors.textSecondary,
        icon: Icons.timer_off_outlined,
        text: 'This request has expired: its required-by time has passed.',
      ));
    }
    final review = reviewBannerText(r.review);
    if (review != null && r.requestStatus.isOpen) {
      out.add(_Banner(
        color: r.review == ReviewStatus.pendingReview
            ? AppColors.warning
            : AppColors.error,
        icon: Icons.admin_panel_settings_outlined,
        text: review,
      ));
    }
    if (r.requestStatus == RequestStatus.fulfilled) {
      out.add(const _Banner(
        color: AppColors.success,
        icon: Icons.check_circle_outline,
        text: 'All units received. Thank you to every donor!',
      ));
    }
    return [
      for (final w in out) ...[const SizedBox(height: 12), w],
    ];
  }

  // ------------------------------------------------------------- requester

  Future<void> _replyToAdmin(BloodRequestModel r) async {
    final ctrl = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reply to admin'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                'An admin asked for more information about this emergency request. '
                'The question is in your notifications.'),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              maxLines: 4,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Your answer',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: const Text('Send reply')),
        ],
      ),
    );
    ctrl.dispose();
    if (note == null || note.isEmpty || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AdminService().replyEmergencyClarification(r.id, note);
      messenger.showSnackBar(const SnackBar(
          content: Text('Reply sent. The request is back in the review queue.')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  List<Widget> _ownerSection(BloodRequestModel r) {
    return [
      if (r.review == ReviewStatus.clarification && r.requestStatus.isOpen) ...[
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => _replyToAdmin(r),
          icon: const Icon(Icons.reply_outlined),
          label: const Text('Reply to admin'),
        ),
        const SizedBox(height: 16),
      ],
      Row(
        children: [
          Expanded(
            child: Text('Donors',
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
              label: const Text('Find donors'),
            ),
        ],
      ),
      StreamBuilder<List<CommitmentModel>>(
        stream: _commitments,
        builder: (context, snap) {
          if (snap.hasError) {
            return const _Message(
              icon: Icons.error_outline,
              text: 'Could not load donors.',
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
                  ? 'No donor has accepted yet. Compatible donors nearby have been alerted.'
                  : 'Donors will be alerted after admin approval.',
              compact: true,
            );
          }
          return Column(
            children: [for (final c in list) _commitmentTile(r, c)],
          );
        },
      ),
      const SizedBox(height: 16),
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
                    'Cancel this request?',
                    'Donors will no longer see it and committed donors are released.',
                    'Cancel request',
                    destructive: true,
                  );
                  if (!ok || !mounted) return;
                  await _run('cancel', () => _firestore.cancelRequest(r.id),
                      success: 'Request cancelled.');
                },
          icon: const Icon(Icons.cancel_outlined),
          label: const Text('Cancel request'),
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
    final ok = await _confirm(
      'Mark $name as not ready?',
      'Their commitment is released, the unit opens for other donors, and '
          '$name will not appear in donor search for this request again.',
      'Mark not ready',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _run(
      'not-ready-$donorId',
      () => _functions.markDonorNotReady(requestId: requestId, donorId: donorId),
      success: '$name marked as not ready.',
    );
  }

  Widget _commitmentTile(BloodRequestModel r, CommitmentModel c) {
    final s = c.commitmentStatus;
    final busy = _busy != null;
    final name = c.donorName.isEmpty ? 'Donor' : c.donorName;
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
                      Text(commitmentStatusLabel(s),
                          style: TextStyle(color: commitmentColor(s), fontSize: 13)),
                    ],
                  ),
                ),
                if (s.isActive && r.requestStatus.isOpen)
                  IconButton(
                    tooltip: 'Call $name',
                    onPressed: () => startVoiceCall(context,
                        requestId: r.id, calleeId: c.donorId, calleeName: name),
                    icon: const Icon(Icons.call, color: AppColors.success),
                  ),
                if (s != CommitmentStatus.declined)
                  IconButton(
                    tooltip: 'Chat with $name',
                    onPressed: () => _openChat(r.id, c.donorId),
                    icon: const Icon(Icons.chat_bubble_outline),
                  ),
                if (s.isActive && r.requestStatus.isOpen)
                  PopupMenuButton<String>(
                    tooltip: 'More actions',
                    enabled: !busy,
                    onSelected: (v) {
                      if (v == 'not_ready') _markNotReady(r.id, c.donorId, name);
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'not_ready',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.person_off_outlined),
                          title: Text('Mark not ready'),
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
                                'Confirm blood received?',
                                'Only confirm after $name has actually donated. '
                                    'This records the donation and awards points. It cannot be undone.',
                                'Blood received',
                              );
                              if (!ok || !mounted) return;
                              await _run(
                                'confirm-${c.donorId}',
                                () => _functions.confirmDonation(
                                    requestId: r.id, donorId: c.donorId),
                                success: 'Donation confirmed. Thank you!',
                              );
                            },
                      icon: _busy == 'confirm-${c.donorId}'
                          ? const _Spinner()
                          : const Icon(Icons.check),
                      label: const Text('Blood received'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: busy || !canReleaseDonor(s)
                        ? null
                        : () async {
                            final ok = await _confirm(
                              'Release $name?',
                              'The unit becomes open again for other donors.',
                              'Release',
                              destructive: true,
                            );
                            if (!ok || !mounted) return;
                            await _run(
                              'release-${c.donorId}',
                              () => _functions.releaseDonor(
                                  requestId: r.id, donorId: c.donorId),
                              success: '$name released.',
                            );
                          },
                    child: const Text('Release'),
                  ),
                ],
              ),
              if (!canConfirmReceived(s))
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    '"Blood received" unlocks when the donor taps "I\'m ready".',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
        if (snap.hasError) {
          return const _Message(
            icon: Icons.error_outline,
            text: 'Could not load your commitment.',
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
                Text('Your response',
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
                          label: const Text('Chat'),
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
                                    ? 'Requester'
                                    : r.requesterName),
                            icon: const Icon(Icons.call),
                            label: const Text('Call'),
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
    switch (s) {
      case CommitmentStatus.accepted:
        return 'You accepted. Confirm you will donate by tapping "Agree".';
      case CommitmentStatus.agreed:
        return 'You agreed to donate. Go to the hospital and tap "I\'m ready" when you are there.';
      case CommitmentStatus.awaitingConfirmation:
        return 'Waiting for the requester to confirm they received your blood.';
      case CommitmentStatus.completed:
        return 'Donation confirmed. Thank you for saving a life!';
      case CommitmentStatus.released:
        return 'The requester released you from this request.';
      case CommitmentStatus.withdrawn:
        return 'You withdrew from this request.';
      case CommitmentStatus.declined:
      case null:
        return isAcceptingDonors(r)
            ? 'You can commit one unit to this request.'
            : 'This request is not accepting donors right now.';
    }
  }

  Widget _donorButton(BloodRequestModel r, DonorAction a) {
    final busy = _busy != null;
    final spinning = _busy == a.name;
    switch (a) {
      case DonorAction.accept:
        return FilledButton.icon(
          onPressed: busy
              ? null
              : () => _run(a.name, () => _functions.acceptRequest(r.id),
                  success: 'Accepted. The requester has been notified.'),
          icon: spinning ? const _Spinner() : const Icon(Icons.volunteer_activism),
          label: const Text('Accept request'),
        );
      case DonorAction.agree:
        return FilledButton.icon(
          onPressed: busy
              ? null
              : () => _run(a.name, () => _functions.agreeToDonate(r.id),
                  success: 'Thanks! The requester knows you are coming.'),
          icon: spinning ? const _Spinner() : const Icon(Icons.handshake_outlined),
          label: const Text('Agree to donate'),
        );
      case DonorAction.ready:
        return FilledButton.icon(
          onPressed: busy
              ? null
              : () => _run(a.name, () => _functions.markReady(r.id),
                  success: 'The requester has been asked to confirm.'),
          icon: spinning ? const _Spinner() : const Icon(Icons.check_circle_outline),
          label: const Text("I'm ready"),
        );
      case DonorAction.withdraw:
        return OutlinedButton.icon(
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
          onPressed: busy
              ? null
              : () async {
                  final ok = await _confirm(
                    'Withdraw?',
                    'The requester will be notified and the unit reopened for other donors.',
                    'Withdraw',
                    destructive: true,
                  );
                  if (!ok || !mounted) return;
                  await _run(a.name, () => _functions.withdraw(r.id),
                      success: 'You withdrew from this request.');
                },
          icon: spinning ? const _Spinner() : const Icon(Icons.undo),
          label: const Text('Withdraw'),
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
    final s = isRequestExpired(request) ? RequestStatus.expired : request.requestStatus;
    final underReview = s.isOpen && !request.review.isVisibleToDonors;
    final label = underReview
        ? (request.review == ReviewStatus.pendingReview ? 'In review' : 'On hold')
        : requestStatusLabel(s);
    final color = underReview ? AppColors.warning : requestStatusColor(s);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(label,
          style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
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
                  Text(r.patientName.isEmpty ? 'Patient' : r.patientName,
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold)),
                  if (r.patientAge > 0 || r.patientGender.isNotEmpty)
                    Text([
                      if (r.patientAge > 0) '${r.patientAge} yrs',
                      if (r.patientGender.isNotEmpty) r.patientGender,
                    ].join(' · ')),
                  if (r.requesterName.isNotEmpty)
                    Text('Requested by ${r.requesterName}',
                        style: theme.textTheme.bodySmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      RequestStatusChip(request: r),
                      _Pill(text: r.urgencyLevel.label, color: _urgencyColor(r.urgencyLevel)),
                      if (r.isSos) const _Pill(text: 'SOS', color: AppColors.primaryDarkRed),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$done of ${r.unitsNeeded} unit${r.unitsNeeded == 1 ? '' : 's'} received',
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
                    'Needed by ${DateFormat('EEE d MMM, h:mm a').format(r.requiredBy)}'
                    '${expired ? ' (passed)' : ' · ${_formatLeft(left)} left'}',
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

  static String _formatLeft(Duration d) {
    if (d.inDays >= 1) return '${d.inDays}d ${d.inHours % 24}h';
    if (d.inHours >= 1) return '${d.inHours}h ${d.inMinutes % 60}m';
    return '${d.inMinutes.clamp(0, 59)}m';
  }
}

class _HospitalCard extends StatelessWidget {
  const _HospitalCard({required this.request});
  final BloodRequestModel request;

  @override
  Widget build(BuildContext context) {
    final r = request;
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
                  child: Text(r.hospitalName.isEmpty ? 'Hospital' : r.hospitalName,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
            if (r.hospitalAddress.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 32),
                child: Text(r.hospitalAddress),
              ),
            if (r.notes != null && r.notes!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8, left: 32),
                child: Text('Notes: ${r.notes}',
                    style: const TextStyle(color: AppColors.textSecondary)),
              ),
            if (r.hasHospitalLocation) ...[
              const SizedBox(height: 12),
              StaticPinMap(point: LatLng(r.hospitalLat!, r.hospitalLng!)),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await OsmMap.openDirections(
                      r.hospitalLat!, r.hospitalLng!,
                      label: r.hospitalName);
                  if (!ok) {
                    messenger.showSnackBar(const SnackBar(
                        content: Text('No maps app or browser available.')));
                  }
                },
                icon: const Icon(Icons.directions),
                label: const Text('Directions'),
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
        if (snap.connectionState != ConnectionState.done) {
          return const ListTile(
            leading: _Spinner(),
            title: Text('Loading contact…'),
            dense: true,
          );
        }
        final phone = snap.data;
        if (snap.hasError || phone == null || phone.isEmpty) {
          return const ListTile(
            leading: Icon(Icons.phone_disabled_outlined),
            title: Text('Contact number not available yet'),
            subtitle: Text('It is shared once the server records your commitment.'),
            dense: true,
          );
        }
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.phone, color: AppColors.success),
          title: Text(phone),
          subtitle: const Text('Requester contact'),
          trailing: IconButton.filledTonal(
            tooltip: 'Call',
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
          color: color,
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
