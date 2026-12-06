import 'package:flutter/material.dart';

import '../../../constants/app_colors.dart';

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

  static Map<String, dynamic> _m(Object? v) =>
      v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overall = _m(response?['overall']);
    final byUrgency = _m(response?['byUrgency']);
    Widget metric(String label, String value) => SizedBox(
          width: 170,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ]),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Response rate & timing', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text(
            'Requests created in the range. Response = at least one donor accepted.',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 12),
          if (response == null)
            const Text('No response data (backend not updated yet).')
          else ...[
            Wrap(spacing: 12, runSpacing: 12, children: [
              metric('Response rate (${overall['withAcceptance'] ?? 0}/${overall['requests'] ?? 0})',
                  pct(overall['responseRate'])),
              metric('Median time to 1st acceptance', duration(overall['medianMinutesToFirstAcceptance'])),
              metric('Avg time to 1st acceptance', duration(overall['avgMinutesToFirstAcceptance'])),
              metric('Fulfilment rate (${overall['fulfilled'] ?? 0})', pct(overall['fulfilmentRate'])),
              metric('Median time to fulfilment', duration(overall['medianMinutesToFulfilment'])),
            ]),
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 36,
                dataRowMinHeight: 32,
                dataRowMaxHeight: 40,
                columns: const [
                  DataColumn(label: Text('Urgency')),
                  DataColumn(label: Text('Requests'), numeric: true),
                  DataColumn(label: Text('Response'), numeric: true),
                  DataColumn(label: Text('Median to accept'), numeric: true),
                  DataColumn(label: Text('Avg to accept'), numeric: true),
                  DataColumn(label: Text('Fulfilled'), numeric: true),
                  DataColumn(label: Text('Median to fulfil'), numeric: true),
                ],
                rows: [
                  for (final u in urgencies)
                    () {
                      final s = _m(byUrgency[u]);
                      return DataRow(cells: [
                        DataCell(Text(u[0].toUpperCase() + u.substring(1))),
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
