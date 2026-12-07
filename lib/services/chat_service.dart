import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../models/conversation_model.dart';
import 'functions_service.dart';

/// Per-request chat (docs/DATA_CONTRACT.md v3). Conversations are created and
/// closed by the server; the client streams them, sends text and photo
/// messages and typing pings (rules-checked) and calls the chat callables for
/// everything else.
class ChatService {
  ChatService(
      {FirebaseFirestore? db,
      FirebaseFunctions? functions,
      FirebaseStorage? storage})
      : _db = db ?? FirebaseFirestore.instance,
        _fn = functions ??
            FirebaseFunctions.instanceFor(region: FunctionsService.region),
        _storageOverride = storage;

  final FirebaseFirestore _db;
  final FirebaseFunctions _fn;
  final FirebaseStorage? _storageOverride;
  FirebaseStorage get _storage => _storageOverride ?? FirebaseStorage.instance;

  static const String notSentPermission =
      'You cannot send messages in this chat right now.';
  static const String notSentNetwork =
      'Message not sent. Check your connection and try again.';
  static const String photoTooLarge = 'Photos can be at most 5 MB.';

  CollectionReference<Map<String, dynamic>> get _conversations =>
      _db.collection('conversations');

  /// The user's chats, newest activity first.
  Stream<List<ConversationModel>> streamInbox(String uid) => _conversations
      .where('participants', arrayContains: uid)
      .orderBy('lastMessageAt', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs
          .map((d) => ConversationModel.fromMap(d.data(), d.id))
          .toList());

  /// Sum of unread counters (dashboard badge).
  Stream<int> streamTotalUnread(String uid) =>
      streamInbox(uid).map((list) => totalUnread(list, uid));

  Stream<ConversationModel?> streamConversation(String id) =>
      _conversations.doc(id).snapshots().map(
          (d) => d.exists ? ConversationModel.fromMap(d.data()!, d.id) : null);

  /// Messages oldest → newest (the last [limit]).
  Stream<List<ChatMessage>> streamMessages(String id, {int limit = 200}) =>
      _conversations
          .doc(id)
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(limit)
          .snapshots()
          .map((s) => s.docs
              .map((d) => ChatMessage.fromMap(d.data(), d.id))
              .toList()
              .reversed
              .toList());

  Future<void> sendText(String conversationId, String senderId, String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    if (t.length > maxChatMessageLength) {
      throw ServerActionException('invalid-argument',
          'Messages can be at most $maxChatMessageLength characters.');
    }
    try {
      await _conversations.doc(conversationId).collection('messages').add({
        'senderId': senderId,
        'type': 'text',
        'text': t,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw _sendError(e);
    }
  }

  static ServerActionException _sendError(FirebaseException e) =>
      ServerActionException(
          e.code,
          e.code == 'permission-denied' || e.code == 'unauthorized'
              ? notSentPermission
              : notSentNetwork);

  /// Uploads a photo to `chat/{conversationId}/{messageId}.jpg` (images
  /// only, < 5 MB; storage.rules) and posts an `image` message for it.
  Future<void> sendImage(
      String conversationId, String senderId, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    if (bytes.length >= maxChatImageBytes) {
      throw ServerActionException('invalid-argument', photoTooLarge);
    }
    final msgRef =
        _conversations.doc(conversationId).collection('messages').doc();
    final path = chatImagePath(conversationId, msgRef.id);
    try {
      await _storage
          .ref(path)
          .putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      await msgRef.set({
        'senderId': senderId,
        'type': 'image',
        'imagePath': path,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      throw _sendError(e);
    }
  }

  /// Download URL for a chat photo (participants only).
  Future<String> imageUrl(String path) =>
      _storage.ref(path).getDownloadURL();

  /// Typing ping: `typing.{uid} = serverTime` (rules: own key only, open
  /// chat, at most every 2 s). Callers debounce with [TypingThrottle].
  Future<void> setTyping(String conversationId, String uid) async {
    try {
      await _conversations
          .doc(conversationId)
          .update({'typing.$uid': FieldValue.serverTimestamp()});
    } catch (e) {
      debugPrint('ChatService.setTyping: $e');
    }
  }

  Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
    try {
      final res = await _fn.httpsCallable(name).call<Object?>(data);
      final out = res.data;
      return out is Map ? Map<String, dynamic>.from(out) : <String, dynamic>{};
    } on FirebaseFunctionsException catch (e) {
      throw ServerActionException(
          e.code, e.message ?? 'Something went wrong. Please try again.');
    }
  }

  /// v4: opens (or reuses) the chat with a donor before they accept.
  /// Returns the conversation id (`{requestId}_{donorId}`).
  Future<String> startPreAcceptChat(
      {required String requestId, required String donorId}) async {
    final out = await _call(
        'startPreAcceptChat', {'requestId': requestId, 'donorId': donorId});
    return out['conversationId']?.toString() ??
        ConversationModel.idFor(requestId, donorId);
  }

  Future<void> markRead(String conversationId) =>
      _call('markConversationRead', {'conversationId': conversationId});

  /// Returns false when the same number was already shared.
  Future<bool> sharePhoneNumber(String conversationId) async {
    final out =
        await _call('sharePhoneNumber', {'conversationId': conversationId});
    return out['shared'] == true;
  }

  Future<void> block(String conversationId) =>
      _call('blockUser', {'conversationId': conversationId});

  Future<void> unblock(String conversationId) =>
      _call('unblockUser', {'conversationId': conversationId});

  Future<void> report(String conversationId,
          {required String reason, String details = ''}) =>
      _call('reportConversation', {
        'conversationId': conversationId,
        'reason': reason,
        if (details.trim().isNotEmpty) 'details': details.trim(),
      });
}
