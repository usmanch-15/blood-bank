import 'dart:async';

import 'package:bloodbank/models/call_session_model.dart';
import 'package:bloodbank/models/conversation_model.dart';
import 'package:bloodbank/screens/notification/notification_routing.dart';
import 'package:bloodbank/services/call_service.dart';
import 'package:flutter_test/flutter_test.dart';

CallSessionModel s(String id,
        {CallStatus status = CallStatus.ringing,
        String caller = 'me',
        String callee = 'you',
        int t = 0,
        int dur = 0}) =>
    CallSessionModel(
      id: id,
      requestId: 'r1',
      callerId: caller,
      calleeId: callee,
      donorId: 'you',
      callerName: caller == 'me' ? 'Me' : 'You',
      calleeName: callee == 'me' ? 'Me' : 'You',
      status: status,
      createdAt: DateTime.fromMillisecondsSinceEpoch(t),
      durationSec: dur,
    );

void main() {
  test('CallSessionModel.fromMap', () {
    final m = CallSessionModel.fromMap({
      'requestId': 'r1',
      'callerId': 'a',
      'calleeId': 'b',
      'donorId': 'b',
      'callerName': 'Ali',
      'calleeName': '',
      'status': 'accepted',
      'durationSec': 12,
    }, 'c1');
    expect(m.status, CallStatus.accepted);
    expect(m.otherName('a'), 'Blood Connect user');
    expect(m.otherName('b'), 'Ali');
    expect(m.otherId('b'), 'a');
    expect(m.conversationId, 'r1_b');
    expect(CallStatus.parse('weird'), CallStatus.ended);
    expect(CallStatus.ringing.isLive, isTrue);
    expect(CallStatus.missed.isLive, isFalse);
  });

  test('callPhase', () {
    expect(callPhase(null, 'me'), CallPhase.connecting);
    expect(callPhase(s('1'), 'me'), CallPhase.outgoingRinging);
    expect(callPhase(s('1'), 'you'), CallPhase.incomingRinging);
    expect(callPhase(s('1'), 'you', accepting: true), CallPhase.connecting);
    final acc = s('1', status: CallStatus.accepted);
    expect(callPhase(acc, 'me'), CallPhase.connecting);
    expect(callPhase(acc, 'me', remoteJoined: true), CallPhase.connected);
    expect(callPhase(acc, 'me', localEnded: true), CallPhase.ended);
    for (final st in [
      CallStatus.rejected,
      CallStatus.missed,
      CallStatus.cancelled,
      CallStatus.ended
    ]) {
      expect(callPhase(s('1', status: st), 'me'), CallPhase.ended);
    }
  });

  test('ended text and duration format', () {
    expect(callEndedText(s('1', status: CallStatus.missed), 'me'), 'No answer');
    expect(callEndedText(s('1', status: CallStatus.missed), 'you'), 'Missed call');
    expect(callEndedText(s('1', status: CallStatus.rejected), 'me'),
        'You declined the call');
    expect(callEndedText(s('1', status: CallStatus.cancelled), 'you'),
        'Missed call');
    expect(callEndedText(s('1', status: CallStatus.ended, dur: 75), 'me'),
        'Call ended · 01:15');
    expect(formatCallDuration(const Duration(seconds: 5)), '00:05');
    expect(formatCallDuration(const Duration(minutes: 62, seconds: 3)),
        '1:02:03');
    expect(formatCallDuration(const Duration(seconds: -3)), '00:00');
  });

  test('history kind and merge (dedupe, newest first, limit)', () {
    expect(callHistoryKind(s('1', status: CallStatus.missed), 'you'),
        CallHistoryKind.missedIncoming);
    expect(callHistoryKind(s('1', status: CallStatus.missed), 'me'),
        CallHistoryKind.unansweredOutgoing);
    expect(callHistoryKind(s('1', status: CallStatus.ended), 'me'),
        CallHistoryKind.outgoing);
    expect(callHistoryKind(s('1', status: CallStatus.ended), 'you'),
        CallHistoryKind.incoming);
    expect(callHistoryKind(s('1', status: CallStatus.rejected), 'me'),
        CallHistoryKind.declined);

    final merged = mergeCallHistory(
      [s('a', t: 10), s('b', t: 30)],
      [s('c', caller: 'you', callee: 'me', t: 20), s('a', t: 10)],
    );
    expect(merged.map((e) => e.id), ['b', 'c', 'a']);
    expect(mergeCallHistory([s('a', t: 1), s('b', t: 2)], [], limit: 1)
        .map((e) => e.id), ['b']);
  });

  test('combineCallHistory waits for both queries, then updates', () async {
    final a = StreamController<List<CallSessionModel>>();
    final b = StreamController<List<CallSessionModel>>();
    final out = <List<String>>[];
    final sub = combineCallHistory(a.stream, b.stream)
        .listen((l) => out.add(l.map((e) => e.id).toList()));
    a.add([s('x', t: 1)]);
    await Future<void>.delayed(Duration.zero);
    expect(out, isEmpty);
    b.add([s('y', t: 2)]);
    await Future<void>.delayed(Duration.zero);
    expect(out.last, ['y', 'x']);
    a.add([]);
    await Future<void>.delayed(Duration.zero);
    expect(out.last, ['y']);
    await sub.cancel();
    await a.close();
    await b.close();
  });

  test('incoming call push parsing', () {
    expect(IncomingCallData.fromPush({'type': 'chat_message'}), isNull);
    expect(IncomingCallData.fromPush({'type': 'incoming_call'}), isNull);
    final now = DateTime.fromMillisecondsSinceEpoch(1000000);
    final c = IncomingCallData.fromPush({
      'type': 'incoming_call',
      'callId': 'c1',
      'callerId': 'u1',
      'callerName': '',
      'requestId': 'r1',
      'expiresAt': '1030000',
    })!;
    expect(c.callerName, 'Blood Connect user');
    expect(c.remainingRingMs(now), 30000);
    expect(c.remainingRingMs(now.add(const Duration(seconds: 31))), 0);
    final noExp =
        IncomingCallData.fromPush({'type': 'incoming_call', 'callId': 'c2'})!;
    expect(noExp.remainingRingMs(now), 45000);
  });

  test('missed_call notifications open call history', () {
    final t = notificationTargetFor('missed_call', {'callId': 'c1', 'requestId': 'r1'});
    expect(t.destination, NotificationDestination.calls);
  });

  test('pre-accept conversation flag and declined banner', () {
    final c = ConversationModel.fromMap({'preAccept': true}, 'r_d');
    expect(c.preAccept, isTrue);
    expect(ConversationModel.fromMap({}, 'r_d').preAccept, isFalse);
    expect(closedReasonText('donor_declined'), contains('declined'));
  });
}
