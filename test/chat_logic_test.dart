import 'package:bloodbank/models/conversation_model.dart';
import 'package:bloodbank/screens/notification/notification_routing.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 4, 10);

  ConversationModel conv({
    Map<String, DateTime> lastReadAt = const {},
    List<String> blockedBy = const [],
    bool closed = false,
    String? closedReason,
  }) =>
      ConversationModel(
        id: 'r1_don',
        requestId: 'r1',
        requesterId: 'req',
        donorId: 'don',
        participants: const ['req', 'don'],
        participantNames: const {'req': 'Ali', 'don': 'Sara'},
        unread: const {'req': 2, 'don': 0},
        lastReadAt: lastReadAt,
        sharedPhones: const {'don': '+923001112233'},
        blockedBy: blockedBy,
        closed: closed,
        closedReason: closedReason,
      );

  group('seen ticks', () {
    test('isMessageSeen', () {
      expect(isMessageSeen(t0, null), isFalse);
      expect(isMessageSeen(null, t0), isFalse);
      expect(isMessageSeen(t0, t0), isTrue);
      expect(isMessageSeen(t0, t0.add(const Duration(seconds: 1))), isTrue);
      expect(isMessageSeen(t0, t0.subtract(const Duration(seconds: 1))), isFalse);
    });

    test('tickFor uses the OTHER participant lastReadAt', () {
      final c = conv(lastReadAt: {'don': t0, 'req': t0.add(const Duration(hours: 1))});
      final before = ChatMessage(id: 'a', senderId: 'req', createdAt: t0.subtract(const Duration(minutes: 1)));
      final after = ChatMessage(id: 'b', senderId: 'req', createdAt: t0.add(const Duration(minutes: 1)));
      const pending = ChatMessage(id: 'c', senderId: 'req');
      expect(tickFor(before, c, 'req'), MessageTick.seen);
      expect(tickFor(after, c, 'req'), MessageTick.sent);
      expect(tickFor(pending, c, 'req'), MessageTick.pending);
    });
  });

  group('send permission', () {
    test('open chat', () => expect(conv().sendBlockedReason('req'), isNull));
    test('stranger', () => expect(conv().sendBlockedReason('eve'), contains('not part')));
    test('closed shows reason', () {
      expect(conv(closed: true, closedReason: 'request_fulfilled').sendBlockedReason('req'),
          contains('fulfilled'));
      expect(conv(closed: true).sendBlockedReason('don'), 'This chat is closed.');
    });
    test('blocked by me vs by other', () {
      expect(conv(blockedBy: ['req']).sendBlockedReason('req'), contains('Unblock'));
      expect(conv(blockedBy: ['req']).sendBlockedReason('don'), contains('cannot send'));
    });
  });

  test('participants, names, phones, unread', () {
    final c = conv();
    expect(c.otherUid('req'), 'don');
    expect(c.otherName('req'), 'Sara');
    expect(c.otherName('don'), 'Ali');
    expect(c.otherSharedPhone('req'), '+923001112233');
    expect(c.otherSharedPhone('don'), isNull);
    expect(c.iSharedPhone('don'), isTrue);
    expect(totalUnread([c, conv()], 'req'), 4);
    expect(totalUnread([c], 'don'), 0);
    expect(ConversationModel.idFor('r1', 'd1'), 'r1_d1');
  });

  test('fromMap is tolerant and parses Timestamps', () {
    final c = ConversationModel.fromMap({
      'requestId': 'r1',
      'requesterId': 'req',
      'donorId': 'don',
      'participants': ['req', 'don', 5],
      'participantNames': {'req': 'Ali'},
      'unread': {'req': 3, 'don': '1'},
      'lastReadAt': {'don': Timestamp.fromDate(t0), 'bad': 'x'},
      'blockedBy': null,
      'closed': true,
      'closedReason': 'request_expired',
      'lastMessageAt': Timestamp.fromDate(t0),
    }, 'r1_don');
    expect(c.participants, ['req', 'don']);
    expect(c.unreadFor('don'), 1);
    expect(c.lastReadAt['don'], t0.toLocal());
    expect(c.lastReadAt.containsKey('bad'), isFalse);
    expect(c.blockedBy, isEmpty);
    expect(c.otherName('don'), 'Ali');
    expect(c.otherName('req'), 'Donor');
    expect(c.sendBlockedReason('req'), contains('expired'));
    final m = ChatMessage.fromMap({'senderId': 'don', 'type': 'phone_share', 'text': '+92'}, 'm');
    expect(m.type, ChatMessageType.phoneShare);
    expect(ChatMessage.fromMap({'type': 'weird'}, 'x').type, ChatMessageType.text);
    expect(ChatMessage.fromMap({'type': 'system'}, 'x').type, ChatMessageType.system);
  });

  test('chat_message notifications route to the chat', () {
    final r = notificationTargetFor('chat_message', {'conversationId': 'r1_don', 'requestId': 'r1'});
    expect(r.destination, NotificationDestination.chat);
    expect(r.conversationId, 'r1_don');
    // without conversationId it falls back to the request
    expect(notificationTargetFor('chat_message', {'requestId': 'r1'}).destination,
        NotificationDestination.request);
  });

  test('report reasons match misuse_reports.reportType', () {
    expect(chatReportReasons.keys.toSet(),
        {'fraud', 'misuse', 'fake_profile', 'harassment', 'other'});
  });
}
