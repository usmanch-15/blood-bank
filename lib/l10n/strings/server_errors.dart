// Urdu for English HttpsError messages thrown by Cloud Functions
// (functions/src). ServerActionException.message is shown via
// AppLocalizations.m / msg, which looks these up by exact text; messages
// with numbers are matched by urMessagePatterns in app_localizations.dart.
// Unknown server messages are shown as-is (English).

const Map<String, String> enServerErrors = {};

const Map<String, String> urServerErrors = {};

const Map<String, String> urServerErrorsMessages = {
  'This request id is already in use. Please reopen the form.':
      'یہ درخواست نمبر پہلے سے استعمال میں ہے۔ براہ کرم فارم دوبارہ کھولیں۔',
  'Add your phone number in your profile first.':
      'پہلے اپنی پروفائل میں فون نمبر شامل کریں۔',
  'Admin accounts cannot be deleted here.':
      'ایڈمن اکاؤنٹس یہاں سے حذف نہیں کیے جا سکتے۔',
  'Admin accounts cannot be suspended here.':
      'ایڈمن اکاؤنٹس یہاں سے معطل نہیں کیے جا سکتے۔',
  'Donor blood group is not compatible with this request.':
      'ڈونر کا بلڈ گروپ اس درخواست سے مطابقت نہیں رکھتا۔',
  'Enough donors have already committed to this request.':
      'اس درخواست کے لیے کافی ڈونرز پہلے ہی وعدہ کر چکے ہیں۔',
  'Only completed donations can be acknowledged.':
      'صرف مکمل عطیات کی ہی تصدیق کی جا سکتی ہے۔',
  'Only donors can request verification.':
      'صرف ڈونرز ہی تصدیق کی درخواست دے سکتے ہیں۔',
  'Only open requests can be closed or cancelled.':
      'صرف کھلی درخواستیں ہی بند یا منسوخ کی جا سکتی ہیں۔',
  'Please complete your profile first.':
      'براہ کرم پہلے اپنی پروفائل مکمل کریں۔',
  'Set your blood group in your profile first.':
      'پہلے اپنی پروفائل میں بلڈ گروپ درج کریں۔',
  'Tap "Agree to donate" before starting your trip.':
      'سفر شروع کرنے سے پہلے "عطیہ دینے پر رضامند" پر ٹیپ کریں۔',
  'The donor has not marked the donation as done yet.':
      'ڈونر نے ابھی تک عطیہ مکمل ہونے کا نشان نہیں لگایا۔',
  'The requester has released you from this request.':
      'درخواست دہندہ نے آپ کو اس درخواست سے فارغ کر دیا ہے۔',
  'This call has ended.':
      'یہ کال ختم ہو چکی ہے۔',
  'This donation is not under dispute.':
      'اس عطیے پر کوئی اعتراض زیرِ غور نہیں ہے۔',
  'This donor has no active commitment on your request.':
      'اس ڈونر کا آپ کی درخواست پر کوئی فعال وعدہ نہیں ہے۔',
  'This donor is not compatible with the request.':
      'یہ ڈونر اس درخواست سے مطابقت نہیں رکھتا۔',
  'This donor is not verified.':
      'یہ ڈونر تصدیق شدہ نہیں ہے۔',
  'This person is on another call. Try again shortly.':
      'یہ شخص کسی دوسری کال پر ہے۔ تھوڑی دیر بعد کوشش کریں۔',
  'This request has expired.':
      'اس درخواست کی میعاد ختم ہو چکی ہے۔',
  'This request is no longer open.':
      'یہ درخواست اب کھلی نہیں ہے۔',
  'This request is not waiting for clarification.':
      'یہ درخواست وضاحت کی منتظر نہیں ہے۔',
  'This request is still being reviewed.':
      'اس درخواست کا ابھی جائزہ لیا جا رہا ہے۔',
  'This request was already reviewed.':
      'اس درخواست کا پہلے ہی جائزہ لیا جا چکا ہے۔',
  'This user cannot take calls right now.':
      'یہ صارف اس وقت کال نہیں لے سکتا۔',
  'Turn on "Available to donate" in your profile first.':
      'پہلے اپنی پروفائل میں "عطیہ کے لیے دستیاب" آن کریں۔',
  'You already donated for this request.':
      'آپ اس درخواست کے لیے پہلے ہی عطیہ دے چکے ہیں۔',
  'You are already in a call.':
      'آپ پہلے ہی ایک کال پر ہیں۔',
  'You cannot accept your own request.':
      'آپ اپنی ہی درخواست قبول نہیں کر سکتے۔',
  'You cannot change your own account status.':
      'آپ اپنے اکاؤنٹ کی حیثیت خود تبدیل نہیں کر سکتے۔',
  'You cannot decline your own request.':
      'آپ اپنی ہی درخواست مسترد نہیں کر سکتے۔',
  'You cannot delete your own account here.':
      'آپ اپنا اکاؤنٹ یہاں سے حذف نہیں کر سکتے۔',
  'You have already accepted this request.':
      'آپ یہ درخواست پہلے ہی قبول کر چکے ہیں۔',
  'You have already arrived at the hospital.':
      'آپ پہلے ہی ہسپتال پہنچ چکے ہیں۔',
  'Banner not found.':
      'بینر نہیں ملا۔',
  'Donation not found.':
      'عطیہ نہیں ملا۔',
  'Donor not found.':
      'ڈونر نہیں ملا۔',
  'Redemption not found.':
      'ریڈیمپشن نہیں ملی۔',
  'Report not found.':
      'رپورٹ نہیں ملی۔',
  'Reward not found.':
      'انعام نہیں ملا۔',
  'SOS not found.':
      'SOS نہیں ملا۔',
  'This call no longer exists.':
      'یہ کال اب موجود نہیں ہے۔',
  'This chat no longer exists.':
      'یہ چیٹ اب موجود نہیں ہے۔',
  'This donor has not committed to the request.':
      'اس ڈونر نے درخواست پر وعدہ نہیں کیا۔',
  'This request no longer exists.':
      'یہ درخواست اب موجود نہیں ہے۔',
  'User not found.':
      'صارف نہیں ملا۔',
  'Verification request not found.':
      'تصدیق کی درخواست نہیں ملی۔',
  'You have not accepted this request.':
      'آپ نے یہ درخواست قبول نہیں کی۔',
  'Only admins can do this.':
      'یہ کام صرف ایڈمن کر سکتے ہیں۔',
  'Only admins can review requests.':
      'درخواستوں کا جائزہ صرف ایڈمن لے سکتے ہیں۔',
  'Only the donor can acknowledge this donation.':
      'اس عطیے کی تصدیق صرف ڈونر کر سکتا ہے۔',
  'Only the donor or the requester can dispute this donation.':
      'اس عطیے پر اعتراض صرف ڈونر یا درخواست دہندہ کر سکتا ہے۔',
  'Only the person who sent this SOS can resolve it.':
      'یہ SOS صرف بھیجنے والا ہی حل شدہ قرار دے سکتا ہے۔',
  'Only the requester can confirm this donation.':
      'اس عطیے کی تصدیق صرف درخواست دہندہ کر سکتا ہے۔',
  'Only the requester can invite donors.':
      'ڈونرز کو صرف درخواست دہندہ ہی دعوت دے سکتا ہے۔',
  'Only the requester can mark a donor as not ready.':
      'ڈونر کو تیار نہیں صرف درخواست دہندہ ہی قرار دے سکتا ہے۔',
  'Only the requester can release a donor.':
      'ڈونر کو صرف درخواست دہندہ ہی فارغ کر سکتا ہے۔',
  'Only the requester can reply.':
      'صرف درخواست دہندہ ہی جواب دے سکتا ہے۔',
  'Only the requester can search donors for this request.':
      'اس درخواست کے لیے ڈونرز صرف درخواست دہندہ ہی تلاش کر سکتا ہے۔',
  'Only the requester can start this chat.':
      'یہ چیٹ صرف درخواست دہندہ ہی شروع کر سکتا ہے۔',
  'You are not part of this call.':
      'آپ اس کال میں شامل نہیں ہیں۔',
  'You have not committed to this request.':
      'آپ نے اس درخواست پر وعدہ نہیں کیا۔',
  'Your account is suspended. Please contact support.':
      'آپ کا اکاؤنٹ معطل ہے۔ براہ کرم سپورٹ سے رابطہ کریں۔',
  'Please wait a few seconds before marking another donor.':
      'دوسرے ڈونر پر نشان لگانے سے پہلے چند سیکنڈ انتظار کریں۔',
  'You have started many chats for this request. Wait for donors to reply.':
      'آپ اس درخواست کے لیے کئی چیٹس شروع کر چکے ہیں۔ ڈونرز کے جواب کا انتظار کریں۔',
  'You already have an active donation commitment. Complete or withdraw it first.':
      'آپ کا پہلے سے ایک فعال عطیے کا وعدہ ہے۔ پہلے اسے مکمل کریں یا واپس لیں۔',
  'You cannot chat with yourself.':
      'آپ اپنے آپ سے چیٹ نہیں کر سکتے۔',
  'You can message a requester after they invite you.':
      'درخواست دہندہ کی دعوت کے بعد ہی آپ انہیں پیغام بھیج سکتے ہیں۔',
  'This request is closed.':
      'یہ درخواست بند ہو چکی ہے۔',
  'This request is still under review.':
      'یہ درخواست ابھی زیرِ جائزہ ہے۔',
  'This donor no longer exists.':
      'یہ ڈونر اب موجود نہیں ہے۔',
  'This donor cannot be contacted right now.':
      'اس ڈونر سے اس وقت رابطہ نہیں ہو سکتا۔',
  'This donor declined the request.':
      'اس ڈونر نے درخواست مسترد کر دی۔',
  'This donor\'s blood group does not match the request.':
      'اس ڈونر کا بلڈ گروپ درخواست سے مطابقت نہیں رکھتا۔',
  'Only the person being called can answer.':
      'کال کا جواب صرف وہی دے سکتا ہے جسے کال کی گئی ہو۔',
  'Only the person being called can decline.':
      'کال صرف وہی مسترد کر سکتا ہے جسے کال کی گئی ہو۔',
  'You cannot call yourself.':
      'آپ اپنے آپ کو کال نہیں کر سکتے۔',
  'Calls are only between a requester and their donor.':
      'کالز صرف درخواست دہندہ اور اس کے ڈونر کے درمیان ہو سکتی ہیں۔',
  'You cannot call this user.':
      'آپ اس صارف کو کال نہیں کر سکتے۔',
  'You can call once the donor has accepted, or after starting a chat with them.':
      'ڈونر کے قبول کرنے کے بعد یا ان سے چیٹ شروع کرنے کے بعد آپ کال کر سکتے ہیں۔',
  'This donation is already under review.':
      'اس عطیے کا پہلے ہی جائزہ لیا جا رہا ہے۔',
  'This donation was cancelled.':
      'یہ عطیہ منسوخ ہو گیا تھا۔',
  'This donation was already reviewed by an admin.':
      'ایڈمن اس عطیے کا پہلے ہی جائزہ لے چکا ہے۔',
  'Only completed donations can be disputed.':
      'صرف مکمل عطیات پر ہی اعتراض کیا جا سکتا ہے۔',
  'This reward no longer exists.':
      'یہ انعام اب موجود نہیں ہے۔',
  'This reward is not available right now.':
      'یہ انعام اس وقت دستیاب نہیں ہے۔',
  'This reward is out of stock.':
      'یہ انعام ختم ہو چکا ہے۔',
  'The request was fulfilled. This chat is now read-only.':
      'درخواست پوری ہو گئی۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'The request was cancelled. This chat is now read-only.':
      'درخواست منسوخ ہو گئی۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'The request expired. This chat is now read-only.':
      'درخواست کی میعاد ختم ہو گئی۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'The donor withdrew. This chat is now read-only.':
      'ڈونر نے وعدہ واپس لے لیا۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'The donor was released. This chat is now read-only.':
      'ڈونر کو فارغ کر دیا گیا۔ یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
  'This chat is now read-only.':
      'یہ چیٹ اب صرف پڑھنے کے لیے ہے۔',
};

/// Server messages that embed numbers or values: English pattern -> Urdu
/// template where `{1}`, `{2}` are the captured groups.
final List<(RegExp, String)> urMessagePatterns = [
  (
    RegExp(r'^You can send at most (\d+) SOS alerts per hour\. Please call emergency services if needed\.$'),
    'آپ ایک گھنٹے میں زیادہ سے زیادہ {1} SOS الرٹ بھیج سکتے ہیں۔ ضرورت ہو تو ایمرجنسی سروسز (1122) کو کال کریں۔',
  ),
  (
    RegExp(r'^This donor is not eligible yet \((\d+) day\(s\) left on the 90-day rule\)\.$'),
    'یہ ڈونر ابھی اہل نہیں ہے (90 دن کے اصول کے مطابق {1} دن باقی ہیں)۔',
  ),
  (
    RegExp(r'^You can donate again in (\d+) day\(s\) \(90-day rule\)\.$'),
    'آپ {1} دن بعد دوبارہ عطیہ دے سکتے ہیں (90 دن کا اصول)۔',
  ),
  (
    RegExp(r'^You can create at most (\d+) blood requests per hour\. Please try again later\.$'),
    'آپ ایک گھنٹے میں زیادہ سے زیادہ {1} درخواستیں بنا سکتے ہیں۔ براہ کرم بعد میں کوشش کریں۔',
  ),
  (
    RegExp(r'^You can dispute at most (\d+) donations per hour\. Please try again later\.$'),
    'آپ ایک گھنٹے میں زیادہ سے زیادہ {1} عطیات پر اعتراض کر سکتے ہیں۔ براہ کرم بعد میں کوشش کریں۔',
  ),
  (
    RegExp(r'^Your blood group is not compatible with (\S+)\.$'),
    'آپ کا بلڈ گروپ {1} سے مطابقت نہیں رکھتا۔',
  ),
  (
    RegExp(r'^You need (\d+) points for this reward \(you have (\d+)\)\.$'),
    'اس انعام کے لیے {1} پوائنٹس درکار ہیں (آپ کے پاس {2} ہیں)۔',
  ),
];
