import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/paged_records.dart';
import '../../services/workflow_service.dart';
import '../../utils/feedback.dart';
import '../../utils/input_formatters.dart';
import '../../utils/validators.dart';

class MyReportsScreen extends StatelessWidget {
  final bool admin;
  const MyReportsScreen({super.key, this.admin = false});
  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          admin ? 'Reports & Support' : 'My Reports / Support Status',
        ),
        bottom: const TabBar(
          tabs: [Tab(text: 'Misuse reports'), Tab(text: 'Support / Feedback')],
        ),
      ),
      floatingActionButton:
          admin
              ? null
              : FloatingActionButton.extended(
                onPressed: () => _support(context),
                icon: const Icon(Icons.help_outline),
                label: Text(AppLocalizations.of(context).askForSupport),
              ),
      body: TabBarView(
        children:
            ['misuse_reports', 'feedback'].map((collection) {
              Query<Map<String, dynamic>> q = FirebaseFirestore.instance
                  .collection(collection);
              if (!admin) {
                q = q.where(
                  'reporterId',
                  isEqualTo: FirebaseAuth.instance.currentUser?.uid,
                );
              }
              return PagedRecords(
                query: q.orderBy(FieldPath.documentId),
                itemBuilder: (context, doc) {
                  final d = doc.data();
                  final status = (d['status'] ?? 'open').toString();
                  final c = Theme.of(context).colorScheme;
                  final t = Theme.of(context).textTheme;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: DashboardPanel(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (d['title'] ?? 'Report').toString(),
                                  style: t.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.primaryContainer,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    status,
                                    style: t.labelSmall?.copyWith(
                                      color: c.onPrimaryContainer,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if ('${d['description'] ?? ''}'.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    '${d['description'] ?? ''}',
                                    style: t.bodySmall?.copyWith(
                                      color: c.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (admin)
                            PopupMenuButton<String>(
                              onSelected: (nextStatus) async {
                                try {
                                  await WorkflowService.call('adminAction', {
                                    'collection': collection,
                                    'id': doc.id,
                                    'updates': {'status': nextStatus},
                                  });
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Updated. Refresh the list to see the latest status.',
                                        ),
                                        behavior: SnackBarBehavior.floating,
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    AppFeedback.error(context, e);
                                  }
                                }
                              },
                              itemBuilder:
                                  (_) =>
                                      ['investigating', 'resolved', 'dismissed']
                                          .map(
                                            (s) => PopupMenuItem(
                                              value: s,
                                              child: Text(s),
                                            ),
                                          )
                                          .toList(),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              );
            }).toList(),
      ),
    ),
  );
  Future<void> _support(BuildContext context) async {
    final title = TextEditingController(), body = TextEditingController();
    final form = GlobalKey<FormState>();
    bool sending = false;
    await showDialog(
      context: context,
      builder:
          (c) => StatefulBuilder(
            builder:
                (c, setState) => AlertDialog(
                  title: Text(AppLocalizations.of(context).supportRequest),
                  content: Form(
                    key: form,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextFormField(
                            controller: title,
                            maxLength: 100,
                            inputFormatters: AppInputFormatters.subject,
                            decoration: InputDecoration(
                              labelText: AppLocalizations.of(context).subject,
                            ),
                            validator: AppValidators.validateSubject,
                          ),
                          TextFormField(
                            controller: body,
                            maxLength: 300,
                            inputFormatters: AppInputFormatters.notes,
                            maxLines: 4,
                            decoration: InputDecoration(
                              labelText:
                                  AppLocalizations.of(context).describeIssue,
                            ),
                            validator:
                                (value) =>
                                    AppValidators.validateRequired(
                                      value,
                                      'Description',
                                    ) ??
                                    AppValidators.validateNotes(value),
                          ),
                        ],
                      ),
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: sending ? null : () => Navigator.pop(c),
                      child: Text(AppLocalizations.of(context).cancelAction),
                    ),
                    FilledButton(
                      onPressed:
                          sending
                              ? null
                              : () async {
                                if (!form.currentState!.validate()) return;
                                setState(() => sending = true);
                                try {
                                  await WorkflowService.call('submitReport', {
                                    'title': title.text.trim(),
                                    'description': body.text.trim(),
                                    'feedback': true,
                                  });
                                  if (c.mounted) Navigator.pop(c);
                                } catch (e) {
                                  if (c.mounted) {
                                    setState(() => sending = false);
                                    AppFeedback.error(c, e);
                                  }
                                }
                              },
                      child: Text(sending ? 'Submitting…' : 'Submit'),
                    ),
                  ],
                ),
          ),
    );
    // Dialog routes animate out before their fields dispose.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      title.dispose();
      body.dispose();
    });
  }
}
