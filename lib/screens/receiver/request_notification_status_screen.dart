import 'dart:async';
import 'package:flutter/material.dart';

import '../../constants/app_spacing.dart';
import '../../l10n/app_localizations.dart';
import '../../services/workflow_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/animated_count_chip.dart';
import '../../widgets/responsive_page_content.dart';
import '../maps/nearby_donors_map_screen.dart';
import 'sos_emergency_screen.dart';

class RequestNotificationStatusScreen extends StatefulWidget {
  final String requestId;
  final String bloodGroup;
  final int units;
  final int initialNotifiedCount;
  final int? initialRadiusKm;
  final String initialStatus;

  const RequestNotificationStatusScreen({
    super.key,
    required this.requestId,
    required this.bloodGroup,
    required this.units,
    required this.initialNotifiedCount,
    required this.initialRadiusKm,
    required this.initialStatus,
  });

  @override
  State<RequestNotificationStatusScreen> createState() =>
      _RequestNotificationStatusScreenState();
}

class _RequestNotificationStatusScreenState
    extends State<RequestNotificationStatusScreen> {
  static const _radiusSteps = [5, 10, 25, 50, 100];
  late int _notifiedCount = widget.initialNotifiedCount;
  late int _radiusKm = widget.initialRadiusKm ?? 5;
  late String _status = widget.initialStatus;
  int? _remaining;
  String? _error;
  bool _loading = false;
  bool _donorStatusesLoading = true;
  List<Map<String, dynamic>> _donors = [];
  String? _donorError;
  Timer? _timer;

  int? get _nextRadius {
    for (final radius in _radiusSteps) {
      if (radius > _radiusKm) return radius;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _loadDonorStatuses();
    _timer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _loadDonorStatuses(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadDonorStatuses() async {
    try {
      final result = await WorkflowService.call('getRequestDonorStatuses', {
        'requestId': widget.requestId,
      });
      if (!mounted) return;
      setState(() {
        _donors =
            (result['donors'] as List? ?? const [])
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList();
        _notifiedCount =
            (result['notifiedCount'] as num?)?.toInt() ?? _notifiedCount;
        _donorError = null;
        _donorStatusesLoading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _donorError = dashboardText(
            context,
            AppFeedback.message(error),
            AppLocalizations.of(context).operationFailed,
          );
          _donorStatusesLoading = false;
        });
      }
    }
  }

  Future<void> _notify({int? radiusKm}) async {
    if (_loading) return;
    await AppFeedback.confirmationHaptic();
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final selectedRadius = radiusKm ?? _radiusKm;
    try {
      final result = await WorkflowService.call('notifyRequest', {
        'requestId': widget.requestId,
        'radiusKm': selectedRadius,
      });
      if (!mounted) return;
      setState(() {
        _radiusKm = selectedRadius;
        _notifiedCount =
            (result['totalNotifiedCount'] as num?)?.toInt() ??
            (result['count'] as num?)?.toInt() ??
            _notifiedCount;
        _remaining = (result['remaining'] as num?)?.toInt();
        _status =
            _remaining != null && _remaining! > 0 ? 'pending' : 'complete';
      });
      await _loadDonorStatuses();
    } catch (error) {
      if (mounted) {
        setState(
          () =>
              _error = dashboardText(
                context,
                AppFeedback.message(error),
                AppLocalizations.of(context).operationFailed,
              ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openDonorMap() async {
    await AppFeedback.selectionHaptic();
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder:
            (_) => NearbyDonorsMapScreen(
              requestId: widget.requestId,
              bloodGroup: widget.bloodGroup,
              unitsNeeded: widget.units,
            ),
      ),
    );
  }

  String _statusLabel(BuildContext context, String status) => switch (status) {
    'accepted' => dashboardText(context, 'Accepted', 'قبول کیا'),
    'declined' => dashboardText(context, 'Declined', 'انکار کیا'),
    'no-response' => dashboardText(context, 'No response', 'جواب نہیں آیا'),
    _ => dashboardText(context, 'Notified', 'اطلاع دی گئی'),
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final acceptedCount =
        _donors.where((d) => d['status'] == 'accepted').length;
    final declinedCount =
        _donors.where((d) => d['status'] == 'declined').length;
    final empty =
        _notifiedCount == 0 &&
        !_loading &&
        _status != 'pending' &&
        _error == null;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          dashboardText(context, 'Request status', 'درخواست کی صورتحال'),
        ),
      ),
      body: ResponsivePageContent(
        maxWidth: 760,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            children: [
              Card(
                color: colors.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dashboardText(
                          context,
                          'Donors notified: $_notifiedCount',
                          'اطلاع دیے گئے عطیہ دہندگان: $_notifiedCount',
                        ),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        dashboardText(
                          context,
                          'Donor inboxes have been queued. Push delivery depends on each donor’s device and notification settings.',
                          'عطیہ دہندگان کے اِن باکس میں اطلاع بھیجی گئی ہے۔ پش نوٹیفکیشن ان کے فون اور اجازت کی ترتیبات پر منحصر ہے۔',
                        ),
                      ),
                      if (_loading) ...[
                        const SizedBox(height: 16),
                        const LinearProgressIndicator(),
                        const SizedBox(height: 8),
                        Text(
                          dashboardText(
                            context,
                            'Matching and notifications are still processing.',
                            'تلاش اور اطلاعات ابھی جاری ہیں۔',
                          ),
                        ),
                      ],
                      if (!_loading && _status == 'pending')
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            dashboardText(
                              context,
                              'Matching is pending. Continue to retry notification delivery.',
                              'تلاش زیرِ التوا ہے۔ اطلاع بھیجنے کے لیے دوبارہ کوشش کریں۔',
                            ),
                          ),
                        ),
                      if (_remaining != null && _remaining! > 0)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            dashboardText(
                              context,
                              '$_remaining more matched donors are waiting for notification.',
                              'مزید $_remaining موزوں عطیہ دہندگان کو اطلاع دینی باقی ہے۔',
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  AnimatedCountChip(
                    label: dashboardText(context, 'Notified', 'اطلاع دی گئی'),
                    count: _donors.length,
                  ),
                  AnimatedCountChip(
                    label: dashboardText(context, 'Accepted', 'قبول کیا'),
                    count: acceptedCount,
                  ),
                  AnimatedCountChip(
                    label: dashboardText(context, 'Declined', 'انکار کیا'),
                    count: declinedCount,
                  ),
                ],
              ),
              if (_donorError != null)
                Card(
                  color: colors.errorContainer,
                  child: ListTile(
                    title: Text(_donorError!),
                    trailing: TextButton(
                      onPressed: _loadDonorStatuses,
                      child: Text(
                        dashboardText(context, 'Retry', 'دوبارہ کوشش کریں'),
                      ),
                    ),
                  ),
                ),
              if (_donorStatusesLoading && _donors.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: CircularProgressIndicator()),
                ),
              if (!_donorStatusesLoading &&
                  _donors.isEmpty &&
                  _donorError == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    dashboardText(
                      context,
                      'No donor responses yet.',
                      'ابھی تک کسی عطیہ دہندہ کا جواب نہیں آیا۔',
                    ),
                  ),
                ),
              ..._donors.map((donor) {
                final status = '${donor['status'] ?? 'notified'}';
                final city = '${donor['city'] ?? ''}';
                return ListTile(
                  leading: const Icon(Icons.person_pin_circle_outlined),
                  title: Text(
                    '${donor['firstName'] ?? 'Donor'} • ${donor['bloodGroup'] ?? ''}',
                  ),
                  subtitle: Text(
                    '${city.isEmpty ? dashboardText(context, 'City not shared', 'شہر شیئر نہیں کیا گیا') : city}'
                    '${donor['distanceKm'] is num ? ' · ${donor['distanceKm']} km' : ''}',
                  ),
                  trailing: Chip(label: Text(_statusLabel(context, status))),
                );
              }),
              if (_status == 'pending' && _error == null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: FilledButton(
                    onPressed: _loading ? null : () => _notify(),
                    child: Text(
                      dashboardText(
                        context,
                        'Continue notifying donors',
                        'عطیہ دہندگان کو اطلاع جاری رکھیں',
                      ),
                    ),
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Card(
                  color: colors.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_error!),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: _loading ? null : () => _notify(),
                          child: Text(
                            dashboardText(context, 'Retry', 'دوبارہ کوشش کریں'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (empty) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dashboardText(
                            context,
                            'No matching donors were notified yet.',
                            'ابھی تک کسی موزوں عطیہ دہندہ کو اطلاع نہیں دی گئی۔',
                          ),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          dashboardText(
                            context,
                            'This can happen when no approved, available, eligible donor with a compatible blood group is nearby. You can widen the search, try again later, or send an SOS for urgent cases.',
                            'قریبی علاقے میں موزوں خون کے گروپ والا منظور شدہ، دستیاب اور اہل عطیہ دہندہ نہ ہو تو ایسا ہو سکتا ہے۔ تلاش کا دائرہ بڑھائیں، دوبارہ کوشش کریں، یا فوری ضرورت میں SOS بھیجیں۔',
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonal(
                              onPressed:
                                  _loading || _nextRadius == null
                                      ? null
                                      : () => _notify(radiusKm: _nextRadius),
                              child: Text(
                                _nextRadius == null
                                    ? dashboardText(
                                      context,
                                      'Maximum radius reached',
                                      'زیادہ سے زیادہ دائرہ مکمل',
                                    )
                                    : dashboardText(
                                      context,
                                      'Widen to ${_nextRadius!} km',
                                      'دائرہ ${_nextRadius!} کلومیٹر کریں',
                                    ),
                              ),
                            ),
                            OutlinedButton(
                              onPressed: _loading ? null : () => _notify(),
                              child: Text(
                                dashboardText(
                                  context,
                                  'Try again',
                                  'دوبارہ کوشش کریں',
                                ),
                              ),
                            ),
                            OutlinedButton(
                              onPressed:
                                  _loading
                                      ? null
                                      : () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder:
                                              (_) => const SosEmergencyScreen(),
                                        ),
                                      ),
                              child: const Text('SOS'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _openDonorMap,
                icon: const Icon(Icons.map_outlined),
                label: Text(
                  dashboardText(
                    context,
                    'View nearby donors',
                    'قریبی عطیہ دہندگان دیکھیں',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
