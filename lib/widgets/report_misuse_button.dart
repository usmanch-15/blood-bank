import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../l10n/app_localizations.dart';
import '../services/report_service.dart';
import '../utils/feedback.dart';

/// Reusable report flag button and dialog for reporting misuse on requests or profiles.
class ReportMisuseButton extends StatelessWidget {
  final String? targetUserId;
  final String? targetRequestId;

  const ReportMisuseButton({
    super.key,
    this.targetUserId,
    this.targetRequestId,
  });

  Future<void> _showReportDialog(BuildContext context) async {
    final reasons = [
      'Fake / fraudulent request',
      'Harassment or abuse',
      'Requesting payment for blood',
      'Inappropriate content',
      'Other',
    ];
    String selectedReason = reasons.first;
    final detailsController = TextEditingController();

    await showDialog<void>(
      context: context,
      builder:
          (dialogContext) => StatefulBuilder(
            builder: (dialogContext, setDialogState) {
              final c = Theme.of(dialogContext).colorScheme;
              return AlertDialog(
                title: Text(AppLocalizations.of(context).reportMisuse),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(AppLocalizations.of(context).issuePrompt),
                      const SizedBox(height: 8),
                      RadioGroup<String>(
                        groupValue: selectedReason,
                        onChanged: (v) {
                          if (v != null) {
                            setDialogState(() => selectedReason = v);
                          }
                        },
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children:
                              reasons
                                  .map(
                                    (reason) => RadioListTile<String>(
                                      value: reason,
                                      contentPadding: EdgeInsets.zero,
                                      dense: true,
                                      activeColor: c.primary,
                                      title: Text(
                                        reason,
                                        style:
                                            Theme.of(
                                              dialogContext,
                                            ).textTheme.bodyMedium,
                                      ),
                                    ),
                                  )
                                  .toList(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: detailsController,
                        maxLines: 3,
                        decoration: InputDecoration(
                          hintText: AppLocalizations.of(context).detailsOptional,
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text(AppLocalizations.of(context).cancel),
                  ),
                  FilledButton(
                    onPressed: () async {
                      final details = detailsController.text.trim();
                      Navigator.pop(dialogContext);
                      try {
                        await ReportService().submitReport(
                          reason: selectedReason,
                          targetUserId: targetUserId,
                          targetRequestId: targetRequestId,
                          details: details,
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                AppLocalizations.of(context).reportSubmitted,
                              ),
                              backgroundColor: AppColors.adaptiveSuccess(
                                context,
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
                    child: Text(AppLocalizations.of(context).submitReport),
                  ),
                ],
              );
            },
          ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      detailsController.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return TextButton.icon(
      onPressed: () => _showReportDialog(context),
      icon: Icon(Icons.flag_outlined, size: 18, color: c.onSurfaceVariant),
      label: Text(
        AppLocalizations.of(context).report,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: c.onSurfaceVariant,
        ),
      ),
    );
  }
}
