import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../../../services/workflow_service.dart';
import '../../../utils/feedback.dart';
import '../../../widgets/paged_records.dart';
import 'widgets/admin_console_ui.dart';

class AdminAuditScreen extends StatefulWidget {
  const AdminAuditScreen({super.key});
  @override
  State<AdminAuditScreen> createState() => _AdminAuditScreenState();
}

class _AdminAuditScreenState extends State<AdminAuditScreen> {
  bool _busy = false;
  String _collection = 'audit_logs';
  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final items = <dynamic>[];
      String? cursor;
      do {
        final page = await WorkflowService.call('exportPage', {
          'admin': true,
          'collection': _collection,
          'cursor': cursor,
        });
        items.addAll(page['items'] as List);
        cursor = page['cursor'];
      } while (cursor != null);
      await Share.share(
        const JsonEncoder.withIndent('  ').convert({
          'collection': _collection,
          'generatedAt': DateTime.now().toIso8601String(),
          'records': items,
        }),
        subject: 'Blood bank administrative export',
      );
    } catch (e) {
      if (mounted) {
        AppFeedback.error(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Admin Audit & Export')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
            child: AdminPanelCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Wrap(
                spacing: 16,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  AdminFilterBox(
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _collection,
                        items:
                            [
                                  'audit_logs',
                                  'users',
                                  'blood_requests',
                                  'donations',
                                  'sosRequests',
                                  'misuse_reports',
                                  'feedback',
                                ]
                                .map(
                                  (col) => DropdownMenuItem(
                                    value: col,
                                    child: Text(
                                      col.replaceAll('_', ' '),
                                      style: t.bodySmall,
                                    ),
                                  ),
                                )
                                .toList(),
                        onChanged:
                            _busy
                                ? null
                                : (v) => setState(() => _collection = v!),
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _busy ? null : _export,
                    icon: const Icon(Icons.download),
                    label: Text(
                      _busy ? 'Preparing export…' : 'Export all pages',
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: PagedRecords(
              query: FirebaseFirestore.instance
                  .collection('audit_logs')
                  .orderBy('createdAt', descending: true),
              itemBuilder: (context, doc) {
                final d = doc.data();
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: AdminPanelCard(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 6,
                      ),
                      title: Text(
                        (d['action'] ?? 'Event').toString(),
                        style: t.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        'Actor: ${d['actorId'] ?? d['viewedBy'] ?? 'system'}\n${d['collection'] ?? ''} ${d['recordId'] ?? d['requestId'] ?? ''}',
                        style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
                      ),
                      isThreeLine: true,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
