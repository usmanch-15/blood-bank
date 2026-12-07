// Area strings (chat & calls polish): localised chat system messages and
// inbox previews, typing indicator, chat photos, call end reasons, the
// Android full-screen-call permission prompt and push banners. English and
// Urdu side by side; same keys in both. Spread into enStrings / urStrings.

const Map<String, String> enChatCalls = {
  // System messages written by the server with a `code` (chat.sys.{code}).
  'chat.sys.closed': 'This chat is now read-only.',
  'chat.sys.closed.request_fulfilled':
      'The request was fulfilled. This chat is now read-only.',
  'chat.sys.closed.request_cancelled':
      'The request was cancelled. This chat is now read-only.',
  'chat.sys.closed.request_expired':
      'The request expired. This chat is now read-only.',
  'chat.sys.closed.commitment_withdrawn':
      'The donor withdrew. This chat is now read-only.',
  'chat.sys.closed.commitment_released':
      'The donor was released. This chat is now read-only.',
  'chat.sys.closed.donor_declined':
      'The donor declined this request. This chat is now read-only.',
  'chat.sys.closed.account_deleted':
      'The other person deleted their account. This chat is now read-only.',
  'chat.sys.reopened': 'The chat is open again.',
  'chat.sys.donor_accepted': '{name} accepted the request.',
  'chat.sys.pre_accept_requester':
      '{name} would like to talk about their {group} request before you decide. You can reply, decline the request, or block.',
  'chat.sys.pre_accept_donor':
      '{name} has a question about this request before accepting.',
  // Inbox previews.
  'chat.preview.phone': 'Shared a phone number',
  'chat.preview.photo': '📷 Photo',
  // Typing indicator + photos.
  'chat.typing': 'typing…',
  'chat.attachPhoto': 'Send a photo',
  'chat.photoGallery': 'Choose from gallery',
  'chat.photoCamera': 'Take a photo',
  'chat.photoFailed': 'Could not load the photo.',
  'chat.photoLabel': 'Photo',
  'chat.photoSending': 'Sending photo…',
  'chat.photoOpen': 'Open photo',
  // Calls ended by the server.
  'call.endReason.request_closed':
      'The call ended because the request was closed.',
  'call.endReason.chat_closed':
      'The call ended because the chat was closed.',
  'call.endReason.blocked': 'The call ended because the chat was blocked.',
  // Android 14+ full-screen incoming calls.
  'call.fsi.title': 'Show calls on the lock screen',
  'call.fsi.body':
      'To see incoming donor calls full screen, like a normal phone call, allow Blood Connect to use full-screen notifications. Without it, calls appear only as a notification.',
  'call.fsi.open': 'Open settings',
  'call.fsi.later': 'Not now',
  // Foreground push banner.
  'push.view': 'View',
};

const Map<String, String> urChatCalls = {
  'chat.sys.closed': 'یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'chat.sys.closed.request_fulfilled':
      'درخواست پوری ہو گئی۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'chat.sys.closed.request_cancelled':
      'درخواست منسوخ ہو گئی۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'chat.sys.closed.request_expired':
      'درخواست کی میعاد ختم ہو گئی۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'chat.sys.closed.commitment_withdrawn':
      'ڈونر نے وعدہ واپس لے لیا۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'chat.sys.closed.commitment_released':
      'ڈونر کو فارغ کر دیا گیا۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'chat.sys.closed.donor_declined':
      'ڈونر نے یہ درخواست مسترد کر دی۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'chat.sys.closed.account_deleted':
      'دوسرے فرد نے اپنا اکاؤنٹ حذف کر دیا۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'chat.sys.reopened': 'چیٹ دوبارہ کھل گئی ہے۔',
  'chat.sys.donor_accepted': '{name} نے درخواست قبول کر لی۔',
  'chat.sys.pre_accept_requester':
      '{name} آپ کے فیصلے سے پہلے اپنی {group} درخواست کے بارے میں بات کرنا چاہتے ہیں۔ آپ جواب دے سکتے ہیں، درخواست مسترد کر سکتے ہیں یا بلاک کر سکتے ہیں۔',
  'chat.sys.pre_accept_donor':
      '{name} قبول کرنے سے پہلے اس درخواست کے بارے میں کچھ پوچھنا چاہتے ہیں۔',
  'chat.preview.phone': 'فون نمبر شیئر کیا',
  'chat.preview.photo': '📷 تصویر',
  'chat.typing': 'ٹائپ کر رہے ہیں…',
  'chat.attachPhoto': 'تصویر بھیجیں',
  'chat.photoGallery': 'گیلری سے منتخب کریں',
  'chat.photoCamera': 'تصویر کھینچیں',
  'chat.photoFailed': 'تصویر لوڈ نہیں ہو سکی۔',
  'chat.photoLabel': 'تصویر',
  'chat.photoSending': 'تصویر بھیجی جا رہی ہے…',
  'chat.photoOpen': 'تصویر کھولیں',
  'call.endReason.request_closed':
      'کال ختم ہو گئی کیونکہ درخواست بند ہو گئی۔',
  'call.endReason.chat_closed': 'کال ختم ہو گئی کیونکہ چیٹ بند ہو گئی۔',
  'call.endReason.blocked': 'کال ختم ہو گئی کیونکہ چیٹ بلاک کر دی گئی۔',
  'call.fsi.title': 'لاک اسکرین پر کالز دکھائیں',
  'call.fsi.body':
      'ڈونر کی آنے والی کالز عام فون کال کی طرح پوری اسکرین پر دیکھنے کے لیے بلڈ کنیکٹ کو فُل اسکرین نوٹیفکیشنز کی اجازت دیں۔ اس کے بغیر کالز صرف نوٹیفکیشن کے طور پر نظر آئیں گی۔',
  'call.fsi.open': 'سیٹنگز کھولیں',
  'call.fsi.later': 'ابھی نہیں',
  'push.view': 'دیکھیں',
};

/// Urdu for exact English text from chat / call code that is not
/// localisation-aware (ChatService, CallService, callables). Looked up by
/// AppLocalizations.msg / m.
const Map<String, String> urChatCallsMessages = {
  'You cannot send messages in this chat right now.':
      'آپ اس وقت اس چیٹ میں پیغام نہیں بھیج سکتے۔',
  'Message not sent. Check your connection and try again.':
      'پیغام نہیں بھیجا جا سکا۔ اپنا کنکشن چیک کریں اور دوبارہ کوشش کریں۔',
  'Messages can be at most 2000 characters.':
      'پیغام زیادہ سے زیادہ 2000 حروف کا ہو سکتا ہے۔',
  'Photos can be at most 5 MB.': 'تصویر زیادہ سے زیادہ 5 MB کی ہو سکتی ہے۔',
  'Voice calling is not configured yet':
      'وائس کالنگ ابھی ترتیب نہیں دی گئی',
  'You can send at most 10 reports per hour. Please try again later.':
      'آپ ایک گھنٹے میں زیادہ سے زیادہ 10 رپورٹس بھیج سکتے ہیں۔ براہ کرم بعد میں کوشش کریں۔',
};
