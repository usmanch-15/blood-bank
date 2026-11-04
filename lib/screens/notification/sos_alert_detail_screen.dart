import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/workflow_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../requests/request_tracking_screen.dart';

class SosAlertDetailScreen extends StatefulWidget {
  final String sosId;
  const SosAlertDetailScreen({super.key, required this.sosId});

  @override
  State<SosAlertDetailScreen> createState() => _SosAlertDetailScreenState();
}

class _SosAlertDetailScreenState extends State<SosAlertDetailScreen> {
  late Future<Map<String, dynamic>> _sos;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _sos = WorkflowService.call('getSos', {'sosId': widget.sosId});
  }

  @override
  void didUpdateWidget(covariant SosAlertDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sosId != widget.sosId) _reload();
  }

  Future<void> _respond(bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await WorkflowService.call(
        accept ? 'acceptSosAlert' : 'declineSosAlert',
        {'sosId': widget.sosId},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              dashboardText(
                context,
                accept ? 'Your response was sent.' : 'You declined this alert.',
                accept
                    ? 'آپ کا جواب بھیج دیا گیا ہے۔'
                    : 'آپ نے یہ الرٹ مسترد کر دیا۔',
              ),
            ),
          ),
        );
        setState(_reload);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              dashboardText(
                context,
                AppFeedback.message(error),
                'جواب نہیں بھیجا جا سکا۔ انٹرنیٹ دیکھ کر دوبارہ کوشش کریں۔',
              ),
            ),
            action: SnackBarAction(
              label: dashboardText(context, 'Retry', 'دوبارہ کوشش کریں'),
              onPressed: () => _respond(accept),
            ),
          ),
        );
        setState(_reload);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.sosAlert),
        actions: [
          IconButton(
            onPressed: () => setState(_reload),
            icon: const Icon(Icons.refresh),
            tooltip: dashboardText(context, 'Refresh', 'تازہ کریں'),
          ),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _sos,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || !snapshot.hasData) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dashboardText(
                      context,
                      snapshot.hasError
                          ? AppFeedback.message(snapshot.error!)
                          : 'Unable to load this SOS alert.',
                      'ایس او ایس الرٹ لوڈ نہیں ہو سکا۔',
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(_reload),
                    child: Text(
                      dashboardText(context, 'Retry', 'دوبارہ کوشش کریں'),
                    ),
                  ),
                ],
              ),
            );
          }

          final sos = snapshot.data!;
          final acceptedByMe = sos['acceptedByMe'] == true;
          final declinedByMe = sos['declinedByMe'] == true;
          final closed = sos['isResolved'] == true;
          final canRespond =
              sos['canRespond'] == true &&
              !declinedByMe &&
              !acceptedByMe &&
              !closed;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                color: Theme.of(context).colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dashboardText(
                          context,
                          'Emergency blood request',
                          'خون کی ہنگامی درخواست',
                        ),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '${sos['bloodGroup'] ?? '—'} • ${sos['urgency'] ?? 'urgent'}',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        dashboardText(
                          context,
                          '${sos['quantity'] ?? 1} unit(s) needed',
                          '${sos['quantity'] ?? 1} یونٹ درکار',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.local_hospital_outlined),
                  title: Text(
                    sos['hospitalName']?.toString().isNotEmpty == true
                        ? sos['hospitalName'].toString()
                        : dashboardText(
                          context,
                          'Meeting point',
                          'ملاقات کی جگہ',
                        ),
                  ),
                  subtitle: Text(
                    sos['hospitalAddress']?.toString() ??
                        dashboardText(
                          context,
                          'Area not provided',
                          'علاقہ درج نہیں',
                        ),
                  ),
                ),
              ),
              if (acceptedByMe)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.check_circle_outline),
                    title: Text(
                      dashboardText(
                        context,
                        'You accepted this SOS.',
                        'آپ نے یہ ایس او ایس قبول کر لیا ہے۔',
                      ),
                    ),
                    subtitle: Text(
                      dashboardText(
                        context,
                        'The requester has been notified. Open request details to coordinate.',
                        'درخواست کرنے والے کو اطلاع دے دی گئی ہے۔ رابطے کے لیے درخواست کی تفصیل کھولیں۔',
                      ),
                    ),
                  ),
                )
              else if (declinedByMe)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.do_not_disturb_on_outlined),
                    title: Text(
                      dashboardText(
                        context,
                        'You declined this SOS.',
                        'آپ نے یہ ایس او ایس مسترد کر دیا۔',
                      ),
                    ),
                  ),
                )
              else if (closed)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.check_circle_outline),
                    title: Text(
                      dashboardText(
                        context,
                        'This SOS is closed.',
                        'یہ ایس او ایس بند ہو چکا ہے۔',
                      ),
                    ),
                  ),
                ),
              if (canRespond) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : () => _respond(true),
                  icon: const Icon(Icons.check),
                  label: Text(
                    dashboardText(
                      context,
                      'Accept SOS',
                      'ایس او ایس قبول کریں',
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _respond(false),
                  icon: const Icon(Icons.close),
                  label: Text(dashboardText(context, 'Decline', 'مسترد کریں')),
                ),
                if (_busy)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: CircularProgressIndicator(),
                    ),
                  ),
              ],
              if (acceptedByMe && sos['requestId'] != null)
                OutlinedButton.icon(
                  onPressed:
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder:
                              (_) => RequestTrackingScreen(
                                requestId: sos['requestId'].toString(),
                              ),
                        ),
                      ),
                  icon: const Icon(Icons.timeline),
                  label: Text(
                    dashboardText(
                      context,
                      'Open request details',
                      'درخواست کی تفصیل کھولیں',
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
