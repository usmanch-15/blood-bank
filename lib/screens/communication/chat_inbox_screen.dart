import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../constants/app_colors.dart';
import '../../models/conversation_model.dart';
import '../../services/chat_service.dart';
import 'call_history_screen.dart';
import 'chat_screen.dart';
import '../../l10n/app_localizations.dart';

/// List of the user's per-request chats, newest activity first.
class ChatInboxScreen extends StatefulWidget {
  const ChatInboxScreen({super.key});

  @override
  State<ChatInboxScreen> createState() => _ChatInboxScreenState();
}

class _ChatInboxScreenState extends State<ChatInboxScreen> {
  final String _me = FirebaseAuth.instance.currentUser?.uid ?? '';
  late final Stream<List<ConversationModel>> _inbox = ChatService().streamInbox(_me);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('chat.inboxTitle')),
        actions: [
          IconButton(
            tooltip: l.t('call.historyTitle'),
            icon: const Icon(Icons.call_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const CallHistoryScreen())),
          ),
        ],
      ),
      body: StreamBuilder<List<ConversationModel>>(
        stream: _inbox,
        builder: (context, snap) {
          if (snap.hasError) {
            return _Empty(icon: Icons.error_outline, text: l.t('chat.loadFailed'));
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final list = snap.data!;
          if (list.isEmpty) {
            return _Empty(
              icon: Icons.forum_outlined,
              text: l.t('chat.inboxEmpty'),
            );
          }
          return ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) => ConversationTile(conversation: list[i], me: _me),
          );
        },
      ),
    );
  }
}

/// One inbox row.
class ConversationTile extends StatelessWidget {
  const ConversationTile({super.key, required this.conversation, required this.me});

  final ConversationModel conversation;
  final String me;

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    final l = context.l10n;
    final unread = c.unreadFor(me);
    final role = l.t(me == c.requesterId ? 'chat.roleDonor' : 'chat.roleRequester');
    final preview = c.lastMessage.isEmpty
        ? l.t(c.closed ? 'chat.closedShort' : 'chat.noMessages')
        : (c.lastSenderId == me
            ? l.t('chat.youPrefix', {'text': c.lastMessage})
            : c.lastMessage);
    final details = [
      role,
      l.t('chat.groupRequest', {'group': c.requestBloodGroup}),
      if (c.preAccept) l.t('chat.notAcceptedYet'),
      if (c.closed) l.t('chat.closedTag'),
    ].join(' · ');
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: AppColors.primaryRed.withValues(alpha: 0.12),
        child: Text(
          c.requestBloodGroup.isEmpty ? '?' : c.requestBloodGroup,
          style: const TextStyle(
              color: AppColors.primaryRed, fontWeight: FontWeight.bold, fontSize: 13),
        ),
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(l.m(c.otherName(me)),
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: unread > 0 ? FontWeight.bold : FontWeight.w500)),
          ),
          if (c.lastMessageAt != null)
            Text(_when(c.lastMessageAt!, l.localeName),
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(details, style: const TextStyle(fontSize: 12)),
          Text(preview,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: unread > 0 ? AppColors.textPrimary : AppColors.textSecondary)),
        ],
      ),
      isThreeLine: true,
      trailing: unread > 0
          ? Semantics(
              label: l.t('chat.unreadCount', {'count': unread}),
              child: ExcludeSemantics(
                child: Badge(
                    label: Text(unread > 99 ? '99+' : '$unread'),
                    backgroundColor: AppColors.primaryRed),
              ),
            )
          : null,
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ChatScreen(conversationId: c.id))),
    );
  }

  static String _when(DateTime t, String locale) {
    final local = t.toLocal();
    final now = DateTime.now();
    if (local.year == now.year && local.month == now.month && local.day == now.day) {
      return DateFormat('h:mm a', locale).format(local);
    }
    return DateFormat('d MMM', locale).format(local);
  }
}

/// AppBar action: opens the chat inbox, badge = total unread messages.
class ChatInboxButton extends StatefulWidget {
  const ChatInboxButton({super.key, required this.uid});
  final String uid;

  @override
  State<ChatInboxButton> createState() => _ChatInboxButtonState();
}

class _ChatInboxButtonState extends State<ChatInboxButton> {
  late Stream<int> _unread = ChatService().streamTotalUnread(widget.uid);

  @override
  void didUpdateWidget(ChatInboxButton old) {
    super.didUpdateWidget(old);
    if (old.uid != widget.uid) _unread = ChatService().streamTotalUnread(widget.uid);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<int>(
      stream: _unread,
      builder: (context, snap) {
        final count = snap.data ?? 0;
        final l = context.l10n;
        return IconButton(
          tooltip: count > 0
              ? '${l.t('chat.inboxTitle')}, ${l.t('chat.unreadCount', {'count': count})}'
              : l.t('chat.inboxTitle'),
          onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ChatInboxScreen())),
          icon: Badge(
            isLabelVisible: count > 0,
            label: Text(count > 99 ? '99+' : '$count'),
            child: const Icon(Icons.chat_bubble_outline),
          ),
        );
      },
    );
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
            Text(text, textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}
