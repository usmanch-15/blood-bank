import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../constants/app_spacing.dart';
import '../../l10n/app_localizations.dart';
import '../../services/workflow_service.dart';
import '../../utils/feedback.dart';
import '../../widgets/dashboard_components.dart';
import '../../widgets/premium_states.dart';

class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String title;
  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.title,
  });
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _body = TextEditingController();
  bool _sending = false, _readOnly = false, _blocked = false, _preAccept = false;
  bool _blockedByMe = false, _blockedByOther = false;
  CollectionReference<Map<String, dynamic>> get _messages => FirebaseFirestore
      .instance
      .collection('conversations/${widget.conversationId}/messages');
  Future<bool> _call(
    String name,
    Map<String, dynamic> data, {
    bool silent = false,
  }) async {
    try {
      await WorkflowService.call(name, {
        'conversationId': widget.conversationId,
        ...data,
      });
      return true;
    } catch (e) {
      if (mounted && !silent) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(AppFeedback.message(e))));
      }
      return false;
    }
  }

  Future<void> _loadState() async {
    Map<String, dynamic> c;
    try {
      c =
          (await FirebaseFirestore.instance
                  .collection('conversations')
                  .doc(widget.conversationId)
                  .get())
              .data() ??
          {};
    } catch (_) {
      if (mounted) setState(() => _readOnly = true);
      return;
    }
    final rid = c['requestId']?.toString();
    if (rid == null) {
      return;
    }
    Map<String, dynamic> r;
    try {
      r = await WorkflowService.request(rid);
    } catch (_) {
      // Archived/revoked requests remain readable as chat history, but no
      // new message is enabled when request authorization cannot be checked.
      r = {'status': 'unavailable'};
    }
    if (mounted) {
      setState(() {
        _readOnly =
            ![
              'pending',
              'accepted',
              'partially_fulfilled',
            ].contains(r['status']);
        final uid = FirebaseAuth.instance.currentUser?.uid;
        _preAccept = c['preAccept'] == true;
        _blockedByOther = (c['blockedUserIds'] as List? ?? []).contains(uid);
        _blockedByMe = (c['blocks'] as Map? ?? {}).containsKey(uid);
        _blocked = _blockedByMe || _blockedByOther;
      });
    }
    await _call('markConversationRead', {}, silent: true);
  }

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _send() async {
    final text = _body.text.trim();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (text.isEmpty ||
        text.length > 2000 ||
        uid == null ||
        _sending ||
        _readOnly ||
        _blocked) {
      return;
    }
    setState(() => _sending = true);
    try {
      if (_preAccept) {
        await WorkflowService.call('sendPreAcceptMessage', {
          'conversationId': widget.conversationId,
          'body': text,
        });
        _body.clear();
      } else {
        final message = await _messages.add({
          'senderId': uid,
          'body': text,
          'createdAt': FieldValue.serverTimestamp(),
        });
        _body.clear();
        try {
          await WorkflowService.notifyChatMessage(
            conversationId: widget.conversationId,
            messageId: message.id,
          );
        } catch (e) {
          // Message is already saved in Firestore; notification failure should
          // not block the sender.
          debugPrint('Chat notification failed: $e');
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(AppFeedback.message(e))));
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
      }
    }
  }

  Future<void> _share() async {
    if (_readOnly || _blocked) return;
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (c) => AlertDialog(
            title: const Text('Share my phone number'),
            content: const Text(
              'Your number will be visible to the other person in this chat.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Confirm'),
              ),
            ],
          ),
    );
    if (ok == true) {
      await _call('sharePhoneNumber', {'confirm': true});
    }
  }

  Future<void> _report() async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder:
          (c) => AlertDialog(
            title: Text(dashboardText(context, 'Report chat', 'چیٹ رپورٹ کریں')),
            content: TextField(
              controller: controller,
              maxLength: 1000,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: dashboardText(context, 'Reason', 'وجہ'),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(AppLocalizations.of(context).cancelAction),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, controller.text.trim()),
                child: Text(dashboardText(context, 'Report', 'رپورٹ')),
              ),
            ],
          ),
    );
    controller.dispose();
    if (reason != null && reason.isNotEmpty) {
      await _call('reportConversation', {'reason': reason});
    }
  }

  Future<void> _block() async {
    final ok = await showDialog<bool>(
      context: context,
      builder:
          (c) => AlertDialog(
            title: Text(
              dashboardText(
                context,
                'Block this person?',
                'اس صارف کو بلاک کریں؟',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(AppLocalizations.of(context).cancelAction),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(dashboardText(context, 'Block', 'بلاک کریں')),
              ),
            ],
          ),
    );
    if (ok == true) {
      if (await _call('blockUser', {}) && mounted) {
        setState(() {
          _blockedByMe = true;
          _blocked = true;
        });
      }
    }
  }

  Future<void> _unblock() async {
    if (await _call('unblockUser', {}) && mounted) {
      setState(() {
        _blockedByMe = false;
        _blocked = _blockedByOther;
      });
    }
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  String _day(BuildContext context, DateTime d) {
    final n = DateTime.now();
    final a = DateTime(n.year, n.month, n.day);
    final b = DateTime(d.year, d.month, d.day);
    if (a == b) return dashboardText(context, 'Today', 'آج');
    if (a.subtract(const Duration(days: 1)) == b) {
      return dashboardText(context, 'Yesterday', 'کل');
    }
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final c = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'share') {
                _share();
              }
              if (v == 'report') {
                _report();
              }
              if (v == 'block') {
                _block();
              }
              if (v == 'unblock') {
                _unblock();
              }
            },
            itemBuilder:
                (_) => [
                  PopupMenuItem(
                    value: 'share',
                    enabled: !_readOnly && !_blocked,
                    child: Text(
                      dashboardText(
                        context,
                        'Share my phone number',
                        'اپنا فون نمبر شیئر کریں',
                      ),
                    ),
                  ),
                  if (_blockedByMe)
                    PopupMenuItem(
                      value: 'unblock',
                      child: Text(
                        dashboardText(context, 'Unblock', 'ان بلاک کریں'),
                      ),
                    )
                  else
                    PopupMenuItem(
                      value: 'block',
                      enabled: !_blockedByOther,
                      child: Text(dashboardText(context, 'Block', 'بلاک کریں')),
                    ),
                  PopupMenuItem(
                    value: 'report',
                    child: Text(dashboardText(context, 'Report', 'رپورٹ')),
                  ),
                ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (_readOnly)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: c.surfaceContainerHigh,
              child: Text(
                dashboardText(
                  context,
                  'This chat is read-only because the request is closed.',
                  'درخواست بند ہونے کی وجہ سے یہ چیٹ صرف پڑھنے کے لیے ہے۔',
                ),
                style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
              ),
            ),
          if (_blocked)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: c.errorContainer,
              child: Text(
                _blockedByMe
                    ? dashboardText(
                      context,
                      'You blocked this user.',
                      'آپ نے اس صارف کو بلاک کیا ہے۔',
                    )
                    : dashboardText(
                      context,
                      'Messaging is unavailable for this conversation.',
                      'اس گفتگو میں پیغام رسانی دستیاب نہیں ہے۔',
                    ),
                style: t.bodySmall?.copyWith(color: c.onErrorContainer),
              ),
            ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream:
                  _messages.orderBy('createdAt').limitToLast(30).snapshots(),
              builder: (context, s) {
                if (s.hasError) {
                  return PremiumErrorState(
                    onRetry: () => setState(() {}),
                    message: AppFeedback.message(s.error!),
                  );
                }
                if (!s.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: PremiumLoading(rows: 4),
                  );
                }
                final docs = s.data!.docs;
                if (docs.isEmpty) {
                  return PremiumEmptyState(
                    icon: Icons.chat_bubble_outline_rounded,
                    title: AppLocalizations.of(context).noMessages,
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final d = docs[index].data();
                    final createdAt = (d['createdAt'] as Timestamp?)?.toDate();
                    final prevAt =
                        index > 0
                            ? (docs[index - 1].data()['createdAt'] as Timestamp?)
                                ?.toDate()
                            : null;
                    final showDayHeader =
                        createdAt != null &&
                        (prevAt == null ||
                            _day(context, createdAt) != _day(context, prevAt));
                    final mine = d['senderId'] == uid;
                    final isPhoneShare = d['type'] == 'phone_share';
                    final bubbleColor =
                        isPhoneShare
                            ? c.surfaceContainerHighest
                            : mine
                            ? c.primary
                            : c.surfaceContainerHigh;
                    final textColor =
                        isPhoneShare
                            ? c.onSurface
                            : mine
                            ? c.onPrimary
                            : c.onSurface;
                    final timeLabel =
                        createdAt == null
                            ? null
                            : '${createdAt.hour}:${createdAt.minute.toString().padLeft(2, '0')}';
                    return Column(
                      children: [
                        if (showDayHeader)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: c.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: c.outlineVariant.withValues(alpha: .5),
                                ),
                              ),
                              child: Text(
                                _day(context, createdAt),
                                style: t.labelSmall?.copyWith(
                                  color: c.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        Align(
                          alignment:
                              mine
                                  ? AlignmentDirectional.centerEnd
                                  : AlignmentDirectional.centerStart,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth:
                                  MediaQuery.sizeOf(context).width * 0.78,
                            ),
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 3),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: bubbleColor,
                                borderRadius: BorderRadiusDirectional.only(
                                  topStart: const Radius.circular(16),
                                  topEnd: const Radius.circular(16),
                                  bottomStart: Radius.circular(mine ? 16 : 4),
                                  bottomEnd: Radius.circular(mine ? 4 : 16),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${d['body'] ?? ''}',
                                    style: t.bodyMedium?.copyWith(
                                      color: textColor,
                                      height: 1.35,
                                    ),
                                  ),
                                  if (timeLabel != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      timeLabel,
                                      style: t.labelSmall?.copyWith(
                                        color: textColor.withValues(
                                          alpha: 0.75,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              dashboardText(
                context,
                'Share your phone number only if you agree.',
                'صرف رضامندی کی صورت میں فون نمبر شیئر کریں۔',
              ),
              textAlign: TextAlign.center,
              style: t.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: GlassSurface(
                borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs + 2,
                  AppSpacing.xs + 2,
                  AppSpacing.xs + 2,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _body,
                        enabled: !_readOnly && !_blocked,
                        maxLength: 2000,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: dashboardText(
                            context,
                            'Type a message…',
                            'پیغام لکھیں…',
                          ),
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                            vertical: AppSpacing.sm + 2,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    SizedBox(
                      width: AppSpacing.huge,
                      height: AppSpacing.huge,
                      child: IconButton.filled(
                        onPressed:
                            _sending || _readOnly || _blocked ? null : _send,
                        tooltip: dashboardText(context, 'Send', 'بھیجیں'),
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
