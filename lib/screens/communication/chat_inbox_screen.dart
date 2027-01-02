import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/chat_conversation.dart';
import '../../services/chat_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';
import 'call_history_screen.dart';
import 'chat_screen.dart';

class ChatInboxScreen extends StatefulWidget {
  const ChatInboxScreen({super.key});

  @override
  State<ChatInboxScreen> createState() => _ChatInboxScreenState();
}

class _ChatInboxScreenState extends State<ChatInboxScreen> {
  late String? _uid;
  late Stream<List<ChatConversation>> _inbox;

  @override
  void initState() {
    super.initState();
    _uid = FirebaseAuth.instance.currentUser?.uid;
    _subscribe();
  }

  void _subscribe() {
    final uid = _uid;
    _inbox =
        uid == null ? const Stream.empty() : ChatService().streamInbox(uid);
  }

  String _date(DateTime? date) {
    if (date == null) return '';
    final now = DateTime.now();
    if (date.year == now.year &&
        date.month == now.month &&
        date.day == now.day) {
      return '${date.hour}:${date.minute.toString().padLeft(2, '0')}';
    }
    return '${date.month}/${date.day}/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    return Scaffold(
      appBar: AppBar(
        title: Text(_text(context, 'Chats', 'گفتگوئیں')),
        actions: [
          IconButton(
            tooltip: _text(context, 'Call history', 'کال کی تاریخ'),
            onPressed:
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CallHistoryScreen(),
                  ),
                ),
            icon: const Icon(Icons.call_rounded),
          ),
        ],
      ),
      body: AmbientBackdrop(
        child:
            uid == null
              ? Center(
                child: Text(
                  _text(
                    context,
                    'Sign in to view chats.',
                    'چیٹس دیکھنے کے لیے سائن اِن کریں۔',
                  ),
                ),
              )
              : StreamBuilder<List<ChatConversation>>(
                stream: _inbox,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return PremiumErrorState(
                      message: AppFeedback.message(snapshot.error!),
                      onRetry: () => setState(_subscribe),
                    );
                  }
                  if (!snapshot.hasData) {
                    return Padding(
                      padding: dashboardInsets(context),
                      child: const PremiumLoading(rows: 4),
                    );
                  }
                  final conversations = snapshot.data!;
                  if (conversations.isEmpty) {
                    return PremiumEmptyState(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: _text(
                        context,
                        'Your accepted donation conversations will appear here.',
                        'منظور شدہ عطیات کی گفتگو یہاں نظر آئے گی۔',
                      ),
                    );
                  }
                  final c = Theme.of(context).colorScheme;
                  final t = Theme.of(context).textTheme;
                  return ListView.builder(
                    padding: dashboardInsets(context),
                    itemCount: conversations.length,
                    itemBuilder: (context, index) {
                      final conversation = conversations[index];
                      final unread = conversation.unreadFor(uid);
                      final title = conversation.otherName(uid);
                      return DashboardPanel(
                        tint:
                            unread > 0
                                ? c.primaryContainer.withValues(alpha: 0.24)
                                : null,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap:
                              () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder:
                                      (_) => ChatScreen(
                                        conversationId: conversation.id,
                                        title: title,
                                      ),
                                ),
                              ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor:
                                    unread > 0
                                        ? c.primary
                                        : c.primaryContainer,
                                child: Text(
                                  title.isEmpty
                                      ? '?'
                                      : title.substring(0, 1).toUpperCase(),
                                  style: TextStyle(
                                    color:
                                        unread > 0
                                            ? c.onPrimary
                                            : c.onPrimaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.titleSmall?.copyWith(
                                        fontWeight:
                                            unread > 0
                                                ? FontWeight.w800
                                                : FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      conversation.lastMessage.isEmpty
                                          ? _text(
                                            context,
                                            'Open conversation',
                                            'گفتگو کھولیں',
                                          )
                                          : conversation.lastMessage,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: t.bodySmall?.copyWith(
                                        color: c.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    _date(conversation.updatedAt),
                                    style: t.labelSmall?.copyWith(
                                      color: c.onSurfaceVariant,
                                    ),
                                  ),
                                  if (unread > 0) ...[
                                    const SizedBox(height: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: c.primary,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        unread > 99 ? '99+' : '$unread',
                                        style: t.labelSmall?.copyWith(
                                          color: c.onPrimary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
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

class ChatInboxButton extends StatefulWidget {
  const ChatInboxButton({
    super.key,
    required this.uid,
    required this.onPressed,
  });

  final String? uid;
  final VoidCallback onPressed;

  @override
  State<ChatInboxButton> createState() => _ChatInboxButtonState();
}

class _ChatInboxButtonState extends State<ChatInboxButton> {
  Stream<int>? _unread;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  @override
  void didUpdateWidget(covariant ChatInboxButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) _subscribe();
  }

  void _subscribe() {
    final uid = widget.uid;
    _unread = uid == null ? null : ChatService().streamTotalUnread(uid);
  }

  @override
  Widget build(BuildContext context) {
    final label = _text(context, 'Chats', 'گفتگوئیں');
    final unreadStream = _unread;
    if (unreadStream == null) {
      return IconButton(
        tooltip: label,
        onPressed: widget.onPressed,
        icon: const Icon(Icons.chat_bubble_outline),
      );
    }
    return StreamBuilder<int>(
      stream: unreadStream,
      builder: (context, snapshot) {
        final unread = snapshot.data ?? 0;
        return IconButton(
          tooltip: label,
          onPressed: widget.onPressed,
          icon: Badge(
            isLabelVisible: unread > 0 || snapshot.hasError,
            label: Text(
              snapshot.hasError
                  ? '!'
                  : unread > 99
                  ? '99+'
                  : '$unread',
            ),
            child: const Icon(Icons.chat_bubble_outline),
          ),
        );
      },
    );
  }
}

String _text(BuildContext context, String english, String urdu) =>
    AppLocalizations.of(context).locale.languageCode == 'ur' ? urdu : english;
