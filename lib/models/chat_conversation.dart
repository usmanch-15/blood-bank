import 'package:cloud_firestore/cloud_firestore.dart';

class ChatConversation {
  const ChatConversation({
    required this.id,
    required this.requestId,
    required this.participantIds,
    required this.participantNames,
    required this.unread,
    required this.lastMessage,
    required this.updatedAt,
  });

  final String id;
  final String requestId;
  final List<String> participantIds;
  final Map<String, String> participantNames;
  final Map<String, int> unread;
  final String lastMessage;
  final DateTime? updatedAt;

  factory ChatConversation.fromMap(Map<String, dynamic> data, String id) {
    DateTime? date(dynamic value) {
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      if (value is num) {
        return DateTime.fromMillisecondsSinceEpoch(value.toInt());
      }
      if (value is String) return DateTime.tryParse(value);
      return null;
    }

    final names = data['participantNames'] as Map? ?? const {};
    final unreadCounts = data['unread'] as Map? ?? const {};
    return ChatConversation(
      id: id,
      requestId: data['requestId']?.toString() ?? '',
      participantIds:
          (data['participantIds'] as List? ?? const [])
              .whereType<String>()
              .toList(),
      participantNames: names.map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      ),
      unread: unreadCounts.map(
        (key, value) =>
            MapEntry(key.toString(), value is num ? value.toInt() : 0),
      ),
      lastMessage: data['lastMessage']?.toString() ?? '',
      updatedAt: date(data['lastMessageAt']) ?? date(data['updatedAt']),
    );
  }

  String otherName(String uid) {
    final otherId = participantIds.where((participant) => participant != uid);
    if (otherId.isEmpty) return 'Private chat';
    final name = participantNames[otherId.first]?.trim();
    return name == null || name.isEmpty ? 'Private chat' : name;
  }

  int unreadFor(String uid) => unread[uid] ?? 0;
}

int totalUnread(List<ChatConversation> conversations, String uid) =>
    conversations.fold(0, (total, conversation) => total + conversation.unreadFor(uid));
