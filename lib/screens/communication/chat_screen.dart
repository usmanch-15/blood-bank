import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../services/workflow_service.dart';
import '../../utils/feedback.dart';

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
            title: const Text('Report chat'),
            content: TextField(
              controller: controller,
              maxLength: 1000,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Reason'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, controller.text.trim()),
                child: const Text('Report'),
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
            title: const Text('Block this person?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Block'),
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

  String _day(DateTime d) {
    final n = DateTime.now();
    final a = DateTime(n.year, n.month, n.day);
    final b = DateTime(d.year, d.month, d.day);
    if (a == b) return 'Today';
    if (a.subtract(const Duration(days: 1)) == b) return 'Yesterday';
    return '${d.year}-${d.month}-${d.day}';
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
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
                    child: const Text('Share my phone number'),
                  ),
                  if (_blockedByMe)
                    const PopupMenuItem(
                      value: 'unblock',
                      child: Text('Unblock'),
                    )
                  else
                    PopupMenuItem(
                      value: 'block',
                      enabled: !_blockedByOther,
                      child: const Text('Block'),
                    ),
                  const PopupMenuItem(value: 'report', child: Text('Report')),
                ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (_readOnly)
            const MaterialBanner(
              content: Text(
                'This chat is read-only because the request is closed.',
              ),
              actions: [SizedBox.shrink()],
            ),
          if (_blocked)
            const MaterialBanner(
              content: Text('You blocked this user.'),
              actions: [SizedBox.shrink()],
            ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream:
                  _messages.orderBy('createdAt').limitToLast(30).snapshots(),
              builder: (c, s) {
                if (s.hasError) {
                  return Center(
                    child: TextButton(
                      onPressed: () => setState(() {}),
                      child: Text(AppLocalizations.of(context).retry),
                    ),
                  );
                }
                if (!s.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final docs = s.data!.docs;
                if (docs.isEmpty) {
                  return Center(
                    child: Text(AppLocalizations.of(context).noMessages),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  children:
                      docs.map((m) {
                        final d = m.data();
                        final t = (d['createdAt'] as Timestamp?)?.toDate();
                        final mine = d['senderId'] == uid;
                        final c = Theme.of(context).colorScheme;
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
                            t == null
                                ? null
                                : '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
                        return Column(
                          children: [
                            if (t != null)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: c.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    _day(t),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: c.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            Align(
                              alignment:
                                  mine
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.sizeOf(context).width * 0.76,
                                ),
                                child: Container(
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: bubbleColor,
                                    borderRadius: BorderRadius.only(
                                      topLeft: const Radius.circular(16),
                                      topRight: const Radius.circular(16),
                                      bottomLeft: Radius.circular(
                                        mine ? 16 : 4,
                                      ),
                                      bottomRight: Radius.circular(
                                        mine ? 4 : 16,
                                      ),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${d['body'] ?? ''}',
                                        style: TextStyle(
                                          color: textColor,
                                          fontSize: 15,
                                        ),
                                      ),
                                      if (timeLabel != null) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          timeLabel,
                                          style: TextStyle(
                                            color: textColor.withValues(
                                              alpha: 0.72,
                                            ),
                                            fontSize: 11,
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
                      }).toList(),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Text(
              'Share your phone number only if you agree.\nصرف رضامندی کی صورت میں فون نمبر شیئر کریں۔',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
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
                        hintText: 'Type a message…',
                        filled: true,
                        fillColor:
                            Theme.of(context).colorScheme.surfaceContainerLow,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide(
                            color: Theme.of(
                              context,
                            ).colorScheme.outlineVariant.withValues(alpha: 0.6),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed:
                        _sending || _readOnly || _blocked ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
