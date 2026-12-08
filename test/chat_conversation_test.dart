import 'package:flutter_test/flutter_test.dart';

import 'package:bloodbank/models/chat_conversation.dart';

void main() {
  test(
    'chat conversation reads participant, unread, preview, and timestamp',
    () {
      final conversation = ChatConversation.fromMap({
        'requestId': 'request-1',
        'participantIds': ['receiver-1', 'donor-1'],
        'participantNames': {'receiver-1': 'Requester', 'donor-1': 'Donor'},
        'unread': {'receiver-1': 3, 'donor-1': 1},
        'lastMessage': 'I am on my way.',
        'lastMessageAt': DateTime.utc(2026, 12, 7),
      }, 'request-1_donor-1');

      expect(conversation.otherName('receiver-1'), 'Donor');
      expect(conversation.unreadFor('receiver-1'), 3);
      expect(conversation.lastMessage, 'I am on my way.');
      expect(conversation.updatedAt, DateTime.utc(2026, 12, 7));
      expect(totalUnread([conversation], 'receiver-1'), 3);
    },
  );

  test(
    'legacy conversations fall back safely when preview metadata is absent',
    () {
      final conversation = ChatConversation.fromMap({
        'participantIds': ['receiver-1', 'donor-1'],
        'updatedAt': 1_798_718_400_000,
      }, 'request-1_donor-1');

      expect(conversation.otherName('receiver-1'), 'Private chat');
      expect(conversation.lastMessage, isEmpty);
      expect(conversation.unreadFor('receiver-1'), 0);
      expect(conversation.updatedAt, isNotNull);
    },
  );
}
