import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../models/call_session_model.dart';
import '../../services/call_service.dart';
import 'chat_screen.dart';
import 'voice_call_screen.dart';
import '../../l10n/app_localizations.dart';

/// Calls I made and received (missed calls highlighted), newest first.
/// Reached from the chat inbox AppBar and from `missed_call` notifications.
class CallHistoryScreen extends StatefulWidget {
  const CallHistoryScreen({super.key, this.service});

  /// Injectable for tests.
  final CallService? service;

  @override
  State<CallHistoryScreen> createState() => _CallHistoryScreenState();
}

class _CallHistoryScreenState extends State<CallHistoryScreen> {
  final String _me = FirebaseAuth.instance.currentUser?.uid ?? '';
  late final CallService _svc = widget.service ?? CallService();
  late final Stream<List<CallSessionModel>> _history = _svc.streamHistory(_me);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l.t('call.historyTitle'))),
      body: StreamBuilder<List<CallSessionModel>>(
        stream: _history,
        builder: (context, snap) {
          if (snap.hasError) {
            return _Empty(
                icon: Icons.error_outline, text: l.t('call.loadFailed'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snap.data!;
          if (list.isEmpty) {
            return _Empty(
              icon: Icons.call_outlined,
              text: l.t('call.historyEmpty'),
            );
          }
          return ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) =>
                CallHistoryTile(call: list[i], me: _me, service: _svc),
          );
        },
      ),
    );
  }
}

/// One history row: direction icon, name, time + duration, Call back / Chat.
class CallHistoryTile extends StatelessWidget {
  const CallHistoryTile(
      {super.key, required this.call, required this.me, this.service});

  final CallSessionModel call;
  final String me;
  final CallService? service;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final kind = callHistoryKind(call, me);
    final missed = kind == CallHistoryKind.missedIncoming;
    final (IconData icon, Color color, String label) = switch (kind) {
      CallHistoryKind.outgoing => (Icons.call_made, AppColors.success, l.t('call.kind.outgoing')),
      CallHistoryKind.incoming => (Icons.call_received, AppColors.info, l.t('call.kind.incoming')),
      CallHistoryKind.missedIncoming => (Icons.call_missed, AppColors.error, l.t('call.kind.missed')),
      CallHistoryKind.unansweredOutgoing =>
        (Icons.call_missed_outgoing, AppColors.textSecondary, l.t('call.kind.noAnswer')),
      CallHistoryKind.declined => (Icons.call_end, AppColors.textSecondary, l.t('call.kind.declined')),
    };
    final when = call.createdAt == null ? '' : _when(call.createdAt!, l.localeName);
    final duration = call.durationSec > 0
        ? ' · ${formatCallDuration(Duration(seconds: call.durationSec))}'
        : '';
    return ListTile(
      leading: ExcludeSemantics(
        child: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: Icon(icon, color: AppColors.readableOn(color, Theme.of(context).brightness)),
        ),
      ),
      title: Text(l.m(call.otherName(me)),
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              fontWeight: missed ? FontWeight.bold : FontWeight.w500,
              color: missed ? AppColors.error : null)),
      subtitle: Text(
          '$label$duration · $when'
          '${call.requestBloodGroup.isEmpty ? '' : ' · ${l.t('chat.groupRequest', {'group': call.requestBloodGroup})}'}',
          style: const TextStyle(fontSize: 12)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: l.t('chat.open'),
            icon: const Icon(Icons.chat_bubble_outline),
            onPressed: call.donorId.isEmpty
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) =>
                        ChatScreen(conversationId: call.conversationId))),
          ),
          IconButton(
            tooltip: l.t('call.callBack'),
            icon: const Icon(Icons.call, color: AppColors.success),
            onPressed: () => startVoiceCall(context,
                requestId: call.requestId,
                calleeId: call.otherId(me),
                calleeName: call.otherName(me),
                service: service),
          ),
        ],
      ),
    );
  }

  static String _when(DateTime t, String locale) {
    final local = t.toLocal();
    final now = DateTime.now();
    if (local.year == now.year && local.month == now.month && local.day == now.day) {
      return DateFormat('h:mm a', locale).format(local);
    }
    return DateFormat('d MMM, h:mm a', locale).format(local);
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: Icon(icon, size: 48, color: AppColors.textLight)),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
