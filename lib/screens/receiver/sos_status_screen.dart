import 'dart:async';
import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../services/workflow_service.dart';
import '../../utils/feedback.dart';
import '../../utils/app_animations.dart';
import '../../utils/phone_launcher.dart';
import '../../widgets/dashboard_components.dart';
import '../requests/request_tracking_screen.dart';

/// Receiver-owned SOS status view. It uses the existing authorized callables
/// and linked request instead of introducing a second SOS data model.
class SosStatusScreen extends StatefulWidget {
  final String sosId;
  final String requestId;
  const SosStatusScreen({
    super.key,
    required this.sosId,
    required this.requestId,
  });

  @override
  State<SosStatusScreen> createState() => _SosStatusScreenState();
}

class _SosStatusScreenState extends State<SosStatusScreen> {
  late Future<_SosSnapshot> _future;
  Timer? _refreshTimer;
  bool _isTerminal = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && !_isTerminal) setState(() => _future = _load());
    });
  }

  Future<_SosSnapshot> _load() async {
    final sos = await WorkflowService.call('getSos', {'sosId': widget.sosId});
    final request = await WorkflowService.request(widget.requestId);
    final requestStatus = '${request['status'] ?? 'unknown'}';
    _isTerminal =
        sos['isResolved'] == true ||
        {'resolved', 'cancelled'}.contains(sos['status']) ||
        {'cancelled', 'expired', 'fulfilled'}.contains(requestStatus);
    if (_isTerminal) _refreshTimer?.cancel();
    return _SosSnapshot(sos: sos, request: request);
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _cancel() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: Text(
              dashboardText(
                context,
                'Resolve this SOS?',
                'یہ ایس او ایس حل کریں؟',
              ),
            ),
            content: Text(
              dashboardText(
                context,
                'Donors will no longer be able to respond to this alert.',
                'عطیہ دہندگان اس الرٹ کا جواب نہیں دے سکیں گے۔',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: Text(
                  dashboardText(context, 'Keep active', 'فعال رکھیں'),
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: Text(dashboardText(context, 'Resolve', 'حل کریں')),
              ),
            ],
          ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await WorkflowService.call('resolveSos', {
        'sosId': widget.sosId,
        'cancel': true,
      });
      if (mounted) {
        _isTerminal = true;
        _refreshTimer?.cancel();
        setState(() => _future = _load());
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(AppFeedback.message(e))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.sosAlert)),
      body: FutureBuilder<_SosSnapshot>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return _message(
              snapshot.hasError
                  ? AppFeedback.message(snapshot.error!)
                  : dashboardText(
                    context,
                    'SOS details are unavailable.',
                    'ایس او ایس کی تفصیل دستیاب نہیں۔',
                  ),
              l.retry,
              () => setState(() => _future = _load()),
            );
          }
          final value = snapshot.data!;
          final sosStatus = '${value.sos['status'] ?? 'unknown'}';
          final requestStatus = '${value.request['status'] ?? 'unknown'}';
          final closed =
              value.sos['isResolved'] == true ||
              {'resolved', 'cancelled'}.contains(sosStatus) ||
              {'cancelled', 'expired', 'fulfilled'}.contains(requestStatus);
          final commitments =
              (value.request['commitments'] as Map?) ?? const {};
          final active =
              commitments.entries.where((entry) {
                final status = (entry.value as Map?)?['status'];
                return {
                  'accepted',
                  'agreed',
                  'awaiting_confirmation',
                  'completed',
                }.contains(status);
              }).toList();
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              FadeInAnimation(
                child: _statusCard(
                  dashboardText(context, 'SOS status', 'ایس او ایس کی حالت'),
                  sosStatus,
                  value.sos['isResolved'] == true,
                ),
              ),
              FadeInAnimation(
                delay: const Duration(milliseconds: 100),
                child: _statusCard(
                  dashboardText(context, 'Linked request', 'منسلک درخواست'),
                  requestStatus,
                  requestStatus == 'fulfilled',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                dashboardText(
                  context,
                  'Emergency response timeline',
                  'ہنگامی جواب کی پیش رفت',
                ),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.emergency),
                title: Text(
                  dashboardText(context, 'Alert created', 'الرٹ بنایا گیا'),
                ),
                subtitle: Text(sosStatus),
              ),
              ListTile(
                leading: const Icon(Icons.people_alt_outlined),
                title: Text(
                  dashboardText(
                    context,
                    'Donors notified',
                    'اطلاع دیے گئے عطیہ دہندگان',
                  ),
                ),
                subtitle: Text('${value.sos['notifiedCount'] ?? 0}'),
              ),
              if (value.sos['searchSteps'] is List)
                for (final step in value.sos['searchSteps'] as List)
                  if (step is Map)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.radar),
                      title: Text(
                        dashboardText(
                          context,
                          'Searching donors (${step['radiusKm']} km)',
                          'عطیہ دہندگان تلاش: ${step['radiusKm']} کلومیٹر',
                        ),
                      ),
                      subtitle: Text(
                        dashboardText(
                          context,
                          '${step['donorCount'] ?? 0} matching donor(s)',
                          '${step['donorCount'] ?? 0} موزوں عطیہ دہندگان',
                        ),
                      ),
                    ),
              ListTile(
                leading: const Icon(Icons.call_outlined),
                title: Text(
                  dashboardText(context, 'Calls attempted', 'کال کی کوششیں'),
                ),
                subtitle: Text('${value.sos['calledCount'] ?? 0}'),
              ),
              ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: Text(dashboardText(context, 'Accepted', 'قبول کیا')),
                subtitle: Text(
                  '${value.sos['acceptedCount'] ?? active.length}',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.bloodtype),
                title: Text(
                  dashboardText(
                    context,
                    'Fulfillment progress',
                    'درخواست کی تکمیل',
                  ),
                ),
                subtitle: Text(
                  '${value.request['donatedUnits'] ?? 0} of ${value.request['quantity'] ?? 1} unit(s) confirmed',
                ),
              ),
              if (active.isEmpty && !closed)
                Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      dashboardText(
                        context,
                        'No eligible donor has responded yet. The SOS remains active.',
                        'ابھی تک کسی اہل عطیہ دہندہ نے جواب نہیں دیا۔ ایس او ایس فعال ہے۔',
                      ),
                    ),
                  ),
                ),
              if (value.sos['acceptedDonors'] is List)
                for (final donor in value.sos['acceptedDonors'] as List)
                  if (donor is Map)
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.volunteer_activism),
                        title: Text(
                          '${donor['firstName'] ?? 'Donor'} • ${donor['bloodGroup'] ?? ''}',
                        ),
                        subtitle:
                            donor['phoneNumber'] is String
                                ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(donor['phoneNumber'] as String),
                                    TextButton.icon(
                                      onPressed:
                                          () => launchPhoneNumber(
                                            context,
                                            donor['phoneNumber'] as String,
                                          ),
                                      icon: const Icon(Icons.call_outlined),
                                      label: Text(
                                        dashboardText(
                                          context,
                                          'Call accepted donor',
                                          'قبول کرنے والے عطیہ دہندہ کو کال کریں',
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                                : null,
                      ),
                    ),
              if (closed)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'This SOS is ${value.sos['isResolved'] == true ? 'resolved' : requestStatus}.',
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed:
                    () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder:
                            (_) => RequestTrackingScreen(
                              requestId: widget.requestId,
                            ),
                      ),
                    ),
                icon: const Icon(Icons.timeline),
                label: const Text('Open linked request'),
              ),
              if (!closed)
                FilledButton.icon(
                  onPressed: _busy ? null : _cancel,
                  icon: const Icon(Icons.cancel_outlined),
                  label: Text(
                    _busy
                        ? dashboardText(context, 'Resolving…', 'حل ہو رہا ہے…')
                        : dashboardText(
                          context,
                          'Cancel / Resolve SOS',
                          'ایس او ایس منسوخ یا حل کریں',
                        ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _statusCard(String title, String status, bool complete) => Card(
    child: ListTile(
      leading: Icon(complete ? Icons.check_circle : Icons.pending_actions),
      title: Text(title),
      subtitle: Text(status),
    ),
  );

  Widget _message(String message, String retry, VoidCallback onRetry) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(message, textAlign: TextAlign.center),
        ),
        TextButton(onPressed: onRetry, child: Text(retry)),
      ],
    ),
  );
}

class _SosSnapshot {
  final Map<String, dynamic> sos;
  final Map<String, dynamic> request;
  const _SosSnapshot({required this.sos, required this.request});
}
