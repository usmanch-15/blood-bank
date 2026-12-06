// Area strings (donor_main): donor dashboard, requests hub, eligibility and
// shared donor widgets. English and Urdu side by side; same keys in both.
// Spread into enStrings / urStrings in ../strings_en.dart and ../strings_ur.dart.

const Map<String, String> enDonorMain = {
  // ------------------------------------------------ shared donor widgets
  'donor.signInAgain': 'Please sign in again.',
  'donor.signedOut': 'You are signed out',
  'donor.profileNotFound': 'Profile not found',
  'donor.profileNotFound.body': 'Please sign out and sign in again.',
  'donor.errorTitle': 'Something went wrong',
  'donor.notSet': 'Not set',
  'donor.bloodGroupBadge': 'Blood group {group}',
  'donor.notifications': 'Notifications',
  'donor.notificationsUnread': 'Notifications, {count} unread',
  'donor.hospitalNotSpecified': 'Hospital not specified',
  'donor.unitsNeeded.one': '{remaining} of {count} unit needed',
  'donor.unitsNeeded.other': '{remaining} of {count} units needed',
  'donor.neededBy': 'Needed by {date}',
  'donor.distance.lessThan1': '<1 km away',
  'donor.distance.away': '{km} km away',
  'donor.accept.title': 'Accept this request?',
  'donor.accept.commit': 'You are committing to donate ONE unit.',
  'donor.accept.commitAt': 'You are committing to donate ONE unit at {hospital}.',
  'donor.accept.commitGroup': 'You are committing to donate ONE unit of {group} blood.',
  'donor.accept.commitGroupAt':
      'You are committing to donate ONE unit of {group} blood at {hospital}.',
  'donor.accept.rules': '• You can hold only one active commitment at a time.\n'
      '• The requester\'s contact number is shared with you after you accept.\n'
      '• If your plans change, withdraw quickly so someone else can help.',
  'donor.accept.notNow': 'Not now',
  'donor.accept.action': 'Accept and donate',
  'donor.accept.failed': 'Could not accept the request.',
  'donor.accept.done': 'Thank you! You have committed one unit.',
  'donor.decline.title': 'Decline this request?',
  'donor.decline.body':
      'It will be hidden from your list. The requester is not told who declined.',
  'donor.decline.keep': 'Keep it',
  'donor.decline.action': 'Decline',
  'donor.decline.done': 'Request declined.',

  // ------------------------------------------------------ donor dashboard
  'donor.greeting': '{greeting}, {name}',
  'donor.setBloodGroup': 'Set your blood group in Profile',
  'donor.bloodGroupIs': 'Blood group {group}',
  'donor.availabilityFailed': 'Could not update availability.',
  'donor.eligible': 'Eligible to donate',
  'donor.nextDonationIn.one': 'Next donation in {count} day',
  'donor.nextDonationIn.other': 'Next donation in {count} days',
  'donor.basedOnRule': 'Based on the 90-day rule',
  'donor.nearby': 'Blood needed nearby',
  'donor.contribution': 'Your contribution',
  'donor.stat.donations': 'Donations',
  'donor.stat.points': 'Points',
  'donor.stat.tier': 'Tier',
  'donor.tierProgress': 'Progress to the next reward tier',
  'donor.topTier': 'Top tier reached',
  'donor.pointsToNext': '{points} points to {tier} · View rewards',
  'donor.shareLocation.subtitle':
      'See compatible requests near you and let requesters find you.',
  'donor.nearbyFailed': 'Could not load nearby requests',
  'donor.nearbyEmpty': 'No matching requests within {km} km right now',
  'donor.nearbyEmpty.body': 'We will notify you when someone needs your help.',
  'donor.nearbyEmptyRadius': 'No matching requests within {km} km',
  'donor.nextStep': 'Your next step',
  'donor.invitations.one': 'You have a direct invitation',
  'donor.invitations.other': 'You have {count} direct invitations',
  'donor.invitedBySomeone': 'A requester asked you to donate.',
  'donor.invitedBy': '{name} asked you to donate.',

  // ----------------------------------------------------------- eligibility
  'eligibility.title': 'Eligibility',
  'eligibility.canDonate': 'You can donate',
  'eligibility.waitDays.one': 'Please wait {count} more day',
  'eligibility.waitDays.other': 'Please wait {count} more days',
  'eligibility.passed':
      'At least {days} days have passed since your last donation.',
  'eligibility.gap': 'Whole blood donors need a {days}-day gap between donations.',
  'eligibility.progress': 'Progress of your rest period',
  'eligibility.last': 'Last confirmed donation',
  'eligibility.noDonation': 'No donation recorded yet',
  'eligibility.next': 'Next eligible date',
  'eligibility.now': 'Now',
  'eligibility.daysToWait.one': '{count} day to wait',
  'eligibility.daysToWait.other': '{count} days to wait',
  'eligibility.selfCheck': 'Quick self-check',
  'eligibility.selfCheck.hint':
      'Tick what applies to you. This is only a reminder for yourself and is not saved.',
  'eligibility.check.age': 'I am between 18 and 65 years old',
  'eligibility.check.weight': 'I weigh at least 50 kg',
  'eligibility.check.well': 'I feel healthy and well today',
  'eligibility.check.illness':
      'No fever, infection, surgery, tattoo or pregnancy recently',
  'eligibility.looksGood':
      'Looks good. Remember to eat, drink water and rest well before donating.',
  'eligibility.disclaimer':
      'Blood Connect only tracks the 90-day interval. Hospital or blood bank staff screen every donor and make the final medical decision.',

  // ---------------------------------------------------------- requests hub
  'hub.title': 'Blood Requests',
  'hub.tab.forYou': 'For you',
  'hub.tab.invitations': 'Invitations',
  'hub.tab.responses': 'My responses',
  'hub.tab.active': 'Active donation',
  'hub.accept': 'Accept',
  'hub.filter.all': 'All',
  'hub.view.list': 'List view',
  'hub.view.map': 'Map view',
  'hub.noLocation.title': 'Where are you?',
  'hub.noLocation.body':
      'We need your approximate location to show compatible requests near you. Share it in your profile, or use your current location just for this search.',
  'hub.useCurrentLocation': 'Use current location',
  'hub.openProfile': 'Open profile',
  'hub.empty.body':
      'Try a wider radius. We only show requests your blood group can help.',
  'hub.searchWider': 'Search wider',
  'hub.patient': 'Patient: {name}',
  'hub.loadMore': 'Load more',
  'hub.restPeriod':
      'You are still in your 90-day rest period, so you cannot accept requests yet.',
  'hub.unavailable':
      'You are marked as unavailable. Turn availability on from Home to accept.',
  'hub.mapMarker': '{group} request at {hospital}',
  'hub.noMapLocation.one':
      '{count} request has no map location. Switch to the list to see it.',
  'hub.noMapLocation.other':
      '{count} requests have no map location. Switch to the list to see them.',
  'hub.loadFailed': 'This request could not be loaded.',
  'hub.gone': 'This request is no longer available.',
  'hub.chatFailed': 'Could not open the chat. Please try again.',
  'hub.invites.empty': 'No invitations',
  'hub.invites.empty.body':
      'Requesters can invite you directly when your blood group matches. Invitations appear here.',
  'hub.invitedYou': 'You were invited to donate',
  'hub.invitedYouBy': '{name} invited you to donate',
  'hub.message': 'Message the requester',
  'hub.closed': 'This request is closed.',
  'hub.responses.empty': 'No responses yet',
  'hub.responses.empty.body':
      'Requests you accept appear here with their status.',
  'hub.active.empty': 'No active donation',
  'hub.active.empty.body':
      'When you accept a request, its steps and the requester\'s contact appear here.',
  'hub.contactPending': 'Contact number will appear here once shared.',
  'hub.callRequester': 'Call requester ({phone})',
  'hub.fullDetails': 'Full details',
  'hub.withdraw': 'Withdraw',
  'hub.withdraw.done': 'You have withdrawn. Thank you for letting them know.',
  'hub.withdraw.confirm':
      'Withdraw from this donation? The unit will be offered to other donors.',
  'hub.agree': 'I agree to donate',
  'hub.agree.done': 'Great — the requester has been told you are coming.',
  'hub.ready': "I'm ready / donated",
  'hub.ready.done': 'The requester has been asked to confirm.',
  'hub.ready.confirm':
      'Mark yourself ready? Do this when you are at the hospital or have donated.',
  'hub.step.accepted': 'Accepted',
  'hub.step.agreed': 'Agreed',
  'hub.step.ready': 'Ready',
  'hub.step.confirmed': 'Confirmed',
  'hub.step.done': '{step}: done',
  'hub.step.current': '{step}: current step',
  'hub.step.todo': '{step}: not yet',
};

const Map<String, String> urDonorMain = {
  // ------------------------------------------------ shared donor widgets
  'donor.signInAgain': 'براہ کرم دوبارہ سائن اِن کریں۔',
  'donor.signedOut': 'آپ سائن آؤٹ ہو چکے ہیں',
  'donor.profileNotFound': 'پروفائل نہیں ملی',
  'donor.profileNotFound.body': 'براہ کرم سائن آؤٹ کر کے دوبارہ سائن اِن کریں۔',
  'donor.errorTitle': 'کچھ غلط ہو گیا',
  'donor.notSet': 'درج نہیں',
  'donor.bloodGroupBadge': 'بلڈ گروپ {group}',
  'donor.notifications': 'اطلاعات',
  'donor.notificationsUnread': 'اطلاعات، {count} نہ پڑھی گئیں',
  'donor.hospitalNotSpecified': 'ہسپتال درج نہیں',
  'donor.unitsNeeded.one': '{count} میں سے {remaining} یونٹ درکار',
  'donor.unitsNeeded.other': '{count} میں سے {remaining} یونٹس درکار',
  'donor.neededBy': 'درکار بتاریخ {date}',
  'donor.distance.lessThan1': '1 کلومیٹر سے کم فاصلے پر',
  'donor.distance.away': '{km} کلومیٹر دور',
  'donor.accept.title': 'کیا یہ درخواست قبول کریں؟',
  'donor.accept.commit': 'آپ ایک یونٹ خون عطیہ کرنے کا وعدہ کر رہے ہیں۔',
  'donor.accept.commitAt':
      'آپ {hospital} میں ایک یونٹ خون عطیہ کرنے کا وعدہ کر رہے ہیں۔',
  'donor.accept.commitGroup':
      'آپ {group} خون کا ایک یونٹ عطیہ کرنے کا وعدہ کر رہے ہیں۔',
  'donor.accept.commitGroupAt':
      'آپ {hospital} میں {group} خون کا ایک یونٹ عطیہ کرنے کا وعدہ کر رہے ہیں۔',
  'donor.accept.rules': '• آپ ایک وقت میں صرف ایک فعال وعدہ رکھ سکتے ہیں۔\n'
      '• قبول کرنے کے بعد درخواست دہندہ کا رابطہ نمبر آپ کو دکھایا جائے گا۔\n'
      '• اگر آپ کا پروگرام بدل جائے تو جلد دستبردار ہو جائیں تاکہ کوئی اور مدد کر سکے۔',
  'donor.accept.notNow': 'ابھی نہیں',
  'donor.accept.action': 'قبول کریں اور عطیہ دیں',
  'donor.accept.failed': 'درخواست قبول نہیں ہو سکی۔',
  'donor.accept.done': 'شکریہ! آپ نے ایک یونٹ کا وعدہ کر لیا ہے۔',
  'donor.decline.title': 'کیا یہ درخواست مسترد کریں؟',
  'donor.decline.body':
      'یہ آپ کی فہرست سے چھپا دی جائے گی۔ درخواست دہندہ کو نہیں بتایا جاتا کہ کس نے انکار کیا۔',
  'donor.decline.keep': 'رہنے دیں',
  'donor.decline.action': 'مسترد کریں',
  'donor.decline.done': 'درخواست مسترد کر دی گئی۔',

  // ------------------------------------------------------ donor dashboard
  'donor.greeting': '{greeting}، {name}',
  'donor.setBloodGroup': 'پروفائل میں اپنا بلڈ گروپ درج کریں',
  'donor.bloodGroupIs': 'بلڈ گروپ {group}',
  'donor.availabilityFailed': 'دستیابی اپ ڈیٹ نہیں ہو سکی۔',
  'donor.eligible': 'عطیہ دینے کے اہل',
  'donor.nextDonationIn.one': 'اگلا عطیہ {count} دن بعد',
  'donor.nextDonationIn.other': 'اگلا عطیہ {count} دن بعد',
  'donor.basedOnRule': '90 دن کے اصول کے مطابق',
  'donor.nearby': 'قریب میں خون درکار',
  'donor.contribution': 'آپ کا حصہ',
  'donor.stat.donations': 'عطیات',
  'donor.stat.points': 'پوائنٹس',
  'donor.stat.tier': 'درجہ',
  'donor.tierProgress': 'اگلے انعامی درجے کی طرف پیش رفت',
  'donor.topTier': 'اعلیٰ ترین درجہ حاصل ہو گیا',
  'donor.pointsToNext': '{tier} تک {points} پوائنٹس · انعامات دیکھیں',
  'donor.shareLocation.subtitle':
      'اپنے قریب موزوں درخواستیں دیکھیں اور درخواست دہندگان کو آپ تک پہنچنے دیں۔',
  'donor.nearbyFailed': 'قریبی درخواستیں لوڈ نہیں ہو سکیں',
  'donor.nearbyEmpty': 'اس وقت {km} کلومیٹر کے اندر کوئی موزوں درخواست نہیں',
  'donor.nearbyEmpty.body': 'جب کسی کو آپ کی مدد درکار ہو گی ہم آپ کو اطلاع دیں گے۔',
  'donor.nearbyEmptyRadius': '{km} کلومیٹر کے اندر کوئی موزوں درخواست نہیں',
  'donor.nextStep': 'آپ کا اگلا قدم',
  'donor.invitations.one': 'آپ کو ایک براہِ راست دعوت ملی ہے',
  'donor.invitations.other': 'آپ کو {count} براہِ راست دعوتیں ملی ہیں',
  'donor.invitedBySomeone': 'ایک درخواست دہندہ نے آپ سے عطیے کی درخواست کی ہے۔',
  'donor.invitedBy': '{name} نے آپ سے عطیے کی درخواست کی ہے۔',

  // ----------------------------------------------------------- eligibility
  'eligibility.title': 'اہلیت',
  'eligibility.canDonate': 'آپ عطیہ دے سکتے ہیں',
  'eligibility.waitDays.one': 'براہ کرم مزید {count} دن انتظار کریں',
  'eligibility.waitDays.other': 'براہ کرم مزید {count} دن انتظار کریں',
  'eligibility.passed': 'آپ کے پچھلے عطیے کو کم از کم {days} دن گزر چکے ہیں۔',
  'eligibility.gap': 'خون کا عطیہ دینے والوں کے لیے دو عطیات کے درمیان {days} دن کا وقفہ ضروری ہے۔',
  'eligibility.progress': 'آرام کے دورانیے کی پیش رفت',
  'eligibility.last': 'آخری تصدیق شدہ عطیہ',
  'eligibility.noDonation': 'ابھی تک کوئی عطیہ درج نہیں',
  'eligibility.next': 'اگلی اہلیت کی تاریخ',
  'eligibility.now': 'ابھی',
  'eligibility.daysToWait.one': '{count} دن کا انتظار',
  'eligibility.daysToWait.other': '{count} دن کا انتظار',
  'eligibility.selfCheck': 'فوری خود جانچ',
  'eligibility.selfCheck.hint':
      'جو آپ پر لاگو ہو اس پر نشان لگائیں۔ یہ صرف آپ کی یاد دہانی کے لیے ہے اور محفوظ نہیں کیا جاتا۔',
  'eligibility.check.age': 'میری عمر 18 سے 65 سال کے درمیان ہے',
  'eligibility.check.weight': 'میرا وزن کم از کم 50 کلوگرام ہے',
  'eligibility.check.well': 'آج میں صحت مند اور ٹھیک محسوس کر رہا/رہی ہوں',
  'eligibility.check.illness':
      'حال ہی میں بخار، انفیکشن، سرجری، ٹیٹو یا حمل نہیں ہوا',
  'eligibility.looksGood':
      'سب ٹھیک ہے۔ عطیہ دینے سے پہلے کھانا کھائیں، پانی پئیں اور اچھی طرح آرام کریں۔',
  'eligibility.disclaimer':
      'بلڈ کنیکٹ صرف 90 دن کے وقفے کا حساب رکھتا ہے۔ ہسپتال یا بلڈ بینک کا عملہ ہر ڈونر کی جانچ کرتا ہے اور حتمی طبی فیصلہ کرتا ہے۔',

  // ---------------------------------------------------------- requests hub
  'hub.title': 'خون کی درخواستیں',
  'hub.tab.forYou': 'آپ کے لیے',
  'hub.tab.invitations': 'دعوتیں',
  'hub.tab.responses': 'میرے جوابات',
  'hub.tab.active': 'جاری عطیہ',
  'hub.accept': 'قبول کریں',
  'hub.filter.all': 'سب',
  'hub.view.list': 'فہرست کی صورت میں',
  'hub.view.map': 'نقشے پر',
  'hub.noLocation.title': 'آپ کہاں ہیں؟',
  'hub.noLocation.body':
      'آپ کے قریب موزوں درخواستیں دکھانے کے لیے ہمیں آپ کا تخمینی مقام درکار ہے۔ اسے اپنی پروفائل میں شیئر کریں، یا صرف اس تلاش کے لیے اپنا موجودہ مقام استعمال کریں۔',
  'hub.useCurrentLocation': 'موجودہ مقام استعمال کریں',
  'hub.openProfile': 'پروفائل کھولیں',
  'hub.empty.body':
      'دائرہ وسیع کر کے دیکھیں۔ ہم صرف وہ درخواستیں دکھاتے ہیں جن میں آپ کا بلڈ گروپ مدد کر سکتا ہے۔',
  'hub.searchWider': 'وسیع تلاش کریں',
  'hub.patient': 'مریض: {name}',
  'hub.loadMore': 'مزید لوڈ کریں',
  'hub.restPeriod':
      'آپ ابھی 90 دن کے آرام کے دورانیے میں ہیں، اس لیے فی الحال درخواستیں قبول نہیں کر سکتے۔',
  'hub.unavailable':
      'آپ غیر دستیاب کے طور پر درج ہیں۔ قبول کرنے کے لیے ہوم سے دستیابی آن کریں۔',
  'hub.mapMarker': '{hospital} میں {group} کی درخواست',
  'hub.noMapLocation.one':
      '{count} درخواست کا نقشے پر مقام نہیں۔ اسے دیکھنے کے لیے فہرست پر جائیں۔',
  'hub.noMapLocation.other':
      '{count} درخواستوں کا نقشے پر مقام نہیں۔ انہیں دیکھنے کے لیے فہرست پر جائیں۔',
  'hub.loadFailed': 'یہ درخواست لوڈ نہیں ہو سکی۔',
  'hub.gone': 'یہ درخواست اب دستیاب نہیں۔',
  'hub.chatFailed': 'چیٹ نہیں کھل سکی۔ براہ کرم دوبارہ کوشش کریں۔',
  'hub.invites.empty': 'کوئی دعوت نہیں',
  'hub.invites.empty.body':
      'بلڈ گروپ ملنے پر درخواست دہندگان آپ کو براہِ راست دعوت دے سکتے ہیں۔ دعوتیں یہاں نظر آئیں گی۔',
  'hub.invitedYou': 'آپ کو عطیے کی دعوت دی گئی ہے',
  'hub.invitedYouBy': '{name} نے آپ کو عطیے کی دعوت دی ہے',
  'hub.message': 'درخواست دہندہ کو پیغام بھیجیں',
  'hub.closed': 'یہ درخواست بند ہو چکی ہے۔',
  'hub.responses.empty': 'ابھی کوئی جواب نہیں',
  'hub.responses.empty.body': 'آپ جو درخواستیں قبول کریں گے وہ اپنی صورتحال کے ساتھ یہاں نظر آئیں گی۔',
  'hub.active.empty': 'کوئی جاری عطیہ نہیں',
  'hub.active.empty.body':
      'جب آپ کوئی درخواست قبول کریں گے تو اس کے مراحل اور درخواست دہندہ کا رابطہ یہاں نظر آئے گا۔',
  'hub.contactPending': 'رابطہ نمبر شیئر ہونے پر یہاں نظر آئے گا۔',
  'hub.callRequester': 'درخواست دہندہ کو کال کریں ({phone})',
  'hub.fullDetails': 'مکمل تفصیلات',
  'hub.withdraw': 'دستبردار ہوں',
  'hub.withdraw.done': 'آپ دستبردار ہو گئے ہیں۔ انہیں بتانے کا شکریہ۔',
  'hub.withdraw.confirm':
      'کیا اس عطیے سے دستبردار ہونا ہے؟ یہ یونٹ دوسرے ڈونرز کو پیش کر دیا جائے گا۔',
  'hub.agree': 'میں عطیہ دینے پر رضامند ہوں',
  'hub.agree.done': 'بہت خوب — درخواست دہندہ کو بتا دیا گیا ہے کہ آپ آ رہے ہیں۔',
  'hub.ready': 'میں تیار ہوں / عطیہ دے دیا',
  'hub.ready.done': 'درخواست دہندہ سے تصدیق کرنے کو کہا گیا ہے۔',
  'hub.ready.confirm':
      'کیا خود کو تیار کے طور پر نشان زد کریں؟ یہ تب کریں جب آپ ہسپتال میں ہوں یا عطیہ دے چکے ہوں۔',
  'hub.step.accepted': 'قبول',
  'hub.step.agreed': 'رضامند',
  'hub.step.ready': 'تیار',
  'hub.step.confirmed': 'تصدیق شدہ',
  'hub.step.done': '{step}: مکمل',
  'hub.step.current': '{step}: موجودہ مرحلہ',
  'hub.step.todo': '{step}: ابھی باقی',
};

/// Urdu for exact English text returned by non-localised code (pure logic
/// functions, server errors). Looked up by AppLocalizations.msg / m.
const Map<String, String> urDonorMainMessages = {
  // donor_logic.greetingFor
  'Good morning': 'صبح بخیر',
  'Good afternoon': 'سہ پہر بخیر',
  'Good evening': 'شام بخیر',
  // donor_logic.commitmentNextStep
  'Call the requester, then tap "I agree to donate".':
      'درخواست دہندہ کو کال کریں، پھر "میں عطیہ دینے پر رضامند ہوں" دبائیں۔',
  'Go to the hospital. Tap "I\'m ready" when you are there.':
      'ہسپتال جائیں۔ وہاں پہنچ کر "میں تیار ہوں" دبائیں۔',
  'The requester will confirm once the blood is received.':
      'خون ملنے کے بعد درخواست دہندہ تصدیق کرے گا۔',
  'Thank you! Your donation was confirmed.': 'شکریہ! آپ کے عطیے کی تصدیق ہو گئی۔',
  'This commitment is closed.': 'یہ وعدہ بند ہو چکا ہے۔',
  // donor_logic.formatDistance (when displayed directly)
  '<1 km away': '1 کلومیٹر سے کم فاصلے پر',
  // friendlyError fallback
  'Please try again.': 'براہ کرم دوبارہ کوشش کریں۔',
};
