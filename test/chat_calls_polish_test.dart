import 'package:bloodbank/l10n/app_localizations.dart';
import 'package:bloodbank/models/call_session_model.dart';
import 'package:bloodbank/models/conversation_model.dart';
import 'package:bloodbank/screens/communication/chat_text.dart';
import 'package:bloodbank/screens/communication/incoming_call_handler.dart';
import 'package:bloodbank/screens/notification/notification_routing.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const en = AppLocalizations(Locale('en'));
const ur = AppLocalizations(Locale('ur'));

void main() {
  group('tap routing table', () {
    // (type, data) -> destination
    final table = <(String, Map<String, dynamic>), NotificationDestination>{
      ('report_update', {'reportId': 'rep1'}): NotificationDestination.reports,
      ('verification_update', {'verificationId': 'v1'}):
          NotificationDestination.verification,
      ('verification_update', <String, dynamic>{}):
          NotificationDestination.verification,
      ('redemption_update', {'redemptionId': 'x'}):
          NotificationDestination.rewards,
      ('sos_update', {'sosId': 's1', 'requestId': 'r1'}):
          NotificationDestination.sos,
      ('sos_alert', {'sosId': 's1'}): NotificationDestination.sos,
      ('chat_message', {'conversationId': 'r1_d1', 'requestId': 'r1'}):
          NotificationDestination.chat,
      ('missed_call', {'callId': 'c1', 'requestId': 'r1'}):
          NotificationDestination.calls,
      ('eligible_again', <String, dynamic>{}):
          NotificationDestination.eligibility,
      ('donor_accepted', {'requestId': 'r1'}): NotificationDestination.request,
      ('donation_confirmed', <String, dynamic>{}):
          NotificationDestination.history,
      ('admin_broadcast', <String, dynamic>{}): NotificationDestination.none,
    };
    for (final e in table.entries) {
      test('${e.key.$1} ${e.key.$2}', () {
        expect(notificationTargetFor(e.key.$1, e.key.$2).destination, e.value);
      });
    }
    test('sos_update carries the sos id', () {
      final t = notificationTargetFor('sos_update', {'sosId': 's9'});
      expect(t.sosId, 's9');
    });
  });

  group('chat system messages are localised', () {
    test('code → translated text with params', () {
      expect(systemMessageText(en, 'donor_accepted', {'name': 'Ali'}, 'x'),
          'Ali accepted the request.');
      expect(systemMessageText(ur, 'donor_accepted', {'name': 'Ali'}, 'x'),
          contains('Ali'));
      expect(systemMessageText(ur, 'donor_accepted', {'name': 'Ali'}, 'x'),
          isNot(contains('accepted')));
      expect(systemMessageText(ur, 'closed.request_fulfilled', {}, 'x'),
          contains('درخواست'));
    });
    test('unknown closed code falls back to the generic notice', () {
      expect(systemMessageText(en, 'closed.commitment_missing', {}, 'x'),
          'This chat is now read-only.');
    });
    test('legacy messages without code use the exact-text table', () {
      expect(
          systemMessageText(ur, null, {},
              'The request was fulfilled. This chat is now read-only.'),
          contains('صرف پڑھنے'));
    });
    test('ChatMessage parses code, params and image path', () {
      final m = ChatMessage.fromMap({
        'senderId': 'system',
        'type': 'system',
        'text': 'X accepted the request.',
        'code': 'donor_accepted',
        'params': {'name': 'X'},
      }, 'm1');
      expect(m.code, 'donor_accepted');
      expect(chatMessageText(en, m), 'X accepted the request.');
      final img = ChatMessage.fromMap(
          {'senderId': 'a', 'type': 'image', 'imagePath': 'chat/c/m.jpg'}, 'm');
      expect(img.type, ChatMessageType.image);
      expect(img.imagePath, 'chat/c/m.jpg');
      expect(chatImagePath('c', 'm'), 'chat/c/m.jpg');
    });
  });

  group('inbox previews', () {
    ConversationModel conv(Map<String, dynamic> m) => ConversationModel.fromMap(
        {'participants': ['me', 'you'], 'requesterId': 'me', ...m}, 'r_you');
    test('photo / phone / system / text', () {
      expect(
          inboxPreviewText(
              ur,
              conv({
                'lastMessage': '📷 Photo',
                'lastMessageType': 'image',
                'lastSenderId': 'you'
              }),
              'me'),
          '📷 تصویر');
      expect(
          inboxPreviewText(
              en,
              conv({
                'lastMessage': 'Shared a phone number',
                'lastMessageType': 'phone_share',
                'lastSenderId': 'me'
              }),
              'me'),
          'You: Shared a phone number');
      expect(
          inboxPreviewText(
              en,
              conv({
                'lastMessage': 'The chat is open again.',
                'lastMessageType': 'system',
                'lastMessageCode': 'reopened',
              }),
              'me'),
          'The chat is open again.');
      expect(
          inboxPreviewText(
              en, conv({'lastMessage': 'hi', 'lastSenderId': 'you'}), 'me'),
          'hi');
      expect(inboxPreviewText(en, conv({}), 'me'), 'No messages yet');
    });
  });

  group('typing indicator', () {
    final now = DateTime(2026, 1, 1, 12);
    test('fresh for 6 s', () {
      expect(isTypingFresh(null, now), isFalse);
      expect(isTypingFresh(now.subtract(const Duration(seconds: 5)), now),
          isTrue);
      expect(isTypingFresh(now.subtract(const Duration(seconds: 6)), now),
          isFalse);
    });
    test('other participant only, not in closed chats', () {
      final c = ConversationModel(
          id: 'c',
          participants: const ['me', 'you'],
          typing: {'you': now, 'me': now});
      expect(c.isOtherTyping('me', now), isTrue);
      final mineOnly = ConversationModel(
          id: 'c', participants: const ['me', 'you'], typing: {'me': now});
      expect(mineOnly.isOtherTyping('me', now), isFalse);
      final closed = ConversationModel(
          id: 'c',
          participants: const ['me', 'you'],
          closed: true,
          typing: {'you': now});
      expect(closed.isOtherTyping('me', now), isFalse);
    });
    test('pings at most once per 3 s', () {
      final th = TypingThrottle();
      expect(th.shouldPing(now), isTrue);
      expect(th.shouldPing(now.add(const Duration(seconds: 1))), isFalse);
      expect(th.shouldPing(now.add(const Duration(milliseconds: 2999))),
          isFalse);
      expect(th.shouldPing(now.add(const Duration(seconds: 3))), isTrue);
      th.reset();
      expect(th.shouldPing(now.add(const Duration(seconds: 4))), isTrue);
    });
  });

  group('calls', () {
    test('server end reasons are localised', () {
      final s = CallSessionModel.fromMap(
          {'status': 'ended', 'endReason': 'request_closed'}, 'c1');
      expect(s.endReason, 'request_closed');
      expect(callEndReasonKey(s.endReason), 'call.endReason.request_closed');
      expect(en.t(callEndReasonKey('chat_closed')!), contains('chat'));
      expect(callEndReasonKey(null), isNull);
      expect(callEndReasonKey('weird'), isNull);
    });
    test('full-screen intent prompt: only when not allowed, every 14 days',
        () {
      final now = DateTime(2026, 6, 1);
      expect(shouldPromptFullScreenIntent(canUse: true, now: now), isFalse);
      expect(shouldPromptFullScreenIntent(canUse: false, now: now), isTrue);
      expect(
          shouldPromptFullScreenIntent(
              canUse: false,
              now: now,
              lastPrompt: now.subtract(const Duration(days: 3))),
          isFalse);
      expect(
          shouldPromptFullScreenIntent(
              canUse: false,
              now: now,
              lastPrompt: now.subtract(const Duration(days: 14))),
          isTrue);
    });
  });
}
