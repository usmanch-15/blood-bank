import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../services/workflow_service.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';
import '../requests/request_tracking_screen.dart';

class SosAlertDetailScreen extends StatefulWidget {
  final String requestId;
  const SosAlertDetailScreen({super.key, required this.requestId});
  @override
  State<SosAlertDetailScreen> createState() => _SosAlertDetailScreenState();
}

class _SosAlertDetailScreenState extends State<SosAlertDetailScreen> {
  late Future<Map<String, dynamic>> _sos;
  @override
  void initState() {
    super.initState();
    _sos = WorkflowService.call('getSos', {'sosId': widget.requestId});
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: _sos,
    builder: (context, s) {
      if (s.hasData && s.data!['requestId'] != null) {
        return RequestTrackingScreen(requestId: s.data!['requestId']);
      }
      return Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context).sosAlert)),
        body:
            s.connectionState == ConnectionState.waiting
                ? Padding(
                  padding: dashboardInsets(context),
                  child: const PremiumLoading(rows: 3),
                )
                : PremiumErrorState(
                  message:
                      s.hasError
                          ? AppLocalizations.of(context).operationFailed
                          : dashboardText(
                            context,
                            'This older SOS requires administrator assistance.',
                            'اس پرانے SOS کے لیے ایڈمن کی مدد درکار ہے۔',
                          ),
                  onRetry:
                      () => setState(
                        () =>
                            _sos = WorkflowService.call('getSos', {
                              'sosId': widget.requestId,
                            }),
                      ),
                ),
      );
    },
  );
}
