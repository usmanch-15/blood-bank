import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

/// Response-rate and timing analytics (spec 6.10) from `adminAnalytics.response`:
/// `{overall: Stats, byUrgency: {critical|urgent|normal|low: Stats}}` where
/// Stats = requests, withAcceptance, responseRate, avg/medianMinutesToFirstAcceptance,
/// fulfilled, fulfilmentRate, avg/medianMinutesToFulfilment.
class ResponseAnalyticsCard extends StatelessWidget {
  const ResponseAnalyticsCard({super.key, required this.response});

  final Map<String, dynamic>? response;

  static const urgencies = ['critical', 'urgent', 'normal', 'low'];

  /// 0..1 → "62.5%"; null → "—".
  static String pct(Object? rate) =>
      rate is num ? '${(rate * 100).toStringAsFixed(rate * 100 % 1 == 0 ? 0 : 1)}%' : '—';

  /// Minutes → "45 min" / "3.5 h" / "2.1 d"; null → "—".
  static String duration(Object? minutes) {
    if (minutes is! num) return '—';
    if (minutes < 60) return '${minutes.round()} min';
    if (minutes < 48 * 60) return '${(minutes / 60).toStringAsFixed(1)} h';
    return '${(minutes / 1440).toStringAsFixed(1)} d';
  }

  /// Localised form of [duration] (same thresholds).
  static String localizedDuration(AppLocalizations l, Object? minutes) {
    if (minutes is! num) return '—';
    if (minutes < 60) return l.t('admin.dur.min', {'n': minutes.round()});
    if (minutes < 48 * 60) return l.t('admin.dur.h', {'n': (minutes / 60).toStringAsFixed(1)});
    return l.t('admin.dur.d', {'n': (minutes / 1440).toStringAsFixed(1)});
  }

  static Map<String, dynamic> _m(Object? v) =>
      v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overall = _m(response?['overall']);
    final byUrgency = _m(response?['byUrgency']);
    final l = context.l10n;
    String duration(Object? m) => localizedDuration(l, m);
    Widget metric(String label, String value) => SizedBox(
          width: 170,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
          ]),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l.t('admin.response.title'), style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            l.t('admin.response.subtitle'),
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (response == null)
            Text(l.t('admin.response.none'))
          else ...[
            Wrap(spacing: 12, runSpacing: 12, children: [
              metric(l.t('admin.response.rate', {'accepted': overall['withAcceptance'] ?? 0, 'total': overall['requests'] ?? 0}),
                  pct(overall['responseRate'])),
              metric(l.t('admin.response.medianAccept'), duration(overall['medianMinutesToFirstAcceptance'])),
              metric(l.t('admin.response.avgAccept'), duration(overall['avgMinutesToFirstAcceptance'])),
              metric(l.t('admin.response.fulfilRate', {'count': overall['fulfilled'] ?? 0}), pct(overall['fulfilmentRate'])),
              metric(l.t('admin.response.medianFulfil'), duration(overall['medianMinutesToFulfilment'])),
            ]),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                // Rows grow with the text scale instead of clipping.
                headingRowHeight: 36 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0),
                dataRowMinHeight: 32,
                dataRowMaxHeight: 40 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0),
                columns: [
                  DataColumn(label: Text(l.t('admin.response.col.urgency'))),
                  DataColumn(label: Text(l.t('admin.response.col.requests')), numeric: true),
                  DataColumn(label: Text(l.t('admin.response.col.response')), numeric: true),
                  DataColumn(label: Text(l.t('admin.response.col.medianAccept')), numeric: true),
                  DataColumn(label: Text(l.t('admin.response.col.avgAccept')), numeric: true),
                  DataColumn(label: Text(l.t('admin.response.col.fulfilled')), numeric: true),
                  DataColumn(label: Text(l.t('admin.response.col.medianFulfil')), numeric: true),
                ],
                rows: [
                  for (final u in urgencies)
                    () {
                      final s = _m(byUrgency[u]);
                      return DataRow(cells: [
                        DataCell(Text(l.t('enum.urgency.$u'))),
                        DataCell(Text('${s['requests'] ?? 0}')),
                        DataCell(Text(pct(s['responseRate']))),
                        DataCell(Text(duration(s['medianMinutesToFirstAcceptance']))),
                        DataCell(Text(duration(s['avgMinutesToFirstAcceptance']))),
                        DataCell(Text(pct(s['fulfilmentRate']))),
                        DataCell(Text(duration(s['medianMinutesToFulfilment']))),
                      ]);
                    }(),
                ],
              ),
            ),
          ],
        ]),
      ),
    );
  }
}
