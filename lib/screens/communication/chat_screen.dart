import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:url_launcher/url_launcher.dart';

import '../../constants/app_colors.dart';
import '../../models/conversation_model.dart';
import '../../services/chat_service.dart';
import '../../services/functions_service.dart';
import '../requests/request_tracking_screen.dart';
import 'chat_text.dart';
import 'voice_call_screen.dart';
import '../../l10n/app_localizations.dart';

/// Private chat between a requester and one committed donor (spec 6.6).
/// Read-only once closed or blocked; phone sharing, call, block and report
/// live in the overflow menu. Text and photo messages, seen ticks and a
/// "typing…" indicator (typing pings at most every 3 s, shown for 6 s).
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.conversationId, this.chat});

  final String conversationId;

  /// Injectable for tests.
  final ChatService? chat;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

enum _MenuAction {
  voiceCall,
  call,
  sharePhone,
  block,
  unblock,
  report,
  viewRequest,
}

class _ChatScreenState extends State<ChatScreen> {
  late final ChatService _chat = widget.chat ?? ChatService();
  late final Stream<ConversationModel?> _conversation = _chat
      .streamConversation(widget.conversationId);
  late final Stream<List<ChatMessage>> _messages = _chat.streamMessages(
    widget.conversationId,
  );
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final String _me = FirebaseAuth.instance.currentUser?.uid ?? '';

  bool _sending = false;
  bool _sendingPhoto = false;
  bool _marking = false;
  bool _busy = false;
  int _lastCount = 0;
  final TypingThrottle _typingThrottle = TypingThrottle();
  Timer? _typingRefresh;

  @override
  void initState() {
    super.initState();
    // Re-evaluates the 6 s "typing…" window without new snapshots.
    _typingRefresh = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _typingRefresh?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onTyping(String text) {
    if (text.trim().isEmpty || _me.isEmpty) return;
    if (_typingThrottle.shouldPing(DateTime.now())) {
      unawaited(_chat.setTyping(widget.conversationId, _me));
    }
  }

  Future<void> _sendPhoto(ImageSource source) async {
    if (_sendingPhoto) return;
    final l = context.l10n;
    XFile? file;
    try {
      file = await ImagePicker()
          .pickImage(source: source, maxWidth: 1600, imageQuality: 75);
    } catch (_) {
      _snack(l.t('common.error'));
      return;
    }
    if (file == null || !mounted) return;
    setState(() => _sendingPhoto = true);
    try {
      final bytes = await file.readAsBytes();
      await _chat.sendImage(widget.conversationId, _me, bytes);
      _typingThrottle.reset();
    } on ServerActionException catch (e) {
      if (mounted) _snack(context.l10n.m(e.message));
    } catch (_) {
      if (mounted) _snack(context.l10n.t('common.error'));
    } finally {
      if (mounted) setState(() => _sendingPhoto = false);
    }
  }

  Future<void> _pickPhotoSource() async {
    final l = context.l10n;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(l.t('chat.photoGallery')),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(l.t('chat.photoCamera')),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source != null) await _sendPhoto(source);
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Clears my unread counter whenever the open chat has unread messages.
  void _maybeMarkRead(ConversationModel c) {
    if (_marking || c.unreadFor(_me) == 0) return;
    _marking = true;
    _chat
        .markRead(c.id)
        .catchError((_) {})
        .whenComplete(() => _marking = false);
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
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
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
      _typingThrottle.reset();
    } on ServerActionException catch (e) {
      if (mounted) _snack(context.l10n.m(e.message));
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
      if (mounted) _snack(context.l10n.m(e.message));
    } catch (_) {
      if (mounted) _snack(context.l10n.t('common.error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(
    String title,
    String body,
    String action, {
    bool destructive = false,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(ctx.l10n.t('common.cancel')),
          ),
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
    final l = context.l10n;
    final name = l.m(c.otherName(_me));
    switch (a) {
      case _MenuAction.voiceCall:
        await startVoiceCall(
          context,
          requestId: c.requestId,
          calleeId: c.otherUid(_me),
          calleeName: name,
        );
      case _MenuAction.call:
        final phone = c.otherSharedPhone(_me);
        if (phone == null) return;
        final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
        if (!ok) _snack(l.t('chat.dialerFailed'));
      case _MenuAction.sharePhone:
        if (!await _confirm(
          l.t('chat.shareTitle'),
          l.t('chat.shareBody', {'name': name}),
          l.t('chat.shareAction'),
        )) {
          return;
        }
        await _run(() async {
          final shared = await _chat.sharePhoneNumber(c.id);
          if (!shared) {
            throw ServerActionException('ok', l.t('chat.alreadyShared'));
          }
        }, l.t('chat.shared'));
      case _MenuAction.block:
        if (!await _confirm(
          l.t('chat.blockTitle', {'name': name}),
          l.t('chat.blockBody'),
          l.t('chat.block'),
          destructive: true,
        )) {
          return;
        }
        await _run(
          () => _chat.block(c.id),
          l.t('chat.blocked', {'name': name}),
        );
      case _MenuAction.unblock:
        await _run(
          () => _chat.unblock(c.id),
          l.t('chat.unblocked', {'name': name}),
        );
      case _MenuAction.report:
        final result = await showDialog<(String, String)>(
          context: context,
          builder: (_) => _ReportDialog(name: name),
        );
        if (result == null) return;
        await _run(
          () => _chat.report(c.id, reason: result.$1, details: result.$2),
          l.t('chat.reportSent'),
        );
      case _MenuAction.viewRequest:
        if (!mounted) return;
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RequestTrackingScreen(requestId: c.requestId),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ConversationModel?>(
      stream: _conversation,
      builder: (context, snap) {
        final c = snap.data;
        final l = context.l10n;
        if (snap.hasError) {
          return _scaffold(
            _Centered(
              icon: Icons.error_outline,
              text: l.t('chat.loadOneFailed'),
            ),
          );
        }
        if (c == null) {
          return _scaffold(
            snap.connectionState == ConnectionState.waiting
                ? const Center(child: CircularProgressIndicator())
                : _Centered(
                    icon: Icons.chat_bubble_outline,
                    text: l.t('chat.notAvailable'),
                  ),
          );
        }
        _maybeMarkRead(c);
        return Scaffold(
          appBar: AppBar(
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.m(c.otherName(_me)), overflow: TextOverflow.ellipsis),
                if (c.isOtherTyping(_me, DateTime.now()))
                  Text(
                    l.t('chat.typing'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.normal,
                      fontStyle: FontStyle.italic,
                    ),
                  )
                else
                Text(
                  [
                    if (c.preAccept) l.t('chat.notAcceptedYetTitle'),
                    if (c.requestBloodGroup.isNotEmpty)
                      l.t('chat.groupRequest', {'group': c.requestBloodGroup}),
                    if (c.hospitalName.isNotEmpty) c.hospitalName,
                  ].join(' · '),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.normal,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            actions: [
              // In-app voice call (Agora); the phone dialer stays in the menu.
              if (c.sendBlockedReason(_me) == null)
                IconButton(
                  tooltip: l.t('call.voiceCall'),
                  icon: const Icon(Icons.call),
                  onPressed: () => _onMenu(_MenuAction.voiceCall, c),
                ),
              PopupMenuButton<_MenuAction>(
                tooltip: l.t('common.more'),
                enabled: !_busy,
                onSelected: (a) => _onMenu(a, c),
                itemBuilder: (_) => [
                  if (c.otherSharedPhone(_me) != null)
                    PopupMenuItem(
                      value: _MenuAction.call,
                      child: Text(
                        l.t('chat.callPhone', {
                          'phone': c.otherSharedPhone(_me),
                        }),
                      ),
                    ),
                  if (!c.iSharedPhone(_me) && c.sendBlockedReason(_me) == null)
                    PopupMenuItem(
                      value: _MenuAction.sharePhone,
                      child: Text(l.t('chat.shareMenu')),
                    ),
                  if (c.blockedByMe(_me))
                    PopupMenuItem(
                      value: _MenuAction.unblock,
                      child: Text(l.t('chat.unblock')),
                    )
                  else
                    PopupMenuItem(
                      value: _MenuAction.block,
                      child: Text(l.t('chat.block')),
                    ),
                  PopupMenuItem(
                    value: _MenuAction.report,
                    child: Text(l.t('chat.report')),
                  ),
                  PopupMenuItem(
                    value: _MenuAction.viewRequest,
                    child: Text(l.t('chat.viewRequest')),
                  ),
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

  Widget _scaffold(Widget body) => Scaffold(
    appBar: AppBar(title: Text(context.l10n.t('chat.open'))),
    body: body,
  );

  Widget _messageList(ConversationModel c) {
    return StreamBuilder<List<ChatMessage>>(
      stream: _messages,
      builder: (context, snap) {
        if (snap.hasError) {
          return _Centered(
            icon: Icons.error_outline,
            text: context.l10n.t('chat.messagesFailed'),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final msgs = snap.data!;
        _autoScroll(msgs);
        if (msgs.isEmpty) {
          return _Centered(
            icon: Icons.forum_outlined,
            text: context.l10n.t('chat.sayHello', {
              'name': context.l10n.m(c.otherName(_me)),
            }),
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
              imageUrl: _chat.imageUrl,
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
              const ExcludeSemantics(
                child: Icon(
                  Icons.lock_outline,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.l10n.m(reason),
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: context.l10n.t('chat.attachPhoto'),
              onPressed: _sendingPhoto || _sending ? null : _pickPhotoSource,
              icon: _sendingPhoto
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        semanticsLabel: context.l10n.t('chat.photoSending'),
                      ),
                    )
                  : const Icon(Icons.photo_camera_outlined),
            ),
            Expanded(
              child: TextField(
                controller: _input,
                onChanged: _onTyping,
                minLines: 1,
                maxLines: 5,
                maxLength: maxChatMessageLength,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: context.l10n.t('chat.messageLabel'),
                  counterText: '',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _send(),
              ),
            ),
            const SizedBox(width: 4),
            IconButton.filled(
              tooltip: context.l10n.t('common.send'),
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.mine,
    required this.imageUrl,
    this.tick,
    this.onCall,
  });

  final ChatMessage message;
  final Future<String> Function(String path) imageUrl;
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
          child: Text(
            chatMessageText(context.l10n, m),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    final bg = mine ? AppColors.primaryRed : AppColors.backgroundLight;
    final fg = mine ? Colors.white : AppColors.textPrimary;
    final l = context.l10n;
    final time = m.createdAt == null
        ? ''
        : DateFormat('h:mm a', l.localeName).format(m.createdAt!.toLocal());
    Widget content;
    if (m.type == ChatMessageType.phoneShare) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.t(mine ? 'chat.youSharedPhone' : 'chat.theySharedPhone'),
            style: TextStyle(color: fg, fontSize: 12),
          ),
          const SizedBox(height: 2),
          Text(
            m.text,
            textDirection: TextDirection.ltr,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w600,
              fontSize: 16,
            ),
          ),
          if (onCall != null)
            TextButton.icon(
              onPressed: onCall,
              icon: const Icon(Icons.call, size: 18),
              label: Text(l.t('common.call')),
            ),
        ],
      );
    } else if (m.type == ChatMessageType.image) {
      content = _ChatImage(path: m.imagePath, imageUrl: imageUrl);
    } else {
      content = Text(m.text, style: TextStyle(color: fg, fontSize: 15));
    }
    return Align(
      alignment: mine
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 10, 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(14),
              topEnd: const Radius.circular(14),
              bottomStart: Radius.circular(mine ? 14 : 4),
              bottomEnd: Radius.circular(mine ? 4 : 14),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: content,
              ),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    time,
                    style: TextStyle(
                      fontSize: 11,
                      color: fg.withValues(alpha: 0.9),
                    ),
                  ),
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

/// A chat photo: resolves the Storage download URL (participants only), shows
/// a thumbnail and opens a zoomable full-screen view on tap.
class _ChatImage extends StatefulWidget {
  const _ChatImage({required this.path, required this.imageUrl});
  final String path;
  final Future<String> Function(String path) imageUrl;

  @override
  State<_ChatImage> createState() => _ChatImageState();
}

class _ChatImageState extends State<_ChatImage> {
  late final Future<String> _url = widget.imageUrl(widget.path);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    Widget failed() => SizedBox(
          width: 200,
          height: 120,
          child: Center(
            child: Text(l.t('chat.photoFailed'), textAlign: TextAlign.center),
          ),
        );
    return FutureBuilder<String>(
      future: _url,
      builder: (context, snap) {
        if (snap.hasError) return failed();
        if (!snap.hasData) {
          return const SizedBox(
            width: 200,
            height: 150,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final url = snap.data!;
        return Semantics(
          button: true,
          label: l.t('chat.photoOpen'),
          child: InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => Scaffold(
                backgroundColor: Colors.black,
                appBar: AppBar(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  title: Text(l.t('chat.photoLabel')),
                ),
                body: Center(
                  child: InteractiveViewer(child: Image.network(url)),
                ),
              ),
            )),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                url,
                width: 220,
                fit: BoxFit.cover,
                semanticLabel: l.t('chat.photoLabel'),
                errorBuilder: (_, _, _) => failed(),
                loadingBuilder: (_, child, progress) => progress == null
                    ? child
                    : const SizedBox(
                        width: 220,
                        height: 150,
                        child: Center(child: CircularProgressIndicator()),
                      ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TickIcon extends StatelessWidget {
  const _TickIcon({required this.tick, required this.color});
  final MessageTick tick;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    switch (tick) {
      case MessageTick.pending:
        return Icon(
          Icons.schedule,
          size: 14,
          color: color.withValues(alpha: 0.75),
          semanticLabel: l.t('chat.tick.sending'),
        );
      case MessageTick.sent:
        return Icon(
          Icons.done,
          size: 15,
          color: color.withValues(alpha: 0.75),
          semanticLabel: l.t('chat.tick.sent'),
        );
      case MessageTick.seen:
        return Icon(
          Icons.done_all,
          size: 15,
          color: color,
          semanticLabel: l.t('chat.tick.seen'),
        );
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
    final l = context.l10n;
    return AlertDialog(
      title: Text(l.t('chat.reportTitle', {'name': widget.name})),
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
                      title: Text(l.t('chat.reason.${e.key}')),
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
              decoration: InputDecoration(
                labelText: l.t('chat.reportDetails'),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.t('common.cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, (_reason, _details.text)),
          child: Text(l.t('chat.sendReport')),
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
            ExcludeSemantics(
              child: Icon(icon, size: 48, color: AppColors.textLight),
            ),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
