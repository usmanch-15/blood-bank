import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/chat_conversation.dart';

class ChatService {
  ChatService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  Stream<List<ChatConversation>> streamInbox(String uid) => _firestore
      .collection('conversations')
      .where('participantIds', arrayContains: uid)
      .snapshots()
      .map((snapshot) {
        final conversations =
            snapshot.docs
                .map((doc) => ChatConversation.fromMap(doc.data(), doc.id))
                .toList();
        conversations.sort((a, b) {
          final left = a.updatedAt;
          final right = b.updatedAt;
          if (left == null) return right == null ? 0 : 1;
          if (right == null) return -1;
          return right.compareTo(left);
        });
        return conversations;
      });

  Stream<int> streamTotalUnread(String uid) =>
      streamInbox(uid).map((conversations) => totalUnread(conversations, uid));
}
