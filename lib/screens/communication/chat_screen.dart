import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../constants/app_spacing.dart';
import '../../l10n/app_localizations.dart';
import '../../services/workflow_service.dart';
import '../../utils/feedback.dart';
import '../../utils/phone_launcher.dart';
import '../../widgets/dashboard_components.dart';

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
  final _scrollController = ScrollController();
  final List<_PendingChatMessage> _pendingMessages = [];
  bool _sending = false, _readOnly = false, _blocked = false;
  bool _loadingState = true;
  bool _markingRead = false;
  String? _stateError;
  String? _chatTitle;
  CollectionReference<Map<String, dynamic>> get _messages => FirebaseFirestore
      .instance
      .collection('conversations/${widget.conversationId}/messages');
  Future<bool> _call(String name, Map<String, dynamic> data) async {
    try {
      await WorkflowService.call(name, {
        'conversationId': widget.conversationId,
        ...data,
      });
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(AppFeedback.message(error))));
      }
      return false;
    }
  }

  Future<void> _loadState() async {
    if (mounted) {
      setState(() {
        _loadingState = true;
        _stateError = null;
      });
    }
    try {
      final c =
          (await FirebaseFirestore.instance
                  .collection('conversations')
                  .doc(widget.conversationId)
                  .get())
              .data();
      final rid = c?['requestId']?.toString();
      if (c == null || rid == null || rid.isEmpty) {
        throw StateError('This conversation is unavailable.');
      }
      final r = await WorkflowService.request(rid);
      final details = await WorkflowService.call('getChatDetails', {
        'conversationId': widget.conversationId,
      });
      if (!mounted) return;
      final uid = FirebaseAuth.instance.currentUser?.uid;
      final blocks = Map<String, dynamic>.from(c['blocks'] as Map? ?? {});
      final donorName = '${details['donorFirstName'] ?? ''}'.trim();
      final donorGroup = '${details['donorBloodGroup'] ?? ''}'.trim();
      setState(() {
        _chatTitle = [
          if (donorName.isNotEmpty) donorName,
          if (donorGroup.isNotEmpty) donorGroup,
        ].join(' • ');
        _readOnly =
            ![
              'pending',
              'accepted',
              'partially_fulfilled',
            ].contains(r['status']);
        _blocked =
            (c['blockedUserIds'] as List? ?? []).contains(uid) ||
            (uid != null && blocks.containsKey(uid));
        _stateError = null;
        _loadingState = false;
      });
      await _call('markConversationRead', {});
    } catch (error) {
      if (mounted) {
        setState(() {
          _readOnly = true;
          _stateError = AppFeedback.message(error);
          _loadingState = false;
        });
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Future<void> _send([_PendingChatMessage? queued]) async {
    final text = queued?.body ?? _body.text.trim();
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (text.isEmpty ||
        text.length > 2000 ||
        uid == null ||
        _sending ||
        _readOnly ||
        _blocked) {
      return;
    }
    await AppFeedback.selectionHaptic();
    if (!mounted) return;
    setState(() => _sending = true);
    final pending =
        queued ?? _PendingChatMessage(id: _messages.doc().id, body: text);
    try {
      await WorkflowService.call('sendChatMessage', {
        'conversationId': widget.conversationId,
        'messageId': pending.id,
        'body': text,
      });
      if (queued != null) {
        _pendingMessages.removeWhere((message) => message.id == queued.id);
      } else {
        _body.clear();
      }
    } catch (error) {
      if (queued == null) {
        _pendingMessages.add(pending);
        _body.clear();
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              dashboardText(
                context,
                'Message is queued and could not be sent. Retry when you are online.',
                'پیغام قطار میں ہے اور نہیں بھیجا جا سکا۔ آن لائن ہونے پر دوبارہ کوشش کریں۔',
              ),
            ),
            action: SnackBarAction(
              label: dashboardText(context, 'Retry', 'دوبارہ کوشش کریں'),
              onPressed: () => _send(pending),
            ),
          ),
        );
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
            title: Text(
              dashboardText(
                c,
                'Share my phone number',
                'اپنا فون نمبر شیئر کریں',
              ),
            ),
            content: Text(
              dashboardText(
                c,
                'Your number will be visible to the other person in this chat.',
                'آپ کا نمبر اس چیٹ میں دوسرے شخص کو دکھائی دے گا۔',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(dashboardText(c, 'Cancel', 'منسوخ کریں')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(dashboardText(c, 'Confirm', 'تصدیق کریں')),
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
            title: Text(dashboardText(c, 'Report chat', 'چیٹ کی رپورٹ کریں')),
            content: TextField(
              controller: controller,
              maxLength: 1000,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: dashboardText(c, 'Reason', 'وجہ'),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(dashboardText(c, 'Cancel', 'منسوخ کریں')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, controller.text.trim()),
                child: Text(dashboardText(c, 'Report', 'رپورٹ کریں')),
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
              dashboardText(c, 'Block this person?', 'اس شخص کو بلاک کریں؟'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: Text(dashboardText(c, 'Cancel', 'منسوخ کریں')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(c, true),
                child: Text(dashboardText(c, 'Block', 'بلاک کریں')),
              ),
            ],
          ),
    );
    if (ok == true) {
      final blocked = await _call('blockUser', {});
      if (blocked && mounted) {
        setState(() => _blocked = true);
      }
    }
  }

  @override
  void dispose() {
    _body.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _day(DateTime d) {
    final n = DateTime.now();
    final a = DateTime(n.year, n.month, n.day);
    final b = DateTime(d.year, d.month, d.day);
    if (a == b) return dashboardText(context, 'Today', 'آج');
    if (a.subtract(const Duration(days: 1)) == b) {
      return dashboardText(context, 'Yesterday', 'کل');
    }
    return '${d.year}-${d.month}-${d.day}';
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _chatTitle?.isNotEmpty == true ? _chatTitle! : widget.title,
        ),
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
                  PopupMenuItem(
                    value: 'block',
                    child: Text(dashboardText(context, 'Block', 'بلاک کریں')),
                  ),
                  PopupMenuItem(
                    value: 'report',
                    child: Text(dashboardText(context, 'Report', 'رپورٹ کریں')),
                  ),
                ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (_loadingState) const LinearProgressIndicator(minHeight: 2),
          if (_stateError != null)
            MaterialBanner(
              content: Text(_stateError!),
              actions: [
                TextButton(
                  onPressed: _loadState,
                  child: Text(AppLocalizations.of(context).retry),
                ),
              ],
            ),
          if (_readOnly)
            MaterialBanner(
              content: Text(
                dashboardText(
                  context,
                  'This chat is read-only because the request is closed.',
                  'درخواست بند ہونے کی وجہ سے یہ چیٹ صرف پڑھی جا سکتی ہے۔',
                ),
              ),
              actions: [SizedBox.shrink()],
            ),
          if (_blocked)
            MaterialBanner(
              content: Text(
                dashboardText(
                  context,
                  'You blocked this user.',
                  'آپ نے اس صارف کو بلاک کیا ہے۔',
                ),
              ),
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
                if (!_markingRead &&
                    docs.any(
                      (message) =>
                          message.data()['senderId'] != uid &&
                          message.data()['readAt'] == null,
                    )) {
                  _markingRead = true;
                  final messenger = ScaffoldMessenger.of(context);
                  WidgetsBinding.instance.addPostFrameCallback((_) async {
                    try {
                      await WorkflowService.call('markConversationRead', {
                        'conversationId': widget.conversationId,
                      });
                    } catch (error) {
                      if (mounted) {
                        _markingRead = false;
                        messenger.showSnackBar(
                          SnackBar(content: Text(AppFeedback.message(error))),
                        );
                      }
                      return;
                    }
                    if (mounted) _markingRead = false;
                  });
                }
                return ListView(
                  controller: _scrollController,
                  children:
                      docs.asMap().entries.map((entry) {
                        final index = entry.key;
                        final m = entry.value;
                        final d = m.data();
                        final t = (d['createdAt'] as Timestamp?)?.toDate();
                        final mine = d['senderId'] == uid;
                        final previousDate =
                            index > 0
                                ? (docs[index - 1].data()['createdAt']
                                        as Timestamp?)
                                    ?.toDate()
                                : null;
                        final showDate =
                            t != null &&
                            (previousDate == null ||
                                !_sameDay(t, previousDate));
                        final sharedPhone =
                            d['type'] == 'phone_share' &&
                            d['sharedWith'] == uid &&
                            d['phoneNumber'] is String;
                        if (index == docs.length - 1) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (_scrollController.hasClients) {
                              _scrollController.jumpTo(
                                _scrollController.position.maxScrollExtent,
                              );
                            }
                          });
                        }
                        return Column(
                          children: [
                            if (showDate) Text(_day(t)),
                            Align(
                              alignment:
                                  mine
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                              child: Card(
                                color:
                                    d['type'] == 'phone_share'
                                        ? Theme.of(
                                          context,
                                        ).colorScheme.surfaceContainerHighest
                                        : null,
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        sharedPhone
                                            ? '${d['phoneNumber']}'
                                            : '${d['body'] ?? ''}',
                                      ),
                                      if (sharedPhone)
                                        TextButton.icon(
                                          onPressed:
                                              () => launchPhoneNumber(
                                                context,
                                                d['phoneNumber'] as String,
                                              ),
                                          icon: const Icon(Icons.call_outlined),
                                          label: Text(
                                            dashboardText(
                                              context,
                                              'Call',
                                              'کال کریں',
                                            ),
                                          ),
                                        ),
                                      if (t != null)
                                        Text(
                                          '${t.hour}:${t.minute.toString().padLeft(2, '0')}',
                                          style:
                                              Theme.of(
                                                context,
                                              ).textTheme.labelSmall,
                                        ),
                                      if (mine)
                                        Text(
                                          dashboardText(
                                            context,
                                            d['readAt'] != null
                                                ? 'Read'
                                                : 'Sent',
                                            d['readAt'] != null
                                                ? 'پڑھ لیا گیا'
                                                : 'بھیجا گیا',
                                          ),
                                          style:
                                              Theme.of(
                                                context,
                                              ).textTheme.labelSmall,
                                        ),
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
          if (_pendingMessages.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 140),
              child: ListView(
                shrinkWrap: true,
                children:
                    _pendingMessages
                        .map(
                          (message) => ListTile(
                            dense: true,
                            leading: const Icon(Icons.cloud_upload_outlined),
                            title: Text(
                              message.body,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              dashboardText(
                                context,
                                'Waiting to send',
                                'بھیجنے کے لیے انتظار میں',
                              ),
                            ),
                            trailing: IconButton(
                              tooltip: dashboardText(
                                context,
                                'Retry sending',
                                'دوبارہ بھیجیں',
                              ),
                              onPressed: _sending ? null : () => _send(message),
                              icon: const Icon(Icons.refresh),
                            ),
                          ),
                        )
                        .toList(),
              ),
            ),
          if (!_readOnly && !_blocked && !_loadingState)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  ActionChip(
                    label: Text(
                      dashboardText(context, "I'm on my way", 'میں روانہ ہوں'),
                    ),
                    onPressed: () {
                      _body.text = "I'm on my way";
                      _send();
                    },
                  ),
                  ActionChip(
                    label: Text(
                      dashboardText(
                        context,
                        'Which hospital?',
                        'کون سا ہسپتال؟',
                      ),
                    ),
                    onPressed: () {
                      _body.text = 'Which hospital?';
                      _send();
                    },
                  ),
                  Text(
                    dashboardText(
                      context,
                      'Share your phone only if you agree.',
                      'صرف رضامندی کی صورت میں اپنا فون شیئر کریں۔',
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          SafeArea(
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _body,
                    enabled: !_readOnly && !_blocked && !_loadingState,
                    maxLength: 2000,
                    decoration: const InputDecoration(counterText: ''),
                  ),
                ),
                IconButton(
                  tooltip: dashboardText(
                    context,
                    'Send message',
                    'پیغام بھیجیں',
                  ),
                  onPressed:
                      _sending || _readOnly || _blocked || _loadingState
                          ? null
                          : _send,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool _sameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;
}

class _PendingChatMessage {
  final String id;
  final String body;
  const _PendingChatMessage({required this.id, required this.body});
}
