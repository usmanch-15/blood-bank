import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_spacing.dart';
import '../../controllers/auth_controller.dart';
import '../../core/errors/app_exceptions.dart';
import '../../l10n/app_localizations.dart';
import '../../services/workflow_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/live_location_card.dart';
import '../../widgets/premium_states.dart';
import '../../widgets/report_misuse_button.dart';
import '../../widgets/status_badge.dart';
import '../communication/chat_screen.dart';
import '../communication/voice_call_screen.dart';
import '../receiver/donor_matching_screen.dart';

class RequestTrackingScreen extends StatefulWidget {
  final String requestId;
  const RequestTrackingScreen({super.key, required this.requestId});
  @override
  State<RequestTrackingScreen> createState() => _RequestTrackingScreenState();
}

class _RequestTrackingScreenState extends State<RequestTrackingScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _subscription;
  Timer? _timer;
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;
  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        if (_subscription == null && !_busy) _load();
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  void _attachOwnerStream() {
    if (_subscription != null) return;
    _subscription = FirebaseFirestore.instance
        .doc('blood_requests/${widget.requestId}')
        .snapshots()
        .listen(
          (doc) {
            if (!mounted) return;
            setState(() {
              _data =
                  doc.exists
                      ? {...doc.data()!, 'canViewPrivate': true}
                      : null;
              _error = doc.exists ? null : 'This request was removed.';
            });
          },
          onError: (Object e) {
            if (mounted) {
              setState(() {
                _data = null;
                _error =
                    'Access changed or connection unavailable. Refresh to continue.';
              });
            }
          },
        );
  }

  Future<void> _load() async {
    try {
      final data = await WorkflowService.request(widget.requestId);
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = null;
      });
      if (data['canViewPrivate'] == true) {
        _attachOwnerStream();
      }
    } on NetworkException catch (e) {
      if (_uid != null) {
        try {
          final doc =
              await FirebaseFirestore.instance
                  .doc('blood_requests/${widget.requestId}')
                  .get();
          if (doc.exists && doc.data()?['requesterId'] == _uid && mounted) {
            setState(() {
              _data = {...doc.data()!, 'canViewPrivate': true};
              _error = null;
            });
            _attachOwnerStream();
            return;
          }
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _data = null;
          _error = AppFeedback.message(e);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _data = null;
          _error = AppFeedback.message(e);
        });
      }
    }
  }

  Future<void> _action(
    String name,
    Map<String, dynamic> data,
    String prompt,
  ) async {
    final yes = await showDialog<bool>(
      context: context,
      builder:
          (c) => AlertDialog(
            title: Text(prompt),
            content: Text(AppLocalizations.of(context).confirmActionPrompt),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(AppLocalizations.of(context).back),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(AppLocalizations.of(context).confirm),
              ),
            ],
          ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await WorkflowService.call(name, {
        'requestId': widget.requestId,
        ...data,
      });
      await _subscription?.cancel();
      _subscription = null;
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(AppFeedback.message(e))));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  String _formatStatus(BuildContext context, String raw) => switch (raw) {
    'accepted' => dashboardText(context, 'Accepted', 'قبول شدہ'),
    'agreed' => dashboardText(context, 'Agreed', 'متفق'),
    'awaiting_confirmation' => dashboardText(
      context,
      'Awaiting confirmation',
      'تصدیق کا انتظار',
    ),
    'completed' || 'fulfilled' => dashboardText(context, 'Fulfilled', 'مکمل'),
    'partially_fulfilled' => dashboardText(
      context,
      'Partially fulfilled',
      'جزوی طور پر مکمل',
    ),
    'cancelled' => dashboardText(context, 'Cancelled', 'منسوخ'),
    'expired' => dashboardText(context, 'Expired', 'مدت ختم'),
    'withdrawn' => dashboardText(context, 'Withdrawn', 'واپس لی گئی'),
    _ => dashboardText(context, 'Open request', 'کھلی درخواست'),
  };

  String _formatTimelineAction(BuildContext context, String action) =>
      switch (action) {
        'created' => dashboardText(context, 'Request created', 'درخواست بنائی گئی'),
        'accepted' => dashboardText(context, 'Donor committed', 'عطیہ دہندہ نے قبول کیا'),
        'agree' => dashboardText(context, 'Donor agreed to donate', 'عطیہ کی رضامندی'),
        'ready' => dashboardText(context, 'Donation confirmation requested', 'تصدیق کی درخواست'),
        'confirmed' || 'completed' => dashboardText(context, 'Donation confirmed', 'عطیہ کی تصدیق ہوگئی'),
        'declined' || 'decline' => dashboardText(context, 'Invitation declined', 'دعوت مسترد'),
        'withdrawn' || 'withdraw' => dashboardText(context, 'Donor withdrew', 'عطیہ دہندہ دستبردار ہوا'),
        'released' || 'release' => dashboardText(context, 'Unit released for matching', 'یونٹ دوبارہ کھولا گیا'),
        'cancelled' => dashboardText(context, 'Request cancelled', 'درخواست منسوخ'),
        _ => action.replaceAll('_', ' '),
      };

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context);
    final d = _data,
        owner =
            d?['requesterId'] == _uid ||
            context.watch<AuthController>().isAdmin;
    final deadline = d?['requiredBy'] as Timestamp?;
    final expired =
        deadline != null && deadline.toDate().isBefore(DateTime.now());
    final open =
        d != null &&
        ['pending', 'accepted', 'partially_fulfilled'].contains(d['status']) &&
        !expired;
    final commitments = Map<String, dynamic>.from(
      d?['commitments'] as Map? ?? {},
    );
    if (commitments.isEmpty && d?['acceptedDonorId'] != null) {
      commitments[d!['acceptedDonorId']] = {
        'name': 'Assigned donor',
        'status': 'accepted',
      };
    }
    final mine = commitments[_uid] as Map?;
    final assigned = [
      'accepted',
      'agreed',
      'awaiting_confirmation',
    ].contains(mine?['status']);
    final agreementPending = mine?['status'] == 'accepted';
    final canViewHospitalAddress =
        owner ||
        d?['canViewPrivate'] == true ||
        (d?.containsKey('hospitalAddress') ?? false);
    final hospitalName = (d?['hospitalName'] ?? '').toString().trim();
    final hospitalAddress = (d?['hospitalAddress'] ?? '').toString().trim();
    final rawStatus =
        d == null
            ? 'pending'
            : (expired && openStatuses(d['status'])
                ? 'expired'
                : (d['status'] ?? 'pending').toString());
    final requestedQty = ((d?['quantity'] ?? 1) as num).toInt().clamp(1, 999);
    final donatedQty = ((d?['donatedUnits'] ?? 0) as num).toInt().clamp(0, 999);
    final remainingQty =
        ((d?['remainingUnits'] ?? (requestedQty - donatedQty)) as num)
            .toInt()
            .clamp(0, 999);

    return Scaffold(
      appBar: AppBar(
        title: Text(l.requestTracking),
        actions: [
          IconButton(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: l.refresh,
          ),
        ],
      ),
      body:
          _error != null
              ? PremiumErrorState(onRetry: _load, message: _error)
              : d == null
              ? Padding(
                padding: dashboardInsets(context),
                child: const PremiumLoading(rows: 3),
              )
              : ListView(
                padding: dashboardInsets(context),
                children: [
                  DashboardPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            BloodTypeBadge(
                              bloodGroup: '${d['bloodGroup'] ?? '—'}',
                              fontSize: 15,
                            ),
                            if (d['urgency'] != null)
                              UrgencyBadge(urgency: '${d['urgency']}'),
                            StatusBadge(
                              status:
                                  ['fulfilled', 'completed'].contains(rawStatus)
                                      ? BadgeStatus.verified
                                      : ['cancelled', 'expired'].contains(rawStatus)
                                      ? BadgeStatus.rejected
                                      : BadgeStatus.pending,
                              customLabel: _formatStatus(context, rawStatus),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          hospitalName.isEmpty
                              ? dashboardText(
                                context,
                                'Hospital not specified',
                                'ہسپتال کی تفصیل درج نہیں',
                              )
                              : hospitalName,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            AppSpacing.radiusFull,
                          ),
                          child: LinearProgressIndicator(
                            value: (donatedQty / requestedQty).clamp(0.0, 1.0),
                            minHeight: 8,
                            backgroundColor: c.surfaceContainerHighest,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              donatedQty >= requestedQty
                                  ? AppColors.adaptiveSuccess(context)
                                  : c.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 16,
                          runSpacing: 4,
                          children: [
                            Text(
                              dashboardText(
                                context,
                                'Requested: $requestedQty • Donated: $donatedQty • Remaining: $remainingQty',
                                'مطلوبہ: $requestedQty • موصول: $donatedQty • باقی: $remainingQty',
                              ),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: c.onSurfaceVariant),
                            ),
                            if (deadline != null)
                              Text(
                                '${dashboardText(context, 'Required by', 'درکار وقت')}: ${DateFormat('d MMM yyyy, h:mm a').format(deadline.toDate().toLocal())}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: c.onSurfaceVariant),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  if (owner)
                    StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream:
                          FirebaseFirestore.instance
                              .collection(
                                'blood_requests/${widget.requestId}/invites',
                              )
                              .snapshots(),
                      builder: (context, invites) {
                        if (!invites.hasData || invites.data!.docs.isEmpty) {
                          return const SizedBox.shrink();
                        }
                        return DashboardPanel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dashboardText(
                                  context,
                                  'Donor invitations',
                                  'عطیہ دہندگان کی دعوتیں',
                                ),
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 8),
                              ...invites.data!.docs.map((invite) {
                                final inviteData = invite.data();
                                final status =
                                    inviteData['status']?.toString();
                                final donorName =
                                    (inviteData['donorName'] ??
                                            inviteData['name'] ??
                                            dashboardText(
                                              context,
                                              'Invited donor',
                                              'مدعو عطیہ دہندہ',
                                            ))
                                        .toString();
                                final label =
                                    status == 'confirmed'
                                        ? l.confirmedStatus
                                        : status == 'declined'
                                        ? l.declinedStatus
                                        : l.invitedStatus;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 6),
                                  child: Row(
                                    children: [
                                      Expanded(child: Text(donorName)),
                                      StatusBadge(
                                        status:
                                            status == 'confirmed'
                                                ? BadgeStatus.verified
                                                : status == 'declined'
                                                ? BadgeStatus.rejected
                                                : BadgeStatus.pending,
                                        customLabel: label,
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        );
                      },
                    ),

                  if (!canViewHospitalAddress)
                    DashboardPanel(
                      tint: c.primaryContainer.withValues(alpha: 0.25),
                      child: Row(
                        children: [
                          Icon(Icons.lock_outline_rounded, color: c.primary),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              dashboardText(
                                context,
                                'Patient details and the meeting location are shared after you accept. Each commitment represents one unit.',
                                'قبول کرنے کے بعد مریض کی تفصیل اور ہسپتال کا پتہ ظاہر ہوگا۔ ہر ذمہ داری ایک یونٹ کے لیے ہے۔',
                              ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),

                  if (canViewHospitalAddress)
                    DashboardPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.location_on_outlined,
                                color: c.primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  hospitalAddress.isEmpty
                                      ? dashboardText(
                                        context,
                                        'Address not provided',
                                        'پتہ درج نہیں',
                                      )
                                      : hospitalAddress,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ),
                            ],
                          ),
                          if (d['canViewPrivate'] == true) ...[
                            if ((d['patientName'] ?? '').toString().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  '${dashboardText(context, 'Patient', 'مریض')}: ${d['patientName']}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            if ((d['reason'] ?? '').toString().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '${dashboardText(context, 'Notes', 'نوٹس')}: ${d['reason']}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            if (d['latitude'] != null &&
                                d['longitude'] != null) ...[
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  try {
                                    if (!await launchUrl(
                                      Uri.parse(
                                        'https://www.openstreetmap.org/directions?to=${d['latitude']}%2C${d['longitude']}',
                                      ),
                                      mode: LaunchMode.externalApplication,
                                    )) {
                                      throw StateError('Maps unavailable.');
                                    }
                                  } catch (e) {
                                    if (context.mounted) {
                                      AppFeedback.error(context, e);
                                    }
                                  }
                                },
                                icon: const Icon(Icons.directions_outlined),
                                label: Text(l.directionsMeetingPoint),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),

                  if (!owner && assigned && mine?['status'] != 'withdrawn')
                    DashboardPanel(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          OutlinedButton.icon(
                            onPressed:
                                () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder:
                                        (_) => VoiceCallScreen(
                                          requestId: widget.requestId,
                                          calleeId: d['requesterId'] as String,
                                        ),
                                  ),
                                ),
                            icon: const Icon(Icons.phone_in_talk_outlined),
                            label: Text(l.callInApp),
                          ),
                          FilledButton.tonalIcon(
                            onPressed:
                                () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder:
                                        (_) => ChatScreen(
                                          conversationId:
                                              '${widget.requestId}_${FirebaseAuth.instance.currentUser?.uid}',
                                          title:
                                              d['requesterName']?.toString() ??
                                              'Private chat',
                                        ),
                                  ),
                                ),
                            icon: const Icon(Icons.chat_bubble_outline),
                            label: Text(l.chat),
                          ),
                        ],
                      ),
                    ),

                  if (!owner &&
                      assigned &&
                      canViewHospitalAddress &&
                      open &&
                      [
                        'agreed',
                        'awaiting_confirmation',
                      ].contains(mine?['status']))
                    LiveLocationCard(
                      requestId: widget.requestId,
                      requesterId: d['requesterId'] as String,
                      donorId: _uid!,
                      donorName: 'You',
                      travelStatus:
                          (mine?['travelStatus'] ?? 'none').toString(),
                      isDonor: true,
                      onChanged: _load,
                    ),

                  if (open &&
                      !owner &&
                      !assigned &&
                      mine?['status'] != 'completed')
                    DashboardPanel(
                      child: FutureBuilder<
                        DocumentSnapshot<Map<String, dynamic>>
                      >(
                        future:
                            FirebaseFirestore.instance
                                .doc(
                                  'blood_requests/${widget.requestId}/invites/${_uid ?? ''}',
                                )
                                .get(),
                        builder: (context, invite) {
                          final status =
                              invite.data?.data()?['status']?.toString();
                          if (status == 'invited') {
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                FilledButton(
                                  onPressed:
                                      _busy
                                          ? null
                                          : () => _action(
                                            'acceptDonation',
                                            {},
                                            'Confirm donation invitation?',
                                          ),
                                  child: Text(l.acceptRespond),
                                ),
                                OutlinedButton(
                                  onPressed:
                                      _busy
                                          ? null
                                          : () => _action(
                                            'declineRequest',
                                            {},
                                            'Decline donation invitation?',
                                          ),
                                  child: Text(l.donorDidNotAgree),
                                ),
                              ],
                            );
                          }
                          return SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed:
                                  _busy
                                      ? null
                                      : () => _action(
                                        'acceptDonation',
                                        {},
                                        'Commit to donating one unit?',
                                      ),
                              child: Text(l.acceptRespond),
                            ),
                          );
                        },
                      ),
                    ),

                  if (agreementPending && !owner)
                    DashboardPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FilledButton(
                            onPressed:
                                _busy
                                    ? null
                                    : () => _action(
                                      'updateAssignment',
                                      {'action': 'agree'},
                                      l.agreementPrompt,
                                    ),
                            child: Text(l.donorAgreed),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton(
                            onPressed:
                                _busy
                                    ? null
                                    : () => _action(
                                      'updateAssignment',
                                      {'action': 'decline'},
                                      l.agreementPrompt,
                                    ),
                            child: Text(l.donorDidNotAgree),
                          ),
                        ],
                      ),
                    ),

                  if (mine?['status'] == 'agreed' && !owner)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        l.donationAgreementPending,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                    ),

                  if (assigned)
                    DashboardPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (open && mine?['status'] == 'agreed') ...[
                            FilledButton(
                              onPressed:
                                  _busy
                                      ? null
                                      : () => _action(
                                        'updateAssignment',
                                        {'action': 'ready'},
                                        'Ask requester to confirm your donation?',
                                      ),
                              child: Text(l.donatedRequestConfirmation),
                            ),
                            const SizedBox(height: 10),
                          ],
                          OutlinedButton(
                            onPressed:
                                _busy
                                    ? null
                                    : () => _action('updateAssignment', {
                                      'action': 'withdraw',
                                    }, 'Withdraw from this assignment?'),
                            child: Text(l.withdraw),
                          ),
                        ],
                      ),
                    ),

                  if (owner) ...[
                    DashboardHeading(
                      dashboardText(
                        context,
                        'Donor commitments',
                        'عطیہ دہندگان کی ذمہ داریاں',
                      ),
                    ),
                    if (commitments.isEmpty)
                      DashboardPanel(child: Text(l.noDonorsResponded)),
                    ...commitments.entries.map((e) {
                      final commitment = e.value as Map;
                      final status = '${commitment['status'] ?? 'accepted'}';
                      return DashboardPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${commitment['name'] ?? 'Donor'}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                StatusBadge(
                                  status:
                                      status == 'completed'
                                          ? BadgeStatus.verified
                                          : status == 'withdrawn'
                                          ? BadgeStatus.rejected
                                          : BadgeStatus.pending,
                                  customLabel: _formatStatus(context, status),
                                ),
                              ],
                            ),
                            if (open &&
                                [
                                  'agreed',
                                  'awaiting_confirmation',
                                ].contains(status)) ...[
                              const SizedBox(height: 10),
                              LiveLocationCard(
                                requestId: widget.requestId,
                                requesterId: d['requesterId'] as String,
                                donorId: e.key,
                                donorName:
                                    (commitment['name'] ?? 'Donor').toString(),
                                travelStatus:
                                    (commitment['travelStatus'] ?? 'none')
                                        .toString(),
                                isDonor: false,
                              ),
                            ],
                            if ([
                              'accepted',
                              'agreed',
                              'awaiting_confirmation',
                            ].contains(status)) ...[
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed:
                                        () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder:
                                                (_) => VoiceCallScreen(
                                                  requestId: widget.requestId,
                                                  calleeId: e.key,
                                                ),
                                          ),
                                        ),
                                    icon: const Icon(
                                      Icons.phone_in_talk_outlined,
                                      size: 18,
                                    ),
                                    label: Text(l.callInApp),
                                  ),
                                  FilledButton.tonalIcon(
                                    onPressed:
                                        () => Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder:
                                                (_) => ChatScreen(
                                                  conversationId:
                                                      '${widget.requestId}_${e.key}',
                                                  title:
                                                      commitment['name']
                                                          ?.toString() ??
                                                      'Private chat',
                                                ),
                                          ),
                                        ),
                                    icon: const Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      size: 18,
                                    ),
                                    label: Text(l.chat),
                                  ),
                                  if (open)
                                    FilledButton(
                                      onPressed:
                                          _busy
                                              ? null
                                              : () => _action(
                                                'confirmDonation',
                                                {'donorId': e.key},
                                                'Confirm that you received one unit of blood?',
                                              ),
                                      child: Text(l.bloodReceived),
                                    ),
                                  TextButton(
                                    onPressed:
                                        _busy
                                            ? null
                                            : () => _action(
                                              'updateAssignment',
                                              {
                                                'donorId': e.key,
                                                'action': 'release',
                                              },
                                              'Release donor and reopen this unit?',
                                            ),
                                    child: Text(l.releaseReassign),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                    if (open) ...[
                      OutlinedButton.icon(
                        onPressed:
                            () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder:
                                    (_) => DonorMatchingScreen(
                                      requestId: widget.requestId,
                                      initialBloodGroup: d['bloodGroup'],
                                    ),
                              ),
                            ),
                        icon: const Icon(Icons.person_search_outlined),
                        label: Text(l.findAdditionalDonors),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed:
                            _busy
                                ? null
                                : () => _action(
                                  'closeRequest',
                                  {},
                                  'Cancel the remaining request?',
                                ),
                        child: Text(
                          l.cancelRequest,
                          style: TextStyle(color: c.error),
                        ),
                      ),
                    ],
                    if (d['sosId'] != null && open) ...[
                      const SizedBox(height: 8),
                      FilledButton(
                        onPressed:
                            _busy
                                ? null
                                : () => _action('resolveSos', {
                                  'sosId': d['sosId'],
                                }, 'Resolve this SOS?'),
                        child: Text(l.resolveSos),
                      ),
                    ],
                  ],

                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(),
                    ),

                  if (d['canViewPrivate'] == true) ...[
                    DashboardHeading(
                      dashboardText(context, 'Timeline', 'ٹائم لائن'),
                    ),
                    StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream:
                          FirebaseFirestore.instance
                              .collection(
                                'blood_requests/${widget.requestId}/events',
                              )
                              .orderBy('createdAt')
                              .snapshots(),
                      builder: (context, s) {
                        if (s.hasError) {
                          return DashboardPanel(
                            child: Text(l.timelineUnavailable),
                          );
                        }
                        final docs = s.data?.docs ?? [];
                        if (docs.isEmpty) {
                          return DashboardPanel(
                            child: Text(
                              dashboardText(
                                context,
                                'No activity events yet.',
                                'ابھی کوئی سرگرمی ریکارڈ نہیں۔',
                              ),
                            ),
                          );
                        }
                        return DashboardPanel(
                          child: Column(
                            children: [
                              for (int i = 0; i < docs.length; i++) ...[
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      margin: const EdgeInsets.only(top: 5),
                                      decoration: BoxDecoration(
                                        color: c.primary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _formatTimelineAction(
                                              context,
                                              '${docs[i].data()['action'] ?? ''}',
                                            ),
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodyMedium?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (docs[i].data()['createdAt']
                                              is Timestamp)
                                            Text(
                                              DateFormat('d MMM yyyy, h:mm a')
                                                  .format(
                                                    (docs[i]
                                                            .data()['createdAt']
                                                        as Timestamp)
                                                        .toDate()
                                                        .toLocal(),
                                                  ),
                                              style: Theme.of(
                                                context,
                                              ).textTheme.bodySmall?.copyWith(
                                                color: c.onSurfaceVariant,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                if (i < docs.length - 1)
                                  const Divider(height: 18),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  ReportMisuseButton(targetRequestId: widget.requestId),
                ],
              ),
    );
  }

  bool openStatuses(dynamic status) =>
      ['pending', 'accepted', 'partially_fulfilled'].contains(status);
}
