import 'package:flutter/material.dart';
import '../../../l10n/app_localizations.dart';
import '../../../services/workflow_service.dart';
import '../../../widgets/premium_states.dart';

class AdminAnalyticsG2Screen extends StatefulWidget {
  const AdminAnalyticsG2Screen({super.key});
  @override
  State<AdminAnalyticsG2Screen> createState() => _AdminAnalyticsG2ScreenState();
}

class _AdminAnalyticsG2ScreenState extends State<AdminAnalyticsG2Screen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;
  int _days = 30;
  String? _group;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final now = DateTime.now();
      final result = await WorkflowService.call('adminAnalytics', {
        'startMs': now.subtract(Duration(days: _days)).millisecondsSinceEpoch,
        'endMs': now.millisecondsSinceEpoch,
        'forceRefresh': true,
        if (_group != null) 'bloodGroup': _group,
      });
      if (mounted) setState(() => _data = Map<String, dynamic>.from(result));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (_loading) return const PremiumLoading();
    if (_error != null) {
      return PremiumErrorState(onRetry: _load, message: l.somethingWentWrong);
    }
    final d = _data;
    if (d == null) {
      return PremiumEmptyState(
        title: l.somethingWentWrong,
        onAction: _load,
        actionLabel: l.retry,
      );
    }

    final counts = Map<String, dynamic>.from(d['counts'] ?? {});
    final donors = Map<String, dynamic>.from(d['donors'] ?? {});
    final rr = Map<String, dynamic>.from(d['responseRate'] ?? {});
    final fr = Map<String, dynamic>.from(d['fulfilmentRate'] ?? {});
    final totalRequests = counts.values.fold<int>(
      0,
      (sum, v) => sum + ((v is num) ? v.toInt() : 0),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.analyticsTitle,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Real-time donor, request, and fulfilment metrics',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _filterBox(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String?>(
                        value: _group,
                        hint: Text(l.bloodGroupFilter),
                        items:
                            [
                                  null,
                                  'A+',
                                  'A-',
                                  'B+',
                                  'B-',
                                  'AB+',
                                  'AB-',
                                  'O+',
                                  'O-',
                                ]
                                .map(
                                  (x) => DropdownMenuItem<String?>(
                                    value: x,
                                    child: Text(x ?? 'All groups'),
                                  ),
                                )
                                .toList(),
                        onChanged: (x) {
                          setState(() => _group = x);
                          _load();
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _filterBox(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<int>(
                        value: _days,
                        items:
                            [7, 30, 90]
                                .map(
                                  (x) => DropdownMenuItem(
                                    value: x,
                                    child: Text('$x days'),
                                  ),
                                )
                                .toList(),
                        onChanged: (x) {
                          if (x != null) {
                            setState(() => _days = x);
                            _load();
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.tonalIcon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(l.refresh),
                  ),
                ],
              ),
            ],
          ),
          if (d['approximate'] == true)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                l.analyticsApproximate,
                style: TextStyle(color: Colors.amber.shade800, fontSize: 12),
              ),
            ),
          const SizedBox(height: 22),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              _kpiCard(
                l.totalDonors,
                '${donors['total'] ?? 0}',
                Icons.people_alt_rounded,
                const Color(0xFFDC143C),
              ),
              _kpiCard(
                l.activeDonors,
                '${donors['active'] ?? 0}',
                Icons.volunteer_activism_rounded,
                const Color(0xFF059669),
              ),
              _kpiCard(
                l.verifiedDonors,
                '${donors['verified'] ?? 0}',
                Icons.verified_user_rounded,
                const Color(0xFF2563EB),
              ),
              _kpiCard(
                l.openRequests,
                '${counts['open'] ?? 0}',
                Icons.bloodtype_rounded,
                const Color(0xFFD97706),
              ),
              _kpiCard(
                l.fulfilledRequests,
                '${counts['fulfilled'] ?? 0}',
                Icons.check_circle_rounded,
                const Color(0xFF10B981),
              ),
              _kpiCard(
                l.pendingVerifications,
                '${d['pendingVerifications'] ?? 0}',
                Icons.pending_actions_rounded,
                const Color(0xFF7C3AED),
              ),
              _kpiCard(
                'Response',
                '${rr['numerator'] ?? 0} / ${rr['denominator'] ?? 0}',
                Icons.bolt_rounded,
                const Color(0xFF0284C7),
              ),
              _kpiCard(
                'Fulfilment',
                '${fr['numerator'] ?? 0} / ${fr['denominator'] ?? 0}',
                Icons.trending_up_rounded,
                const Color(0xFF0D9488),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.requestStatusSummary,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 14),
                if (counts.isEmpty)
                  Text(
                    'No request activity recorded in this window.',
                    style: TextStyle(color: Colors.grey.shade600),
                  )
                else
                  ...counts.entries.map((e) {
                    final count = (e.value is num) ? (e.value as num).toInt() : 0;
                    final fraction =
                        totalRequests > 0 ? count / totalRequests : 0.0;
                    final color = _statusColor(e.key);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: color,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  e.key.replaceAll('_', ' ').toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.5,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '$count',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: color,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: fraction.clamp(0.0, 1.0),
                              minHeight: 7,
                              backgroundColor: const Color(0xFFF1F5F9),
                              valueColor: AlwaysStoppedAnimation<Color>(color),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '${l.lastUpdated}: ${DateTime.fromMillisecondsSinceEpoch((d['generatedAt'] as num).toInt()).toLocal()}',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  Widget _filterBox({required Widget child}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFFE2E8F0)),
    ),
    child: child,
  );

  Color _statusColor(String status) => switch (status) {
    'fulfilled' || 'completed' => const Color(0xFF10B981),
    'accepted' || 'agreed' => const Color(0xFF2563EB),
    'pending' || 'open' => const Color(0xFFD97706),
    'cancelled' || 'expired' => const Color(0xFFDC2626),
    _ => const Color(0xFF64748B),
  };

  Widget _kpiCard(String title, String value, IconData icon, Color accent) {
    return Container(
      width: 210,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
              letterSpacing: -0.5,
            ),
          ),
        ],
      ),
    );
  }
}
