import '../../l10n/app_localizations.dart';
import '../../l10n/strings_en.dart';
import '../../models/conversation_model.dart';

/// Localised text for a server system message: `chat.sys.{code}` with its
/// params when the message carries a code; otherwise the stored English text
/// through the exact-text table (older messages).
String systemMessageText(
  AppLocalizations l,
  String? code,
  Map<String, String> params,
  String fallback,
) {
  if (code != null && code.isNotEmpty) {
    final key = 'chat.sys.$code';
    if (_hasKey(l, key)) return l.t(key, params);
    if (code.startsWith('closed.')) return l.t('chat.sys.closed');
  }
  return l.m(fallback);
}

bool _hasKey(AppLocalizations l, String key) => enStrings.containsKey(key);

/// Text of a chat bubble for [m] (system messages localised).
String chatMessageText(AppLocalizations l, ChatMessage m) =>
    m.type == ChatMessageType.system
        ? systemMessageText(l, m.code, m.params, m.text)
        : m.text;

/// Inbox row preview in the reader's language.
String inboxPreviewText(AppLocalizations l, ConversationModel c, String me) {
  if (c.lastMessage.isEmpty && (c.lastMessageCode ?? '').isEmpty) {
    return l.t(c.closed ? 'chat.closedShort' : 'chat.noMessages');
  }
  final String body;
  switch (c.lastMessageType) {
    case 'phone_share':
      body = l.t('chat.preview.phone');
    case 'image':
      body = l.t('chat.preview.photo');
    case 'system':
      return systemMessageText(
          l, c.lastMessageCode, c.lastMessageParams, c.lastMessage);
    default:
      // Conversations written before lastMessageType existed.
      body = c.lastMessage == 'Shared a phone number'
          ? l.t('chat.preview.phone')
          : l.m(c.lastMessage);
  }
  return c.lastSenderId == me ? l.t('chat.youPrefix', {'text': body}) : body;
}
