import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_constants.dart';
import '../../l10n/app_localizations.dart';
import '../../models/misuse_report_model.dart';

/// Misuse reports the signed-in user has filed (`misuse_reports` where
/// reporterId == uid; rules allow the reporter to read their own).
class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key});

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late final Stream<List<MisuseReportModel>> _reports = _uid == null
      ? Stream.value(const [])
      : FirebaseFirestore.instance
          .collection(AppConstants.misuseReportsCollection)
          .where('reporterId', isEqualTo: _uid)
          .limit(100)
          .snapshots()
          .map((s) => s.docs
              .map((d) => MisuseReportModel.fromMap(d.data(), d.id))
              .toList()
            ..sort((a, b) => b.reportedAt.compareTo(a.reportedAt)));

  static Color statusColor(String status) => switch (status) {
        'resolved' => AppColors.success,
        'dismissed' => AppColors.textSecondary,
        'investigating' => AppColors.info,
        _ => AppColors.warning,
      };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final date = DateFormat.yMMMd(l.locale.languageCode);
    return Scaffold(
      appBar: AppBar(title: Text(l.t('reports.title'))),
      body: StreamBuilder<List<MisuseReportModel>>(
        stream: _reports,
        builder: (context, snap) {
          if (snap.hasError) {
            return _Message(icon: Icons.error_outline, text: l.t('reports.error'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data!;
          if (list.isEmpty) {
            return _Message(icon: Icons.flag_outlined, text: l.t('reports.empty'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final r = list[i];
              final color = statusColor(r.status);
              return Card(
                child: ListTile(
                  title: Text(r.title.isEmpty
                      ? l.t('reports.type.${r.reportType}')
                      : r.title),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.description,
                          maxLines: 3, overflow: TextOverflow.ellipsis),
                      const SizedBox(height: 4),
                      Text(
                        '${l.t('reports.type.${r.reportType}')} · ${date.format(r.reportedAt)}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      if ((r.adminNotes ?? '').isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('${l.t('reports.adminNote')}: ${r.adminNotes}',
                            style: const TextStyle(fontSize: 12)),
                      ],
                    ],
                  ),
                  trailing: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(l.t('reports.status.${r.status}'),
                        style: TextStyle(
                            color: color,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 48, color: AppColors.textSecondary),
              const SizedBox(height: 8),
              Text(text, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
}
