import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants/app_colors.dart';
import '../../models/conversation_model.dart';
import '../../services/chat_service.dart';
import '../../services/functions_service.dart';
import '../requests/request_tracking_screen.dart';
import 'voice_call_screen.dart';

/// Private chat between a requester and one committed donor (spec 6.6).
/// Read-only once closed or blocked; phone sharing, call, block and report
/// live in the overflow menu.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.conversationId, this.chat});

  final String conversationId;

  /// Injectable for tests.
  final ChatService? chat;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

enum _MenuAction { voiceCall, call, sharePhone, block, unblock, report, viewRequest }

class _ChatScreenState extends State<ChatScreen> {
  late final ChatService _chat = widget.chat ?? ChatService();
  late final Stream<ConversationModel?> _conversation =
      _chat.streamConversation(widget.conversationId);
  late final Stream<List<ChatMessage>> _messages =
      _chat.streamMessages(widget.conversationId);
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final String _me = FirebaseAuth.instance.currentUser?.uid ?? '';

  bool _sending = false;
  bool _marking = false;
  bool _busy = false;
  int _lastCount = 0;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Clears my unread counter whenever the open chat has unread messages.
  void _maybeMarkRead(ConversationModel c) {
    if (_marking || c.unreadFor(_me) == 0) return;
    _marking = true;
    _chat.markRead(c.id).catchError((_) {}).whenComplete(() => _marking = false);
  }

  /// The list is reversed (newest at offset 0); keep the newest in view when
  /// a message arrives and the user is near the bottom or sent it.
  void _autoScroll(List<ChatMessage> msgs) {
    if (msgs.length == _lastCount) return;
    final mine = msgs.isNotEmpty && msgs.last.senderId == _me;
    _lastCount = msgs.length;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      if (mine || _scroll.offset < 300) {
        _scroll.animateTo(0,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _chat.sendText(widget.conversationId, _me, text);
      _input.clear();
    } on ServerActionException catch (e) {
      _snack(e.message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      _snack(success);
    } on ServerActionException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String body, String action,
      {bool destructive = false}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(backgroundColor: AppColors.error)
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _onMenu(_MenuAction a, ConversationModel c) async {
    final name = c.otherName(_me);
    switch (a) {
      case _MenuAction.voiceCall:
        await startVoiceCall(context,
            requestId: c.requestId, calleeId: c.otherUid(_me), calleeName: name);
      case _MenuAction.call:
        final phone = c.otherSharedPhone(_me);
        if (phone == null) return;
        final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
        if (!ok) _snack('Could not open the dialer.');
      case _MenuAction.sharePhone:
        if (!await _confirm(
            'Share your phone number?',
            '$name will see your phone number in this chat and can call you. '
                'This cannot be undone.',
            'Share')) {
          return;
        }
        await _run(() async {
          final shared = await _chat.sharePhoneNumber(c.id);
          if (!shared) throw ServerActionException('ok', 'Your number is already shared.');
        }, 'Phone number shared.');
      case _MenuAction.block:
        if (!await _confirm(
            'Block $name?',
            'Neither of you will be able to send messages in this chat until you unblock.',
            'Block',
            destructive: true)) {
          return;
        }
        await _run(() => _chat.block(c.id), '$name blocked.');
      case _MenuAction.unblock:
        await _run(() => _chat.unblock(c.id), '$name unblocked.');
      case _MenuAction.report:
        final result = await showDialog<(String, String)>(
          context: context,
          builder: (_) => _ReportDialog(name: name),
        );
        if (result == null) return;
        await _run(
            () => _chat.report(c.id, reason: result.$1, details: result.$2),
            'Report sent. Our team will review it.');
      case _MenuAction.viewRequest:
        if (!mounted) return;
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => RequestTrackingScreen(requestId: c.requestId)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ConversationModel?>(
      stream: _conversation,
      builder: (context, snap) {
        final c = snap.data;
        if (snap.hasError) {
          return _scaffold(const _Centered(
              icon: Icons.error_outline, text: 'Could not load this chat.'));
        }
        if (c == null) {
          return _scaffold(snap.connectionState == ConnectionState.waiting
              ? const Center(child: CircularProgressIndicator())
              : const _Centered(
                  icon: Icons.chat_bubble_outline,
                  text: 'This chat is not available yet. It opens once a donor accepts the request.'));
        }
        _maybeMarkRead(c);
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.otherName(_me), overflow: TextOverflow.ellipsis),
                Text(
                  [
                    if (c.preAccept) 'Not accepted yet',
                    if (c.requestBloodGroup.isNotEmpty) '${c.requestBloodGroup} request',
                    if (c.hospitalName.isNotEmpty) c.hospitalName,
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            actions: [
              // In-app voice call (Agora); the phone dialer stays in the menu.
              if (c.sendBlockedReason(_me) == null)
                IconButton(
                  tooltip: 'Voice call',
                  icon: const Icon(Icons.call),
                  onPressed: () => _onMenu(_MenuAction.voiceCall, c),
                ),
              PopupMenuButton<_MenuAction>(
                enabled: !_busy,
                onSelected: (a) => _onMenu(a, c),
                itemBuilder: (_) => [
                  if (c.otherSharedPhone(_me) != null)
                    PopupMenuItem(
                        value: _MenuAction.call,
                        child: Text('Call ${c.otherSharedPhone(_me)} (phone)')),
                  if (!c.iSharedPhone(_me) && c.sendBlockedReason(_me) == null)
                    const PopupMenuItem(
                        value: _MenuAction.sharePhone, child: Text('Share my phone number')),
                  if (c.blockedByMe(_me))
                    const PopupMenuItem(value: _MenuAction.unblock, child: Text('Unblock'))
                  else
                    const PopupMenuItem(value: _MenuAction.block, child: Text('Block')),
                  const PopupMenuItem(value: _MenuAction.report, child: Text('Report')),
                  const PopupMenuItem(value: _MenuAction.viewRequest, child: Text('View request')),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              Expanded(child: _messageList(c)),
              _composer(c),
            ],
          ),
        );
      },
    );
  }

  Widget _scaffold(Widget body) =>
      Scaffold(appBar: AppBar(title: const Text('Chat')), body: body);

  Widget _messageList(ConversationModel c) {
    return StreamBuilder<List<ChatMessage>>(
      stream: _messages,
      builder: (context, snap) {
        if (snap.hasError) {
          return const _Centered(icon: Icons.error_outline, text: 'Could not load messages.');
        }
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final msgs = snap.data!;
        _autoScroll(msgs);
        if (msgs.isEmpty) {
          return _Centered(
            icon: Icons.forum_outlined,
            text: 'Say hello to ${c.otherName(_me)}. Coordinate the donation here; '
                'tap the phone icon for an in-app voice call (your number stays private).',
          );
        }
        return ListView.builder(
          controller: _scroll,
          reverse: true,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          itemCount: msgs.length,
          itemBuilder: (_, i) {
            final m = msgs[msgs.length - 1 - i];
            return _MessageBubble(
              message: m,
              mine: m.senderId == _me,
              tick: m.senderId == _me ? tickFor(m, c, _me) : null,
              onCall: m.type == ChatMessageType.phoneShare && m.senderId != _me
                  ? () => launchUrl(Uri(scheme: 'tel', path: m.text))
                  : null,
            );
          },
        );
      },
    );
  }

  Widget _composer(ConversationModel c) {
    final reason = c.sendBlockedReason(_me);
    if (reason != null) {
      return SafeArea(
        top: false,
        child: Container(
          width: double.infinity,
          color: AppColors.backgroundLight,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.lock_outline, size: 18, color: AppColors.textSecondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(reason,
                    style: const TextStyle(color: AppColors.textSecondary)),
              ),
            ],
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 5,
                maxLength: maxChatMessageLength,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Message',
                  counterText: '',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 4),
            IconButton.filled(
              tooltip: 'Send',
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.mine, this.tick, this.onCall});

  final ChatMessage message;
  final bool mine;
  final MessageTick? tick;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    final m = message;
    if (m.type == ChatMessageType.system) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Text(m.text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
        ),
      );
    }
    final bg = mine ? AppColors.primaryRed : AppColors.backgroundLight;
    final fg = mine ? Colors.white : AppColors.textPrimary;
    final time = m.createdAt == null ? '' : DateFormat('h:mm a').format(m.createdAt!.toLocal());
    Widget content;
    if (m.type == ChatMessageType.phoneShare) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(mine ? 'You shared your phone number' : 'Shared their phone number',
              style: TextStyle(color: fg, fontSize: 12)),
          const SizedBox(height: 2),
          Text(m.text, style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 16)),
          if (onCall != null)
            TextButton.icon(
              onPressed: onCall,
              icon: const Icon(Icons.call, size: 18),
              label: const Text('Call'),
            ),
        ],
      );
    } else {
      content = Text(m.text, style: TextStyle(color: fg, fontSize: 15));
    }
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(14),
              topRight: const Radius.circular(14),
              bottomLeft: Radius.circular(mine ? 14 : 4),
              bottomRight: Radius.circular(mine ? 4 : 14),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(alignment: Alignment.centerLeft, child: content),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(time, style: TextStyle(fontSize: 11, color: fg.withValues(alpha: 0.75))),
                  if (tick != null) ...[
                    const SizedBox(width: 4),
                    _TickIcon(tick: tick!, color: fg),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TickIcon extends StatelessWidget {
  const _TickIcon({required this.tick, required this.color});
  final MessageTick tick;
  final Color color;

  @override
  Widget build(BuildContext context) {
    switch (tick) {
      case MessageTick.pending:
        return Icon(Icons.schedule, size: 14, color: color.withValues(alpha: 0.75), semanticLabel: 'Sending');
      case MessageTick.sent:
        return Icon(Icons.done, size: 15, color: color.withValues(alpha: 0.75), semanticLabel: 'Sent');
      case MessageTick.seen:
        return Icon(Icons.done_all, size: 15, color: color, semanticLabel: 'Seen');
    }
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.name});
  final String name;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  String _reason = 'harassment';
  final _details = TextEditingController();

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Report ${widget.name}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioGroup<String>(
              groupValue: _reason,
              onChanged: (v) => setState(() => _reason = v ?? _reason),
              child: Column(
                children: [
                  for (final e in chatReportReasons.entries)
                    RadioListTile<String>(
                      value: e.key,
                      title: Text(e.value),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
            TextField(
              controller: _details,
              maxLength: 2000,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Details (optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(context, (_reason, _details.text)),
          child: const Text('Send report'),
        ),
      ],
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.icon, required this.text});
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
            Icon(icon, size: 48, color: AppColors.textLight),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}
