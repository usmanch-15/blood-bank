import 'package:flutter/material.dart';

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
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            AdminPageHeader(
              widget.detailed ? 'Analytics' : 'Dashboard',
              subtitle: d == null
                  ? 'Loading…'
                  : '${fmtDate(d['range']?['from'])} → ${fmtDate(d['range']?['to'])}'
                      '${d['bloodGroup'] != null ? ' · ${d['bloodGroup']}' : ''}'
                      ' · updated ${fmtDateTime(d['computedAt'])}${d['cached'] == true ? ' (cached)' : ''}',
              actions: [
                OutlinedButton.icon(
                  onPressed: _pickRange,
                  icon: const Icon(Icons.date_range),
                  label: Text(_range == null ? 'Last 30 days' : '${fmtDate(_range!.start)} – ${fmtDate(_range!.end)}'),
                ),
                FilterDropdown(
                  label: 'Blood group',
                  value: _bloodGroup,
                  values: kBloodGroups,
                  humanizeValues: false,
                  onChanged: (v) {
                    _bloodGroup = v;
                    _load();
                  },
                ),
                IconButton(
                  tooltip: 'Refresh (skip cache)',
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
                  Text('Could not load analytics: ${snap.error}', textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  OutlinedButton(onPressed: _load, child: const Text('Try again')),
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
    Widget queue(String label, Object? n, IconData icon, AdminSection s) => ActionChip(
          avatar: Icon(icon, size: 18, color: AppColors.warning),
          label: Text('$label: ${n ?? 0}'),
          onPressed: widget.onOpen == null ? null : () => widget.onOpen!(s),
        );
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            StatTile(label: 'Total users', value: totals['users'], icon: Icons.people),
            StatTile(label: 'Blood requests', value: totals['requests'], icon: Icons.bloodtype, color: AppColors.secondaryBlue),
            StatTile(label: 'Donations', value: totals['donations'], icon: Icons.volunteer_activism, color: AppColors.success),
            StatTile(label: 'Active users (30 d)', value: totals['activeUsers30d'], icon: Icons.trending_up, color: AppColors.warning),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          queue('Emergency reviews', queues['pendingReviews'], Icons.emergency, AdminSection.emergency),
          queue('Verifications', queues['pendingVerifications'], Icons.verified_user, AdminSection.verification),
          queue('Open reports', queues['openReports'], Icons.report, AdminSection.reports),
        ]),
      ),
      if (d['truncated'] == true)
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text('Range has more than 5,000 records; breakdowns use the first 5,000.',
              style: TextStyle(color: AppColors.warning)),
        ),
      Padding(
        padding: const EdgeInsets.all(8),
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth >= 900 ? (c.maxWidth - 16) / 2 : c.maxWidth;
          Widget box(Widget child) => SizedBox(width: w, child: child);
          return Wrap(spacing: 8, runSpacing: 8, children: [
            box(AdminBarChart(title: 'Requests by status', data: _m(d['requestsByStatus']), order: kRequestStatuses)),
            box(AdminBarChart(title: 'Requests by blood group', data: _m(d['requestsByBloodGroup']), order: kBloodGroups, humanizeLabels: false, color: AppColors.secondaryBlue)),
            box(AdminBarChart(
              title: 'Donors',
              data: {
                'total': donors['total'] ?? 0,
                'available': donors['available'] ?? 0,
                'verified': donors['verified'] ?? 0,
                'active (30 d)': donors['active30d'] ?? 0,
              },
              color: AppColors.success,
            )),
            if (widget.detailed) ...[
              box(AdminBarChart(title: 'Requests by urgency', data: _m(d['requestsByUrgency']), order: kUrgencies, color: AppColors.warning)),
              SizedBox(width: c.maxWidth, child: ResponseAnalyticsCard(response: _m(d['response']))),
              box(AdminBarChart(title: 'Donors by blood group', data: _m(donors['byBloodGroup']), order: kBloodGroups, humanizeLabels: false, color: AppColors.success)),
              box(Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Notes', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    KV('Disputed donations', d['donationsDisputed']),
                    const KV('Cache', 'Results are cached for 5 minutes; use refresh to recompute.'),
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
