import 'model_utils.dart';

/// `conversations/{requestId}_{donorId}` — server-written per-request chat
/// between the requester and one committed donor (DATA_CONTRACT v3).
class ConversationModel {
  final String id;
  final String requestId;
  final String requesterId;
  final String donorId;
  final List<String> participants;
  final Map<String, String> participantNames;
  final String requestBloodGroup;
  final String hospitalName;
  final String lastMessage;
  final DateTime? lastMessageAt;
  final String? lastSenderId;
  final Map<String, int> unread;
  final Map<String, DateTime> lastReadAt;

  /// uid → phone number that participant chose to share.
  final Map<String, String> sharedPhones;
  final List<String> blockedBy;
  final bool closed;
  final String? closedReason;
  final DateTime? createdAt;

  /// v4: chat opened by the requester (or an invited donor) before the donor
  /// accepted; becomes false when the donor accepts.
  final bool preAccept;

  const ConversationModel({
    required this.id,
    this.requestId = '',
    this.requesterId = '',
    this.donorId = '',
    this.participants = const [],
    this.participantNames = const {},
    this.requestBloodGroup = '',
    this.hospitalName = '',
    this.lastMessage = '',
    this.lastMessageAt,
    this.lastSenderId,
    this.unread = const {},
    this.lastReadAt = const {},
    this.sharedPhones = const {},
    this.blockedBy = const [],
    this.closed = false,
    this.closedReason,
    this.createdAt,
    this.preAccept = false,
  });

  /// `{requestId}_{donorId}` — the id used by the request tracking screen.
  static String idFor(String requestId, String donorId) =>
      '${requestId}_$donorId';

  factory ConversationModel.fromMap(Map<String, dynamic> json, String id) {
    Map<String, T> mapOf<T>(Object? v, T? Function(Object?) conv) {
      final m = parseMap(v) ?? const {};
      final out = <String, T>{};
      m.forEach((k, x) {
        final c = conv(x);
        if (c != null) out[k] = c;
      });
      return out;
    }

    List<String> listOf(Object? v) =>
        v is List ? v.whereType<String>().toList() : <String>[];

    return ConversationModel(
      id: id,
      requestId: parseString(json['requestId']),
      requesterId: parseString(json['requesterId']),
      donorId: parseString(json['donorId']),
      participants: listOf(json['participants']),
      participantNames: mapOf<String>(json['participantNames'], (x) => x?.toString()),
      requestBloodGroup: parseString(json['requestBloodGroup']),
      hospitalName: parseString(json['hospitalName']),
      lastMessage: parseString(json['lastMessage']),
      lastMessageAt: parseDate(json['lastMessageAt']),
      lastSenderId: parseNullableString(json['lastSenderId']),
      unread: mapOf<int>(json['unread'], (x) => parseInt(x)),
      lastReadAt: mapOf<DateTime>(json['lastReadAt'], parseDate),
      sharedPhones: mapOf<String>(json['sharedPhones'], (x) => x?.toString()),
      blockedBy: listOf(json['blockedBy']),
      closed: parseBool(json['closed']),
      closedReason: parseNullableString(json['closedReason']),
      createdAt: parseDate(json['createdAt']),
      preAccept: parseBool(json['preAccept']),
    );
  }

  /// The other participant's uid (empty if unknown).
  String otherUid(String me) =>
      participants.firstWhere((p) => p != me, orElse: () => '');

  String otherName(String me) {
    final name = participantNames[otherUid(me)];
    if (name != null && name.trim().isNotEmpty) return name;
    return me == requesterId ? 'Donor' : 'Requester';
  }

  int unreadFor(String uid) => unread[uid] ?? 0;

  bool blockedByMe(String uid) => blockedBy.contains(uid);

  /// Phone the other party shared, or null.
  String? otherSharedPhone(String me) {
    final p = sharedPhones[otherUid(me)];
    return (p == null || p.isEmpty) ? null : p;
  }

  bool iSharedPhone(String me) => (sharedPhones[me] ?? '').isNotEmpty;

  /// Why [uid] cannot send right now, or null when sending is allowed.
  /// Mirrors firestore.rules and functions/src/domain/chat.ts.
  String? sendBlockedReason(String uid) {
    if (!participants.contains(uid)) return 'You are not part of this chat.';
    if (closed) return closedReasonText(closedReason);
    if (blockedBy.contains(uid)) {
      return 'You blocked this user. Unblock to send messages.';
    }
    if (blockedBy.isNotEmpty) return 'You cannot send messages in this chat.';
    return null;
  }

  /// "Seen" when the other participant's lastReadAt is at/after [sentAt].
  bool isSeenByOther(String me, DateTime? sentAt) =>
      isMessageSeen(sentAt, lastReadAt[otherUid(me)]);
}

/// Pure seen-tick logic: a message is seen once the reader's lastReadAt is at
/// or after the message time. Pending (null) messages are never seen.
bool isMessageSeen(DateTime? sentAt, DateTime? readerLastReadAt) {
  if (sentAt == null || readerLastReadAt == null) return false;
  return !readerLastReadAt.isBefore(sentAt);
}

/// Total unread across conversations for [uid] (dashboard badge).
int totalUnread(Iterable<ConversationModel> conversations, String uid) =>
    conversations.fold(0, (sum, c) => sum + c.unreadFor(uid));

/// Banner text for a closed chat.
String closedReasonText(String? reason) {
  switch (reason) {
    case 'request_fulfilled':
      return 'The request was fulfilled. This chat is read-only.';
    case 'request_cancelled':
      return 'The request was cancelled. This chat is read-only.';
    case 'request_expired':
      return 'The request expired. This chat is read-only.';
    case 'commitment_withdrawn':
      return 'The donor withdrew. This chat is read-only.';
    case 'commitment_released':
      return 'The donor was released. This chat is read-only.';
    case 'account_deleted':
      return 'The other person deleted their account. This chat is read-only.';
    case 'donor_declined':
      return 'The donor declined this request. This chat is read-only.';
    default:
      return 'This chat is closed.';
  }
}

enum ChatMessageType {
  text,
  phoneShare,
  system;

  static ChatMessageType parse(Object? v) {
    switch (v) {
      case 'phone_share':
        return ChatMessageType.phoneShare;
      case 'system':
        return ChatMessageType.system;
      default:
        return ChatMessageType.text;
    }
  }
}

/// `conversations/{id}/messages/{messageId}`.
class ChatMessage {
  final String id;
  final String senderId;
  final ChatMessageType type;
  final String text;

  /// Null while the server timestamp is pending (local echo).
  final DateTime? createdAt;

  const ChatMessage({
    required this.id,
    required this.senderId,
    this.type = ChatMessageType.text,
    this.text = '',
    this.createdAt,
  });

  factory ChatMessage.fromMap(Map<String, dynamic> json, String id) =>
      ChatMessage(
        id: id,
        senderId: parseString(json['senderId']),
        type: ChatMessageType.parse(json['type']),
        text: parseString(json['text']),
        createdAt: parseDate(json['createdAt']),
      );
}

/// Tick shown under my own message.
enum MessageTick { pending, sent, seen }

MessageTick tickFor(ChatMessage m, ConversationModel c, String me) {
  if (m.createdAt == null) return MessageTick.pending;
  return c.isSeenByOther(me, m.createdAt) ? MessageTick.seen : MessageTick.sent;
}

/// Max characters per text message (rules enforce the same).
const int maxChatMessageLength = 2000;

/// Chat report reasons (misuse_reports.reportType values).
const Map<String, String> chatReportReasons = {
  'harassment': 'Harassment or abuse',
  'fraud': 'Fraud or asking for money',
  'fake_profile': 'Fake profile',
  'misuse': 'Misuse of the app',
  'other': 'Something else',
};
