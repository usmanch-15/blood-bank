import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../services/voice_call_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';

class CallHistoryScreen extends StatefulWidget {
  const CallHistoryScreen({super.key});

  @override
  State<CallHistoryScreen> createState() => _CallHistoryScreenState();
}

class _CallHistoryScreenState extends State<CallHistoryScreen> {
  String _formatDuration(int seconds) {
    final duration = Duration(seconds: seconds);
    final minutes = duration.inMinutes;
    final remainingSeconds = duration.inSeconds.remainder(60);
    return '$minutes:${remainingSeconds.toString().padLeft(2, '0')}';
  }

  String _formatCallStatus(BuildContext context, String status) {
    switch (status) {
      case 'missed':
        return dashboardText(context, 'Missed', 'مسڈ');
      case 'rejected':
        return dashboardText(context, 'Declined', 'مسترد');
      case 'connected':
      case 'ended':
        return dashboardText(context, 'Completed', 'مکمل');
      case 'ringing':
        return dashboardText(context, 'Ringing', 'گھنٹی بج رہی ہے');
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final l = AppLocalizations.of(context);
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(dashboardText(context, 'Call history', 'کال ہسٹری')),
      ),
      body: AmbientBackdrop(
        child:
            uid == null
              ? PremiumEmptyState(
                icon: Icons.lock_outline_rounded,
                title: l.pleaseSignIn,
              )
              : StreamBuilder<
                List<QueryDocumentSnapshot<Map<String, dynamic>>>
              >(
                stream: VoiceCallService.history(uid),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return PremiumErrorState(
                      message: AppFeedback.message(snapshot.error!),
                      onRetry: () => setState(() {}),
                    );
                  }
                  if (!snapshot.hasData) {
                    return Padding(
                      padding: dashboardInsets(context),
                      child: const PremiumLoading(rows: 4),
                    );
                  }
                  final calls = snapshot.data!;
                  if (calls.isEmpty) {
                    return PremiumEmptyState(
                      icon: Icons.call_outlined,
                      title: dashboardText(
                        context,
                        'No calls yet.',
                        'ابھی تک کوئی کال نہیں ہے۔',
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: dashboardInsets(context),
                    itemCount: calls.length,
                    itemBuilder: (context, index) {
                      final call = calls[index].data();
                      final outgoing = call['callerId'] == uid;
                      final name =
                          outgoing
                              ? call['calleeName'] as String? ??
                                  dashboardText(
                                    context,
                                    'Blood Connect user',
                                    'بلڈ کنیکٹ صارف',
                                  )
                              : call['callerName'] as String? ??
                                  dashboardText(
                                    context,
                                    'Blood Connect user',
                                    'بلڈ کنیکٹ صارف',
                                  );
                      final status = call['status'] as String? ?? 'ended';
                      final createdAt = call['createdAt'];
                      final date =
                          createdAt is Timestamp ? createdAt.toDate() : null;
                      final duration =
                          (call['durationSec'] as num?)?.toInt() ?? 0;
                      final missed = status == 'missed' && !outgoing;
                      final iconColor =
                          missed
                              ? c.error
                              : AppColors.adaptiveSuccess(context);
                      return DashboardPanel(
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: iconColor.withValues(alpha: .14),
                              child: Icon(
                                missed
                                    ? Icons.call_missed_rounded
                                    : outgoing
                                    ? Icons.call_made_rounded
                                    : Icons.call_received_rounded,
                                size: 20,
                                color: iconColor,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: t.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${outgoing ? dashboardText(context, 'Outgoing', 'آؤٹ گوئنگ') : dashboardText(context, 'Incoming', 'ان کمنگ')} · ${_formatCallStatus(context, status)}'
                                    '${duration > 0 ? ' · ${_formatDuration(duration)}' : ''}'
                                    '${date == null ? '' : ' · ${DateFormat.yMMMd().add_jm().format(date)}'}',
                                    style: t.bodySmall?.copyWith(
                                      color: c.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}
