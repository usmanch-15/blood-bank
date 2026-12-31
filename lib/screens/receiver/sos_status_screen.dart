import 'dart:async';
import 'package:flutter/material.dart';
import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../services/workflow_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';
import '../../widgets/status_badge.dart';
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

  @override
  void initState() {
    super.initState();
    _future = _load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() => _future = _load());
    });
  }

  Future<_SosSnapshot> _load() async {
    final sos = await WorkflowService.call('getSos', {'sosId': widget.sosId});
    final request = await WorkflowService.request(widget.requestId);
    return _SosSnapshot(sos: sos, request: request);
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _cancel() async {
    try {
      await WorkflowService.call('resolveSos', {
        'sosId': widget.sosId,
        'cancel': true,
      });
      if (mounted) setState(() => _future = _load());
    } catch (e) {
      if (mounted) AppFeedback.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(l.sosAlert)),
      body: FutureBuilder<_SosSnapshot>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Padding(
              padding: dashboardInsets(context),
              child: const PremiumLoading(rows: 3),
            );
          }
          if (snapshot.hasError) {
            return PremiumErrorState(
              onRetry: () => setState(() => _future = _load()),
              message: dashboardText(
                context,
                'Unable to load SOS status.',
                'ایس او ایس کی صورتحال لوڈ نہیں ہو سکی۔',
              ),
            );
          }
          final value = snapshot.data!;
          final sosStatus = '${value.sos['status'] ?? 'unknown'}';
          final requestStatus = '${value.request['status'] ?? 'unknown'}';
          final closed =
              value.sos['isResolved'] == true ||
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
            padding: dashboardInsets(context),
            children: [
              _statusCard(
                context,
                dashboardText(context, 'SOS status', 'ایس او ایس صورتحال'),
                sosStatus,
                value.sos['isResolved'] == true,
              ),
              _statusCard(
                context,
                dashboardText(context, 'Linked request', 'منسلک درخواست'),
                requestStatus,
                requestStatus == 'fulfilled',
              ),
              DashboardHeading(
                dashboardText(
                  context,
                  'Emergency response timeline',
                  'ہنگامی ردعمل کی ٹائم لائن',
                ),
              ),
              DashboardPanel(
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.emergency_rounded, color: c.error),
                      title: Text(
                        dashboardText(
                          context,
                          'SOS submitted',
                          'ایس او ایس بھیج دیا گیا',
                        ),
                      ),
                      subtitle: Text(sosStatus),
                    ),
                    const Divider(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.people_alt_outlined,
                        color: c.primary,
                      ),
                      title: Text(
                        dashboardText(
                          context,
                          'Donor responses',
                          'عطیہ دہندگان کے جوابات',
                        ),
                      ),
                      subtitle: Text(
                        dashboardText(
                          context,
                          '${active.length} active donor response(s)',
                          '${active.length} فعال جواب',
                        ),
                      ),
                    ),
                    const Divider(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.bloodtype_outlined,
                        color: c.primary,
                      ),
                      title: Text(
                        dashboardText(
                          context,
                          'Fulfillment progress',
                          'تکمیل کی پیشرفت',
                        ),
                      ),
                      subtitle: Text(
                        dashboardText(
                          context,
                          '${value.request['donatedUnits'] ?? 0} of ${value.request['quantity'] ?? 1} unit(s) confirmed',
                          '${value.request['quantity'] ?? 1} میں سے ${value.request['donatedUnits'] ?? 0} یونٹ تصدیق شدہ',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (active.isEmpty && !closed)
                DashboardPanel(
                  tint: c.primaryContainer.withValues(alpha: 0.28),
                  child: Text(
                    dashboardText(
                      context,
                      'No eligible donor has responded yet. The SOS remains active.',
                      'ابھی کسی اہل عطیہ دہندہ نے جواب نہیں دیا۔ ایس او ایس فعال ہے۔',
                    ),
                  ),
                ),
              if (closed)
                DashboardPanel(
                  child: Text(
                    dashboardText(
                      context,
                      'This SOS is ${value.sos['isResolved'] == true ? 'resolved' : requestStatus}.',
                      'یہ ایس او ایس ${value.sos['isResolved'] == true ? 'مکمل' : requestStatus} ہے۔',
                    ),
                  ),
                ),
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
                label: Text(
                  dashboardText(
                    context,
                    'Open linked request',
                    'منسلک درخواست کھولیں',
                  ),
                ),
              ),
              if (!closed) ...[
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: c.error,
                    foregroundColor: c.onError,
                  ),
                  onPressed: _cancel,
                  icon: const Icon(Icons.cancel_outlined),
                  label: Text(
                    dashboardText(
                      context,
                      'Cancel SOS',
                      'ایس او ایس منسوخ کریں',
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _statusCard(
    BuildContext context,
    String title,
    String status,
    bool complete,
  ) {
    final tone =
        complete
            ? AppColors.adaptiveSuccess(context)
            : AppColors.adaptiveWarning(context);
    return DashboardPanel(
      child: Row(
        children: [
          Icon(
            complete ? Icons.check_circle_rounded : Icons.pending_actions_rounded,
            color: tone,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          StatusBadge(
            status: complete ? BadgeStatus.verified : BadgeStatus.pending,
            customLabel: status,
          ),
        ],
      ),
    );
  }
}

class _SosSnapshot {
  final Map<String, dynamic> sos;
  final Map<String, dynamic> request;
  const _SosSnapshot({required this.sos, required this.request});
}
