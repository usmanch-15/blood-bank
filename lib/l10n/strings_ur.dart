import 'strings/donor_main.dart';
import 'strings/donor_more.dart';
import 'strings/receiver.dart';
import 'strings/requests.dart';
import 'strings/comms.dart';
import 'strings/admin.dart';
import 'strings/server_errors.dart';
import 'strings/enums.dart';
import 'strings/scheduling.dart';
import 'strings/chat_calls.dart';
import 'strings/legal.dart';

/// Urdu strings (right-to-left). Same keys as strings_en.dart.
const Map<String, String> urStrings = {
  // ------------------------------------------------------------- common
  'app.name': 'بلڈ کنیکٹ',
  'common.cancel': 'منسوخ کریں',
  'common.close': 'بند کریں',
  'common.ok': 'ٹھیک ہے',
  'common.save': 'محفوظ کریں',
  'common.error': 'کچھ غلط ہو گیا۔ براہ کرم دوبارہ کوشش کریں۔',
  'offline.banner': 'آپ آف لائن ہیں۔ انٹرنیٹ بحال ہونے پر تبدیلیاں محفوظ ہو جائیں گی۔',
  'language.en': 'English (انگریزی)',
  'language.ur': 'اردو',

  // --------------------------------------------------------------- auth
  'auth.email': 'ای میل',
  'auth.password': 'پاس ورڈ',
  'auth.confirmPassword': 'پاس ورڈ کی تصدیق کریں',
  'auth.signIn': 'سائن اِن کریں',
  'auth.createAccount': 'اکاؤنٹ بنائیں',
  'auth.showPassword': 'پاس ورڈ دکھائیں',
  'auth.hidePassword': 'پاس ورڈ چھپائیں',

  'login.subtitle': 'خون عطیہ کرنے یا طلب کرنے کے لیے سائن اِن کریں',
  'login.forgot': 'پاس ورڈ بھول گئے؟',
  'login.noAccount': 'اکاؤنٹ نہیں ہے؟',
  'login.resetTitle': 'پاس ورڈ ری سیٹ کریں',
  'login.resetBody':
      'اپنے اکاؤنٹ کی ای میل درج کریں، ہم نیا پاس ورڈ بنانے کا لنک بھیج دیں گے۔',
  'login.sendReset': 'ری سیٹ لنک بھیجیں',
  'login.resetFailed': 'لنک نہیں بھیجا جا سکا۔ براہ کرم دوبارہ کوشش کریں۔',
  'login.resetSent':
      'اگر {email} کا اکاؤنٹ موجود ہے تو ری سیٹ لنک بھیج دیا گیا ہے۔ اپنا اِن باکس اور اسپام فولڈر دیکھیں۔',

  'signup.aboutYou': 'آپ کے بارے میں',
  'signup.fullName': 'پورا نام',
  'signup.phone': 'فون نمبر',
  'signup.cnic': 'شناختی کارڈ نمبر (اختیاری)',
  'signup.cnicHelper': 'نجی۔ صرف شناخت کی تصدیق کے لیے استعمال ہوتا ہے۔',
  'signup.bloodGroup': 'بلڈ گروپ',
  'signup.bloodGroupRequired': 'براہ کرم اپنا بلڈ گروپ منتخب کریں',
  'signup.iWantTo': 'میں چاہتا/چاہتی ہوں',
  'signup.donate': 'عطیہ کرنا',
  'signup.request': 'خون طلب کرنا',
  'signup.pickHint':
      'ایک یا دونوں منتخب کریں۔ آپ کسی بھی وقت عطیہ اور درخواست کے درمیان تبدیل کر سکتے ہیں۔',
  'signup.agree': 'میں متفق ہوں: ',
  'signup.termsLink': 'شرائط اور رازداری کی پالیسی',
  'signup.acceptTerms': 'جاری رکھنے کے لیے براہ کرم شرائط قبول کریں',
  'signup.haveAccount': 'پہلے سے اکاؤنٹ ہے؟',
  'signup.createdTitle': 'اکاؤنٹ بن گیا',
  'signup.createdBody':
      'ہم نے آپ کی ای میل پر تصدیقی لنک بھیج دیا ہے۔\n\nکیا ابھی اپنا فون نمبر {phone} تصدیق کریں؟ تصدیق شدہ نمبر ہسپتالوں اور ڈونرز کا اعتماد بڑھاتے ہیں۔',
  'signup.later': 'بعد میں',
  'signup.verifyNow': 'ابھی تصدیق کریں',
  'signup.termsTitle': 'شرائط اور رازداری',
  'signup.termsSummary':
      '• بلڈ کنیکٹ رضاکار ڈونرز کو ضرورت مند افراد سے ملاتا ہے۔ یہ ہسپتال کی جانچ کا متبادل نہیں ہے۔\n\n'
          '• صرف حقیقی درخواستیں پوسٹ کریں۔ جعلی یا گمراہ کن درخواستوں پر اکاؤنٹ معطل ہو سکتا ہے۔\n\n'
          '• آپ کا فون نمبر اور شناختی کارڈ نجی ہیں۔ یہ صرف آپ اور منتظمین کو نظر آتے ہیں، اور فون نمبر صرف عطیے کا وعدہ کرنے کے بعد دوسرے فریق کو دکھایا جاتا ہے۔\n\n'
          '• آپ کا مقام تقریباً 1 کلومیٹر تک گول کر کے صرف تب محفوظ ہوتا ہے جب آپ لوکیشن شیئرنگ آن کریں۔\n\n'
          '• آپ کسی بھی وقت سیٹنگز سے اپنا ڈیٹا ڈاؤن لوڈ یا اکاؤنٹ حذف کر سکتے ہیں۔',

  'otp.title': 'فون کی تصدیق',
  'otp.skip': 'ابھی چھوڑ دیں',
  'otp.sending': '{phone} پر کوڈ بھیجا جا رہا ہے...',
  'otp.enterCode': '{phone} پر بھیجا گیا 6 ہندسوں کا کوڈ درج کریں',
  'otp.code': 'تصدیقی کوڈ',
  'otp.verify': 'تصدیق کریں',
  'otp.resendIn': '{seconds} سیکنڈ میں دوبارہ کوڈ بھیجیں',
  'otp.resend': 'کوڈ دوبارہ بھیجیں',
  'otp.sendingShort': 'بھیجا جا رہا ہے...',
  'otp.sendFailed': 'کوڈ نہیں بھیجا جا سکا۔ براہ کرم دوبارہ کوشش کریں۔',
  'otp.wait': 'براہ کرم کوڈ آنے کا انتظار کریں۔',
  'otp.failed': 'تصدیق ناکام ہو گئی۔ براہ کرم دوبارہ کوشش کریں۔',
  'otp.verified': 'فون نمبر کی تصدیق ہو گئی',

  'role.title': 'آپ کیا کرنا چاہتے ہیں؟',
  'role.subtitle':
      'آپ ایک ہی اکاؤنٹ دونوں کاموں کے لیے استعمال کر سکتے ہیں۔ ڈیش بورڈ کے اوپر والے بار سے کسی بھی وقت تبدیل کریں۔',
  'role.donate': 'خون عطیہ کریں',
  'role.donate.subtitle':
      'اپنے بلڈ گروپ سے مطابقت رکھنے والی قریبی درخواستیں دیکھیں، اہلیت پر نظر رکھیں اور انعامات حاصل کریں۔',
  'role.request': 'خون طلب کریں',
  'role.request.subtitle':
      'مریض کے لیے درخواست پوسٹ کریں اور ہسپتال کے قریب موزوں ڈونرز تلاش کریں۔',
  'role.savedOffline':
      'اس ڈیوائس پر محفوظ ہو گیا۔ آن لائن ہونے پر آپ کی پروفائل اپ ڈیٹ ہو جائے گی۔',

  'signOut.title': 'سائن آؤٹ کریں؟',
  'signOut.body': 'جاری رکھنے کے لیے آپ کو دوبارہ سائن اِن کرنا ہوگا۔',
  'signOut.stay': 'سائن اِن رہیں',
  'signOut.action': 'سائن آؤٹ',

  // ---------------------------------------------------------- dashboards
  'nav.home': 'ہوم',
  'nav.requests': 'درخواستیں',
  'nav.donors': 'ڈونرز',
  'nav.settings': 'سیٹنگز',
  'nav.history': 'تاریخچہ',
  'nav.profile': 'پروفائل',
  'receiver.title.requests': 'میری درخواستیں',
  'receiver.title.donors': 'قریبی ڈونرز',
  'receiver.newRequest': 'نئی درخواست',
  'mode.switchToDonor': 'ڈونر موڈ پر جائیں',
  'mode.switchToReceiver': 'وصول کنندہ موڈ پر جائیں',

  // ------------------------------------------------------------ settings
  'settings.title': 'سیٹنگز',
  'settings.saveFailed': 'محفوظ نہیں ہو سکا۔ کنکشن چیک کر کے دوبارہ کوشش کریں۔',
  'settings.section.profile': 'پروفائل',
  'settings.section.notifications': 'اطلاعات',
  'settings.section.availability': 'دستیابی',
  'settings.section.privacy': 'مقام اور رازداری',
  'settings.section.appearance': 'ظاہری شکل اور زبان',
  'settings.section.support': 'مدد اور معلومات',
  'settings.section.account': 'اکاؤنٹ اور سیکیورٹی',
  'settings.profile': 'میری پروفائل',
  'settings.profile.subtitle': 'نام، بلڈ گروپ، فون اور شناختی کارڈ',
  'settings.notifications.all': 'پُش اطلاعات',
  'settings.notifications.all.subtitle':
      'بند: انکمنگ وائس کالز کے سوا کوئی پُش الرٹ نہیں آئے گا۔ اپ ڈیٹس پھر بھی آپ کے نوٹیفکیشن اِن باکس میں نظر آئیں گی۔',
  'settings.notifications.sos': 'ایس او ایس الرٹس',
  'settings.notifications.sos.subtitle': 'آپ کے قریب آپ کے بلڈ گروپ سے متعلق ہنگامی حالات',
  'settings.notifications.bloodRequests': 'قریبی نئی درخواستیں',
  'settings.notifications.bloodRequests.subtitle': '25 کلومیٹر کے اندر موزوں درخواستیں',
  'settings.notifications.rewards': 'انعامات اور اہلیت',
  'settings.notifications.rewards.subtitle': 'عطیے کی تصدیق، انعامات کی وصولی اور دوبارہ عطیہ کب کر سکتے ہیں',
  'settings.notifications.announcements': 'اعلانات',
  'settings.notifications.announcements.subtitle': 'بلڈ ڈرائیوز اور بلڈ کنیکٹ ٹیم کی خبریں',
  'settings.available': 'عطیہ کے لیے دستیاب',
  'settings.available.on': 'آپ کو درخواستیں اور دعوت نامے مل سکتے ہیں۔',
  'settings.available.off': 'آپ کو نئی درخواستوں سے نہیں ملایا جائے گا۔',
  'settings.shareLocation': 'میرا تقریبی مقام شیئر کریں',
  'settings.shareLocation.subtitle':
      'تقریباً 1 کلومیٹر تک گول کیا جاتا ہے تاکہ قریبی ضرورت مند آپ کو تلاش کر سکیں۔ بند کرنے پر مقام حذف ہو جاتا ہے اور آپ ڈونر تلاش میں نظر نہیں آتے۔',
  'settings.locationUnavailable':
      'آپ کا مقام حاصل نہیں ہو سکا۔ لوکیشن کی اجازت دیں اور دوبارہ کوشش کریں۔',
  'settings.theme': 'تھیم',
  'settings.theme.light': 'روشن',
  'settings.theme.dark': 'تاریک',
  'settings.theme.system': 'سسٹم کے مطابق',
  'settings.language': 'زبان',

  // --------------------------------------------------------------- help
  'help.title': 'مدد اور سپورٹ',
  'help.faqTitle': 'اکثر پوچھے جانے والے سوالات',
  'help.faq.eligibility.q': 'میں خون کب عطیہ کر سکتا/سکتی ہوں؟',
  'help.faq.eligibility.a':
      'صحت مند بالغ افراد (عموماً 18 سے 60 سال، کم از کم 50 کلو وزن) ہر 90 دن میں ایک بار خون عطیہ کر سکتے ہیں۔ ایپ آپ کے آخری تصدیق شدہ عطیے سے 90 دن گنتی ہے اور اہلیت والی اسکرین پر تاریخ دکھاتی ہے۔ خون لینے سے پہلے ہسپتال ہمیشہ اپنی جانچ کرتا ہے۔',
  'help.faq.phone.q': 'میرا فون نمبر کون دیکھ سکتا ہے؟',
  'help.faq.phone.a':
      'آپ کا فون نمبر اور شناختی کارڈ کبھی عوامی پروفائل پر نہیں دکھائے جاتے۔ درخواست دہندہ آپ کا نمبر صرف تب دیکھتا ہے جب آپ اس کی درخواست قبول کریں، اور آپ بھی اسی طرح اس کا نمبر دیکھتے ہیں۔ منتظمین غلط استعمال کی تحقیق کے لیے اسے دیکھ سکتے ہیں۔',
  'help.faq.sos.q': 'ایس او ایس کیسے کام کرتا ہے؟',
  'help.faq.sos.a':
      'ایس او ایس فوراً 5 کلومیٹر کے اندر موزوں اور دستیاب ڈونرز کو اطلاع دیتا ہے، پھر ہر چند منٹ بعد 10، 25 اور 50 کلومیٹر تک پھیلتا ہے جب تک کوئی جواب نہ دے یا آپ اسے بند نہ کریں۔ آپ ایک گھنٹے میں زیادہ سے زیادہ 3 ایس او ایس بھیج سکتے ہیں، اس لیے صرف حقیقی ہنگامی صورت میں استعمال کریں اور ایمرجنسی سروسز کو بھی کال کریں۔',
  'help.faq.hide.q': 'میں ڈونر تلاش میں نظر آنا کیسے بند کروں؟',
  'help.faq.hide.a':
      'سیٹنگز میں "عطیہ کے لیے دستیاب" یا "میرا تقریبی مقام شیئر کریں" بند کر دیں۔ پھر آپ کو نہ ملایا جائے گا اور نہ ہی نقشے پر دکھایا جائے گا۔ ہر عطیے کے بعد 90 دن تک آپ خود بخود چھپ جاتے ہیں۔',
  'help.faq.rewards.q': 'انعامات کیسے کام کرتے ہیں؟',
  'help.faq.rewards.a':
      'درخواست دہندہ کی طرف سے تصدیق شدہ ہر عطیے پر 50 پوائنٹس ملتے ہیں۔ پوائنٹس سے درجے کھلتے ہیں: کانسی (0)، چاندی (1000)، سونا (3000) اور پلاٹینم (5000)۔ پوائنٹس صرف سرور تصدیق کے بعد دیتا ہے۔',
  'help.faq.verify.q': 'تصدیق شدہ بیج کا کیا مطلب ہے؟',
  'help.faq.verify.a':
      'تصدیق شدہ ڈونرز کی شناخت کسی منتظم نے جانچی ہے۔ تصدیق شدہ فون نمبر ایس ایم ایس کوڈ سے تصدیق کیے گئے ہیں۔',
  'help.faq.delete.q': 'میں اپنا اکاؤنٹ کیسے حذف کروں؟',
  'help.faq.delete.a':
      'سیٹنگز ← اکاؤنٹ اور سیکیورٹی ← اکاؤنٹ حذف کریں پر جائیں۔ آپ پہلے اپنے ڈیٹا کی کاپی ڈاؤن لوڈ کر سکتے ہیں۔ حذف کرنے سے آپ کی کھلی درخواستیں بند ہو جاتی ہیں اور یہ عمل واپس نہیں ہو سکتا۔',
  'help.contact': 'سپورٹ کو ای میل کریں',
  'help.emailFailed': 'کوئی ای میل ایپ نہیں ملی۔ ہمیں {email} پر لکھیں۔',
  'help.reportsHint': 'اپنی درج کردہ رپورٹس کی صورتحال دیکھیں',
  'help.emergency': 'طبی ہنگامی صورت میں',
  'help.emergency.subtitle': '1122 (ریسکیو) پر کال کریں یا قریبی ہسپتال جائیں۔',

  // ------------------------------------------------------------ reports
  'reports.title': 'میری رپورٹس',
  'reports.empty': 'آپ نے کوئی رپورٹ درج نہیں کی۔ بلڈ کنیکٹ کو محفوظ رکھنے کا شکریہ۔',
  'reports.error': 'آپ کی رپورٹس لوڈ نہیں ہو سکیں۔ کنکشن چیک کریں۔',
  'reports.adminNote': 'منتظم کا نوٹ',
  'reports.type.fraud': 'دھوکہ دہی',
  'reports.type.misuse': 'غلط استعمال',
  'reports.type.fake_profile': 'جعلی پروفائل',
  'reports.type.harassment': 'ہراسانی',
  'reports.type.other': 'دیگر',
  'reports.status.pending': 'زیرِ التوا',
  'reports.status.investigating': 'زیرِ تحقیق',
  'reports.status.resolved': 'حل شدہ',
  'reports.status.dismissed': 'مسترد',

  // -------------------------------------------------------------- about
  'about.title': 'ایپ کے بارے میں',
  'about.version': 'ورژن {version}',
  'about.body':
      'بلڈ کنیکٹ پاکستان میں رضاکار خون عطیہ کرنے والوں کو ان مریضوں اور خاندانوں سے جلد اور رازداری کے ساتھ ملاتا ہے جنہیں خون کی ضرورت ہے۔',
  'about.licenses': 'اوپن سورس لائسنس',

  // -------------------------------------------------------------- legal
  'legal.terms': 'شرائطِ استعمال',
  'legal.privacy': 'رازداری کی پالیسی',
  'legal.updated': 'آخری اپ ڈیٹ: دسمبر 2026',
  'legal.terms.s1.title': '1۔ بلڈ کنیکٹ کیا ہے',
  'legal.terms.s1.body':
      'بلڈ کنیکٹ ایک مفت سروس ہے جو رضاکار ڈونرز اور خون کے ضرورت مند افراد کو ایک دوسرے تک پہنچنے میں مدد دیتی ہے۔ یہ بلڈ بینک یا طبی ادارہ نہیں ہے اور ہسپتال کی جانچ، کراس میچنگ یا طبی مشورے کا متبادل نہیں ہے۔',
  'legal.terms.s2.title': '2۔ آپ کا اکاؤنٹ',
  'legal.terms.s2.body':
      'درست معلومات دیں، اپنا پاس ورڈ خفیہ رکھیں اور ہر فرد ایک ہی اکاؤنٹ استعمال کرے۔ آپ کی عمر عطیہ دینے کے قابل ہو یا آپ کسی مریض کی جانب سے کام کر رہے ہوں۔',
  'legal.terms.s3.title': '3۔ صرف حقیقی درخواستیں',
  'legal.terms.s3.body':
      'صرف حقیقی مریضوں کے لیے حقیقی درخواستیں پوسٹ کریں۔ خون کے بدلے کبھی پیسے نہ مانگیں نہ پیش کریں۔ جعلی، گمراہ کن یا تجارتی درخواستوں، ہراسانی اور دوسروں کے فون نمبر کے غلط استعمال پر اکاؤنٹ معطل کر دیا جاتا ہے۔',
  'legal.terms.s4.title': '4۔ عطیہ دینا',
  'legal.terms.s4.body':
      'عطیہ ہمیشہ رضاکارانہ ہے۔ آپ عطیہ سے پہلے پیچھے ہٹ سکتے ہیں۔ ہسپتال کی ہدایات پر عمل کریں؛ عطیہ کی اجازت کا فیصلہ وہی کرتے ہیں۔',
  'legal.terms.s5.title': '5۔ انعامات',
  'legal.terms.s5.body':
      'پوائنٹس اور بیجز شکریے کی علامت ہیں، ان کی کوئی نقد قیمت نہیں، اور صرف درخواست دہندہ کی تصدیق شدہ عطیات پر ملتے ہیں۔ غلط طریقے سے حاصل کیے گئے پوائنٹس ختم کر دیے جاتے ہیں۔',
  'legal.terms.s6.title': '6۔ اکاؤنٹ ختم کرنا',
  'legal.terms.s6.body':
      'آپ کسی بھی وقت سیٹنگز سے اپنا اکاؤنٹ حذف کر سکتے ہیں۔ ان شرائط کی خلاف ورزی پر ہم اکاؤنٹ معطل کر سکتے ہیں۔',
  'legal.privacy.s1.title': '1۔ ہم کیا جمع کرتے ہیں',
  'legal.privacy.s1.body':
      'نام، ای میل، بلڈ گروپ، شہر، فون نمبر، اختیاری شناختی کارڈ، آپ کی درخواستیں اور عطیات، چیٹ کے پیغامات اور تصاویر، کالز کی تاریخ (کس نے، کب، کتنی دیر — آواز کبھی نہیں)، اور آپ کا تقریبی مقام۔ آپ کا درست مقام صرف اس لائیو سفر کے دوران لیا جاتا ہے جسے شیئر کرنے پر آپ راضی ہوں (سیکشن 7)۔',
  'legal.privacy.s2.title': '2۔ دوسرے کیا دیکھ سکتے ہیں',
  'legal.privacy.s2.body':
      'دوسرے صارفین آپ کا نام، بلڈ گروپ، شہر اور تقریبی مقام (تقریباً 1 کلومیٹر تک گول) دیکھتے ہیں — آپ کا درست مقام کبھی نہیں۔ آپ کا فون نمبر صرف اسی وقت شیئر ہوتا ہے جب آپ خود چاہیں، مثلاً چیٹ میں "میرا فون نمبر شیئر کریں" دبا کر۔ یہ ان چیٹس پر بھی لاگو ہے جو ڈونر کے درخواست قبول کرنے سے پہلے کھلیں: آپ کے کچھ کیے بغیر کچھ شیئر نہیں ہوتا۔ شناختی کارڈ صرف منتظمین دیکھ سکتے ہیں۔',
  'legal.privacy.s3.title': '3۔ ہم اسے کیسے استعمال کرتے ہیں',
  'legal.privacy.s3.body':
      'ڈونرز اور درخواستوں کو ملانے، آپ کی اجازت شدہ اطلاعات بھیجنے، دھوکہ دہی روکنے اور سروس بہتر بنانے کے لیے۔ ہم آپ کا ڈیٹا فروخت نہیں کرتے۔',
  'legal.privacy.s4.title': '4۔ اطلاعات',
  'legal.privacy.s4.body':
      'آپ سیٹنگز ← اطلاعات میں منتخب کرتے ہیں کہ کون سے الرٹس ملیں۔ "پُش اطلاعات" بند کرنے سے انکمنگ وائس کالز کے سوا ہر پُش الرٹ رک جاتا ہے؛ اپ ڈیٹس پھر بھی ایپ کے نوٹیفکیشن اِن باکس میں نظر آتی ہیں۔ اگر آپ کا کوئی ڈیوائس سائن اِن نہ ہو تو فوری SOS الرٹس SMS کے ذریعے بھیجے جا سکتے ہیں (سیکشن 9)۔',
  'legal.privacy.s5.title': '5۔ آپ کے اختیارات',
  'legal.privacy.s5.body':
      'آپ سیٹنگز سے لوکیشن شیئرنگ بند کر سکتے ہیں، دستیابی ختم کر سکتے ہیں، اپنا تمام ڈیٹا فائل کی صورت میں ڈاؤن لوڈ کر سکتے ہیں یا اکاؤنٹ مستقل طور پر حذف کر سکتے ہیں۔',
  'legal.privacy.s6.title': '6۔ حذف کرنا',
  'legal.privacy.s6.body':
      'اکاؤنٹ حذف کرنے پر ہم آپ کی پروفائل، رابطے کی تفصیلات، ڈیوائسز اور اطلاعات ختم کر دیتے ہیں، آپ کی کھلی درخواستیں بند کر دیتے ہیں اور پرانی درخواستوں پر آپ کا نام "Deleted user" سے بدل دیتے ہیں۔ عطیات کا ریکارڈ آپ کی پروفائل کے بغیر رکھا جاتا ہے تاکہ دوسرے صارفین کی تاریخ درست رہے۔',

  // ------------------------------------------------------------ account
  'account.changePassword': 'پاس ورڈ تبدیل کریں',
  'account.changePassword.done': 'پاس ورڈ تبدیل ہو گیا',
  'account.currentPassword': 'موجودہ پاس ورڈ',
  'account.newPassword': 'نیا پاس ورڈ',
  'account.samePassword': 'موجودہ پاس ورڈ سے مختلف پاس ورڈ منتخب کریں',
  'account.weakPassword':
      'کم از کم 10 حروف استعمال کریں جن میں بڑے اور چھوٹے انگریزی حروف، ایک ہندسہ اور ایک علامت ہو',
  'account.changeEmail': 'ای میل تبدیل کریں',
  'account.changeEmail.explain':
      'ہم نئے پتے پر لنک بھیجیں گے۔ لنک کھولنے کے بعد آپ کی ای میل تبدیل ہو جائے گی۔',
  'account.newEmail': 'نئی ای میل',
  'account.changeEmail.send': 'لنک بھیجیں',
  'account.changeEmail.sentTitle': 'اپنا اِن باکس دیکھیں',
  'account.changeEmail.sent':
      'ہم نے {email} پر تصدیقی لنک بھیج دیا ہے۔ لنک کھولنے کے بعد آپ کی ای میل تبدیل ہو جائے گی۔ ممکن ہے آپ کو دوبارہ سائن اِن کرنا پڑے۔',
  'account.download': 'میرا ڈیٹا ڈاؤن لوڈ کریں',
  'account.download.subtitle': 'آپ کی پروفائل، درخواستوں اور عطیات پر مشتمل JSON فائل',
  'account.download.preparing': 'آپ کا ڈیٹا تیار کیا جا رہا ہے…',
  'account.download.subject': 'میرا بلڈ کنیکٹ ڈیٹا',
  'account.delete': 'اکاؤنٹ حذف کریں',
  'account.delete.heading': 'کیا اپنا اکاؤنٹ مستقل طور پر حذف کریں؟',
  'account.delete.point1': 'آپ کی پروفائل، فون نمبر، شناختی کارڈ، ڈیوائسز اور اطلاعات حذف ہو جائیں گی۔',
  'account.delete.point2':
      'آپ کی کھلی درخواستیں بند اور ڈونرز فارغ کر دیے جائیں گے۔ پرانی درخواستوں پر آپ کا نام "Deleted user" ہو جائے گا۔',
  'account.delete.point3': 'آپ کا کوئی بھی عطیے کا وعدہ واپس لے لیا جائے گا اور درخواست دہندہ کو اطلاع دی جائے گی۔',
  'account.delete.point4': 'آپ کے پوائنٹس اور بیجز ختم ہو جائیں گے۔ یہ عمل واپس نہیں ہو سکتا۔',
  'account.delete.downloadFirst': 'پہلے میرا ڈیٹا ڈاؤن لوڈ کریں',
  'account.delete.typeLabel': 'تصدیق کے لیے {word} لکھیں',
  'account.delete.action': 'میرا اکاؤنٹ حذف کریں',

  // ------------------------------------------------- area string files
  ...urDonorMain,
  ...urDonorMore,
  ...urReceiver,
  ...urRequests,
  ...urComms,
  ...urAdmin,
  ...urServerErrors,
  ...urEnums,
  ...urScheduling,
  ...urChatCalls,
  ...urLegal,
};

/// Urdu for English messages produced by non-localized code (Validators,
/// AuthService, server errors), looked up by exact English text.
const Map<String, String> urMessages = {
  // Validators
  'Please enter your email': 'براہ کرم اپنی ای میل درج کریں',
  'Please enter a valid email address': 'براہ کرم درست ای میل پتہ درج کریں',
  'Please enter your full name': 'براہ کرم اپنا پورا نام درج کریں',
  'Name must be at least 3 characters': 'نام کم از کم 3 حروف کا ہونا چاہیے',
  'Name must be at most 60 characters': 'نام زیادہ سے زیادہ 60 حروف کا ہو سکتا ہے',
  'Name can only contain letters, spaces, dots and hyphens':
      'نام میں صرف حروف، خالی جگہ، نقطے اور ہائفن ہو سکتے ہیں',
  'At least 10 characters': 'کم از کم 10 حروف',
  'An uppercase letter': 'ایک بڑا انگریزی حرف',
  'A lowercase letter': 'ایک چھوٹا انگریزی حرف',
  'A number': 'ایک ہندسہ',
  r'A symbol (e.g. ! @ # $)': r'ایک علامت (مثلاً ! @ # $)',
  'Please enter a password': 'براہ کرم پاس ورڈ درج کریں',
  'Please enter your password': 'براہ کرم اپنا پاس ورڈ درج کریں',
  'Please confirm your password': 'براہ کرم پاس ورڈ کی تصدیق کریں',
  'Passwords do not match': 'پاس ورڈ مماثل نہیں ہیں',
  'Please enter your phone number': 'براہ کرم اپنا فون نمبر درج کریں',
  'Use 03XXXXXXXXX or +923XXXXXXXXX': '03XXXXXXXXX یا +923XXXXXXXXX استعمال کریں',
  'Please enter your CNIC': 'براہ کرم اپنا شناختی کارڈ نمبر درج کریں',
  'CNIC must be 13 digits (e.g. 35202-1234567-1)':
      'شناختی کارڈ نمبر 13 ہندسوں کا ہونا چاہیے (مثلاً 35202-1234567-1)',
  'Enter the 6-digit code': '6 ہندسوں کا کوڈ درج کریں',
  // AuthService
  'That email address is not valid.': 'یہ ای میل پتہ درست نہیں ہے۔',
  'This account has been disabled. Please contact support.':
      'یہ اکاؤنٹ غیر فعال کر دیا گیا ہے۔ براہ کرم سپورٹ سے رابطہ کریں۔',
  'Incorrect email or password.': 'ای میل یا پاس ورڈ غلط ہے۔',
  'An account already exists with this email. Try signing in.':
      'اس ای میل سے اکاؤنٹ پہلے سے موجود ہے۔ سائن اِن کرنے کی کوشش کریں۔',
  'Please choose a stronger password.': 'براہ کرم زیادہ مضبوط پاس ورڈ منتخب کریں۔',
  'This sign-in method is not enabled.': 'سائن اِن کا یہ طریقہ فعال نہیں ہے۔',
  'Too many attempts. Please wait a few minutes and try again.':
      'بہت زیادہ کوششیں۔ چند منٹ انتظار کر کے دوبارہ کوشش کریں۔',
  'No internet connection. Please check your network.':
      'انٹرنیٹ کنکشن نہیں ہے۔ براہ کرم اپنا نیٹ ورک چیک کریں۔',
  'Please sign in again to continue.': 'جاری رکھنے کے لیے دوبارہ سائن اِن کریں۔',
  'Your session has expired. Please sign in again.':
      'آپ کا سیشن ختم ہو گیا ہے۔ براہ کرم دوبارہ سائن اِن کریں۔',
  'That phone number is not valid.': 'یہ فون نمبر درست نہیں ہے۔',
  'The code is incorrect. Please check and try again.':
      'کوڈ غلط ہے۔ براہ کرم چیک کر کے دوبارہ کوشش کریں۔',
  'The code has expired. Please request a new one.':
      'کوڈ کی میعاد ختم ہو گئی ہے۔ براہ کرم نیا کوڈ منگوائیں۔',
  'SMS limit reached. Please try again later.':
      'ایس ایم ایس کی حد پوری ہو گئی۔ براہ کرم بعد میں کوشش کریں۔',
  'This phone number is already linked to another account.':
      'یہ فون نمبر پہلے ہی کسی دوسرے اکاؤنٹ سے منسلک ہے۔',
  'Please enter your email.': 'براہ کرم اپنی ای میل درج کریں۔',
  'Something went wrong. Please try again.': 'کچھ غلط ہو گیا۔ براہ کرم دوبارہ کوشش کریں۔',
  'We could not create your profile. Please check your connection and try again.':
      'ہم آپ کی پروفائل نہیں بنا سکے۔ کنکشن چیک کر کے دوبارہ کوشش کریں۔',
  'Your profile could not be found. Please sign up again or contact support.':
      'آپ کی پروفائل نہیں ملی۔ دوبارہ سائن اپ کریں یا سپورٹ سے رابطہ کریں۔',
  'Your account has been suspended. Please contact support.':
      'آپ کا اکاؤنٹ معطل کر دیا گیا ہے۔ براہ کرم سپورٹ سے رابطہ کریں۔',
  'Please sign in again to verify your phone.':
      'فون کی تصدیق کے لیے دوبارہ سائن اِن کریں۔',
  'Phone verified, but we could not save it. Please try again.':
      'فون کی تصدیق ہو گئی لیکن محفوظ نہیں ہو سکا۔ براہ کرم دوبارہ کوشش کریں۔',
  // Account service / server
  'Please sign in to continue.': 'جاری رکھنے کے لیے سائن اِن کریں۔',
  'For your security, please sign in again before deleting your account.':
      'آپ کی حفاظت کے لیے اکاؤنٹ حذف کرنے سے پہلے دوبارہ سائن اِن کریں۔',
  'Your account is suspended. Please contact support to delete it.':
      'آپ کا اکاؤنٹ معطل ہے۔ اسے حذف کرنے کے لیے سپورٹ سے رابطہ کریں۔',
  'Type DELETE to confirm.': 'تصدیق کے لیے DELETE لکھیں۔',
  // area message maps
  ...urDonorMainMessages,
  ...urDonorMoreMessages,
  ...urReceiverMessages,
  ...urRequestsMessages,
  ...urCommsMessages,
  ...urAdminMessages,
  ...urServerErrorsMessages,
  ...urEnumsMessages,
  ...urSchedulingMessages,
  ...urChatCallsMessages,
};
