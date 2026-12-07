import 'model_utils.dart';

/// `callSessions/{id}` status (DATA_CONTRACT v4). Server-written only.
enum CallStatus {
  ringing,
  accepted,
  rejected,
  missed,
  cancelled,
  ended;

  static CallStatus parse(Object? v) {
    final s = v?.toString();
    for (final c in CallStatus.values) {
      if (c.name == s) return c;
    }
    return CallStatus.ended;
  }

  bool get isLive => this == ringing || this == accepted;
}

/// One in-app voice call (Agora RTC) between a requester and a donor.
class CallSessionModel {
  final String id;
  final String requestId;
  final String callerId;
  final String calleeId;
  final String donorId;
  final String callerName;
  final String calleeName;
  final String requestBloodGroup;
  final String channel;
  final CallStatus status;
  final DateTime? createdAt;
  final DateTime? expiresAt;
  final DateTime? acceptedAt;
  final DateTime? endedAt;
  final String? endedBy;
  final int durationSec;

  /// Set when the server ended a live call: request_closed | chat_closed |
  /// blocked (functions/src/triggers/calls.ts).
  final String? endReason;

  const CallSessionModel({
    required this.id,
    this.requestId = '',
    this.callerId = '',
    this.calleeId = '',
    this.donorId = '',
    this.callerName = '',
    this.calleeName = '',
    this.requestBloodGroup = '',
    this.channel = '',
    this.status = CallStatus.ringing,
    this.createdAt,
    this.expiresAt,
    this.acceptedAt,
    this.endedAt,
    this.endedBy,
    this.durationSec = 0,
    this.endReason,
  });

  factory CallSessionModel.fromMap(Map<String, dynamic> m, String id) =>
      CallSessionModel(
        id: id,
        requestId: parseString(m['requestId']),
        callerId: parseString(m['callerId']),
        calleeId: parseString(m['calleeId']),
        donorId: parseString(m['donorId']),
        callerName: parseString(m['callerName']),
        calleeName: parseString(m['calleeName']),
        requestBloodGroup: parseString(m['requestBloodGroup']),
        channel: parseString(m['channel']),
        status: CallStatus.parse(m['status']),
        createdAt: parseDate(m['createdAt']),
        expiresAt: parseDate(m['expiresAt']),
        acceptedAt: parseDate(m['acceptedAt']),
        endedAt: parseDate(m['endedAt']),
        endedBy: parseNullableString(m['endedBy']),
        durationSec: parseInt(m['durationSec']),
        endReason: parseNullableString(m['endReason']),
      );

  bool isOutgoing(String me) => callerId == me;
  String otherId(String me) => callerId == me ? calleeId : callerId;
  String otherName(String me) {
    final n = callerId == me ? calleeName : callerName;
    return n.isEmpty ? 'Blood Connect user' : n;
  }

  /// `conversations/{requestId}_{donorId}` — the chat for this call.
  String get conversationId => '${requestId}_$donorId';
}

/// What the call screen shows.
enum CallPhase {
  /// I called; the other phone is ringing.
  outgoingRinging,

  /// Someone is calling me; Accept / Decline.
  incomingRinging,

  /// Accepted; waiting for audio (token / join / remote user).
  connecting,

  /// Both sides in the channel.
  connected,

  /// Finished (any terminal status).
  ended,
}

/// Pure mapping from the session + local engine state to the UI phase.
CallPhase callPhase(
  CallSessionModel? s,
  String me, {
  bool accepting = false,
  bool remoteJoined = false,
  bool localEnded = false,
}) {
  if (localEnded) return CallPhase.ended;
  if (s == null) return CallPhase.connecting;
  switch (s.status) {
    case CallStatus.ringing:
      if (s.isOutgoing(me)) return CallPhase.outgoingRinging;
      return accepting ? CallPhase.connecting : CallPhase.incomingRinging;
    case CallStatus.accepted:
      return remoteJoined ? CallPhase.connected : CallPhase.connecting;
    case CallStatus.rejected:
    case CallStatus.missed:
    case CallStatus.cancelled:
    case CallStatus.ended:
      return CallPhase.ended;
  }
}

/// Text shown when a call ends, from my point of view.
String callEndedText(CallSessionModel s, String me) {
  final other = s.otherName(me);
  switch (s.status) {
    case CallStatus.rejected:
      return s.isOutgoing(me) ? '$other declined the call' : 'Call declined';
    case CallStatus.missed:
      return s.isOutgoing(me) ? 'No answer' : 'Missed call';
    case CallStatus.cancelled:
      return s.isOutgoing(me) ? 'Call cancelled' : 'Missed call';
    case CallStatus.ended:
      return s.durationSec > 0
          ? 'Call ended · ${formatCallDuration(Duration(seconds: s.durationSec))}'
          : 'Call ended';
    case CallStatus.ringing:
    case CallStatus.accepted:
      return 'Call ended';
  }
}

/// mm:ss, or h:mm:ss after an hour.
String formatCallDuration(Duration d) {
  final neg = d.isNegative;
  final t = neg ? Duration.zero : d;
  String two(int n) => n.toString().padLeft(2, '0');
  final h = t.inHours;
  final m = t.inMinutes.remainder(60);
  final s = t.inSeconds.remainder(60);
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
}

/// History row kind from my point of view.
enum CallHistoryKind { outgoing, incoming, missedIncoming, unansweredOutgoing, declined }

CallHistoryKind callHistoryKind(CallSessionModel s, String me) {
  final out = s.isOutgoing(me);
  switch (s.status) {
    case CallStatus.missed:
    case CallStatus.cancelled:
      return out ? CallHistoryKind.unansweredOutgoing : CallHistoryKind.missedIncoming;
    case CallStatus.rejected:
      return CallHistoryKind.declined;
    case CallStatus.ringing:
    case CallStatus.accepted:
    case CallStatus.ended:
      return out ? CallHistoryKind.outgoing : CallHistoryKind.incoming;
  }
}

/// Merges the "I called" and "I was called" query results: de-duplicated,
/// newest first, at most [limit].
List<CallSessionModel> mergeCallHistory(
  List<CallSessionModel> asCaller,
  List<CallSessionModel> asCallee, {
  int limit = 100,
}) {
  final byId = <String, CallSessionModel>{};
  for (final s in [...asCaller, ...asCallee]) {
    byId[s.id] = s;
  }
  final list = byId.values.toList()
    ..sort((a, b) {
      final at = a.createdAt?.millisecondsSinceEpoch ?? 0;
      final bt = b.createdAt?.millisecondsSinceEpoch ?? 0;
      return bt.compareTo(at);
    });
  return list.length > limit ? list.sublist(0, limit) : list;
}

/// Parsed `incoming_call` push (data-only FCM).
class IncomingCallData {
  const IncomingCallData({
    required this.callId,
    required this.callerId,
    required this.callerName,
    required this.requestId,
    this.requestBloodGroup = '',
    this.expiresAt,
  });

  final String callId;
  final String callerId;
  final String callerName;
  final String requestId;
  final String requestBloodGroup;
  final DateTime? expiresAt;

  /// Null when the payload is not a usable incoming call.
  static IncomingCallData? fromPush(Map<String, dynamic> data) {
    if (data['type']?.toString() != 'incoming_call') return null;
    final id = data['callId']?.toString() ?? '';
    if (id.isEmpty) return null;
    final exp = int.tryParse(data['expiresAt']?.toString() ?? '');
    return IncomingCallData(
      callId: id,
      callerId: data['callerId']?.toString() ?? '',
      callerName: (data['callerName']?.toString() ?? '').isEmpty
          ? 'Blood Connect user'
          : data['callerName'].toString(),
      requestId: data['requestId']?.toString() ?? '',
      requestBloodGroup: data['requestBloodGroup']?.toString() ?? '',
      expiresAt: exp == null ? null : DateTime.fromMillisecondsSinceEpoch(exp),
    );
  }

  /// Milliseconds the phone should still ring (0 = already expired).
  int remainingRingMs(DateTime now) {
    final e = expiresAt;
    if (e == null) return 45000;
    final ms = e.difference(now).inMilliseconds;
    return ms <= 0 ? 0 : ms;
  }
}

/// Translation key for a server end reason, or null (normal hang-up etc.).
String? callEndReasonKey(String? reason) {
  switch (reason) {
    case 'request_closed':
    case 'chat_closed':
    case 'blocked':
      return 'call.endReason.$reason';
    default:
      return null;
  }
}
