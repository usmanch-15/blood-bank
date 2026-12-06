import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../constants/app_colors.dart';
import '../../services/admin_service.dart';
import 'admin_logic.dart';
import 'widgets/admin_widgets.dart';
import 'widgets/response_analytics_card.dart';

/// Dashboard (detailed == false) and Analytics (detailed == true) pages.
/// Data comes from the `adminAnalytics` callable (cached 5 minutes server-side).
class AdminAnalyticsPage extends StatefulWidget {
  const AdminAnalyticsPage({super.key, required this.detailed, this.onOpen});
  final bool detailed;
  final ValueChanged<AdminSection>? onOpen;

  @override
  State<AdminAnalyticsPage> createState() => _AdminAnalyticsPageState();
}

class _AdminAnalyticsPageState extends State<AdminAnalyticsPage> {
  final _svc = AdminService();
  DateTimeRange? _range;
  String? _bloodGroup;
  Future<Map<String, dynamic>>? _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load({bool refresh = false}) {
    setState(() {
      _future = _svc.analytics(
        from: _range?.start,
        to: _range?.end.add(const Duration(days: 1)).subtract(const Duration(milliseconds: 1)),
        bloodGroup: _bloodGroup,
        refresh: refresh,
      );
    });
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      initialDateRange: _range ?? DateTimeRange(start: now.subtract(const Duration(days: 30)), end: now),
    );
    if (r == null) return;
    _range = r;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snap) {
        final d = snap.data;
        final l = context.l10n;
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            AdminPageHeader(
              l.t(widget.detailed ? 'admin.section.analytics' : 'admin.section.dashboard'),
              subtitle: d == null
                  ? l.t('admin.analytics.loading')
                  : '${fmtDate(d['range']?['from'])} → ${fmtDate(d['range']?['to'])}'
                      '${d['bloodGroup'] != null ? ' · ${d['bloodGroup']}' : ''}'
                      ' · ${l.t('admin.analytics.updated', {'date': fmtDateTime(d['computedAt'])})}'
                      '${d['cached'] == true ? ' ${l.t('admin.analytics.cached')}' : ''}',
              actions: [
                OutlinedButton.icon(
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range),
                  label: Text(_range == null ? l.t('admin.analytics.last30') : '${fmtDate(_range!.start)} – ${fmtDate(_range!.end)}'),
                ),
                FilterDropdown(
                  label: l.t('admin.filter.bloodGroup'),
                  value: _bloodGroup,
                  values: kBloodGroups,
                  humanizeValues: false,
                  onChanged: (v) {
                    _bloodGroup = v;
                    _load();
                  },
                ),
                IconButton(
                  tooltip: l.t('admin.analytics.refresh'),
                  onPressed: () => _load(refresh: true),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (snap.connectionState == ConnectionState.waiting)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (snap.hasError)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  Text(l.t('admin.analytics.loadFailed', {'error': l.m('${snap.error}')}), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: _load, child: Text(l.t('common.tryAgain'))),
                ]),
              )
            else if (d != null)
              ..._content(d),
          ],
        );
      },
    );
  }

  List<Widget> _content(Map<String, dynamic> d) {
    final totals = (d['totals'] as Map?) ?? const {};
    final donors = (d['donors'] as Map?) ?? const {};
    final queues = (d['queues'] as Map?) ?? const {};
    final l = context.l10n;
    final warnText = AppColors.readableOn(AppColors.warning, Theme.of(context).brightness);
    Widget queue(String label, Object? n, IconData icon, AdminSection s) => ActionChip(
          avatar: Icon(icon, size: 18, color: warnText),
          label: Text(l.t('admin.analytics.queueItem', {'label': label, 'count': n ?? 0})),
          onPressed: widget.onOpen == null ? null : () => widget.onOpen!(s),
        );
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            StatTile(label: l.t('admin.analytics.totalUsers'), value: totals['users'], icon: Icons.people),
            StatTile(label: l.t('admin.analytics.requests'), value: totals['requests'], icon: Icons.bloodtype, color: AppColors.secondaryBlue),
            StatTile(label: l.t('admin.analytics.donations'), value: totals['donations'], icon: Icons.volunteer_activism, color: AppColors.success),
            StatTile(label: l.t('admin.analytics.active30'), value: totals['activeUsers30d'], icon: Icons.trending_up, color: AppColors.warning),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          queue(l.t('admin.analytics.queue.emergency'), queues['pendingReviews'], Icons.emergency, AdminSection.emergency),
          queue(l.t('admin.analytics.queue.verifications'), queues['pendingVerifications'], Icons.verified_user, AdminSection.verification),
          queue(l.t('admin.analytics.queue.reports'), queues['openReports'], Icons.report, AdminSection.reports),
        ]),
      ),
      if (d['truncated'] == true)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(l.t('admin.analytics.truncated'), style: TextStyle(color: warnText)),
        ),
      Padding(
        padding: const EdgeInsets.all(8),
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth >= 900 ? (c.maxWidth - 16) / 2 : c.maxWidth;
          Widget box(Widget child) => SizedBox(width: w, child: child);
          return Wrap(spacing: 8, runSpacing: 8, children: [
            box(AdminBarChart(title: l.t('admin.analytics.byStatus'), data: _m(d['requestsByStatus']), order: kRequestStatuses)),
            box(AdminBarChart(title: l.t('admin.analytics.byGroup'), data: _m(d['requestsByBloodGroup']), order: kBloodGroups, humanizeLabels: false, color: AppColors.secondaryBlue)),
            box(AdminBarChart(
              title: l.t('admin.analytics.donors'),
              data: {
                'total': donors['total'] ?? 0,
                'available': donors['available'] ?? 0,
                'verified': donors['verified'] ?? 0,
                'active_30d': donors['active30d'] ?? 0,
              },
              color: AppColors.success,
            )),
            if (widget.detailed) ...[
              box(AdminBarChart(title: l.t('admin.analytics.byUrgency'), data: _m(d['requestsByUrgency']), order: kUrgencies, color: AppColors.warning)),
              SizedBox(width: c.maxWidth, child: ResponseAnalyticsCard(response: _m(d['response']))),
              box(AdminBarChart(title: l.t('admin.analytics.donorsByGroup'), data: _m(donors['byBloodGroup']), order: kBloodGroups, humanizeLabels: false, color: AppColors.success)),
              box(Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(l.t('admin.analytics.notes'), style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    KV(l.t('admin.analytics.disputed'), d['donationsDisputed']),
                    KV(l.t('admin.analytics.cache'), l.t('admin.analytics.cacheNote')),
                  ]),
                ),
              )),
            ],
          ]);
        }),
      ),
    ];
  }

  Map<String, dynamic>? _m(Object? v) => v is Map ? Map<String, dynamic>.from(v) : null;
}
