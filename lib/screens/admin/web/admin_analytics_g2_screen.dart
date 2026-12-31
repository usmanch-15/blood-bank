import 'package:flutter/material.dart';
import '../../../constants/app_colors.dart';
import '../../../l10n/app_localizations.dart';
import '../../../services/workflow_service.dart';
import '../../../widgets/premium_states.dart';
import 'widgets/admin_console_ui.dart';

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

    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            eyebrow: 'Analytics',
            title: l.analyticsTitle,
            subtitle: 'Real-time donor, request, and fulfilment metrics',
            actions: [
              AdminFilterBox(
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
              AdminFilterBox(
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
              FilledButton.tonalIcon(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(l.refresh),
              ),
            ],
          ),
          if (d['approximate'] == true)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                l.analyticsApproximate,
                style: t.bodySmall?.copyWith(
                  color: AppColors.adaptiveWarning(context),
                ),
              ),
            ),
          const SizedBox(height: 22),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            children: [
              AdminMetricCard(
                label: l.totalDonors,
                value: '${donors['total'] ?? 0}',
                icon: Icons.people_alt_rounded,
                color: AppColors.primaryRed,
                width: 210,
              ),
              AdminMetricCard(
                label: l.activeDonors,
                value: '${donors['active'] ?? 0}',
                icon: Icons.volunteer_activism_rounded,
                color: AppColors.adaptiveSuccess(context),
                width: 210,
              ),
              AdminMetricCard(
                label: l.verifiedDonors,
                value: '${donors['verified'] ?? 0}',
                icon: Icons.verified_user_rounded,
                color: AppColors.adaptiveInfo(context),
                width: 210,
              ),
              AdminMetricCard(
                label: l.openRequests,
                value: '${counts['open'] ?? 0}',
                icon: Icons.bloodtype_rounded,
                color: AppColors.adaptiveWarning(context),
                width: 210,
              ),
              AdminMetricCard(
                label: l.fulfilledRequests,
                value: '${counts['fulfilled'] ?? 0}',
                icon: Icons.check_circle_rounded,
                color: AppColors.adaptiveSuccess(context),
                width: 210,
              ),
              AdminMetricCard(
                label: l.pendingVerifications,
                value: '${d['pendingVerifications'] ?? 0}',
                icon: Icons.pending_actions_rounded,
                color: c.tertiary,
                width: 210,
              ),
              AdminMetricCard(
                label: 'Response',
                value: '${rr['numerator'] ?? 0} / ${rr['denominator'] ?? 0}',
                icon: Icons.bolt_rounded,
                color: AppColors.adaptiveInfo(context),
                width: 210,
              ),
              AdminMetricCard(
                label: 'Fulfilment',
                value: '${fr['numerator'] ?? 0} / ${fr['denominator'] ?? 0}',
                icon: Icons.trending_up_rounded,
                color: AppColors.adaptiveSuccess(context),
                width: 210,
              ),
            ],
          ),
          const SizedBox(height: 24),
          AdminPanelCard(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.requestStatusSummary,
                  style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                if (counts.isEmpty)
                  Text(
                    'No request activity recorded in this window.',
                    style: t.bodyMedium?.copyWith(color: c.onSurfaceVariant),
                  )
                else
                  ...counts.entries.map((e) {
                    final count = (e.value is num) ? (e.value as num).toInt() : 0;
                    final fraction =
                        totalRequests > 0 ? count / totalRequests : 0.0;
                    final color = AdminStatusPill.toneFor(context, e.key);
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
                                  AdminStatusPill.formatLabel(e.key),
                                  style: t.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '$count',
                                  style: t.labelSmall?.copyWith(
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
                              backgroundColor: c.surfaceContainerHighest,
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
            style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
