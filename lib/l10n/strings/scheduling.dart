// Area strings (scheduling): donation appointments, hospital directory /
// picker, admin hospitals + blood drives. English and Urdu side by side; same
// keys in both. Spread into enStrings / urStrings in ../strings_en.dart and
// ../strings_ur.dart.

const Map<String, String> enScheduling = {
  // ----------------------------------------------------------- schedule
  'schedule.title': 'Schedule donation',
  'schedule.action': 'Schedule donation',
  'schedule.hospital': 'Hospital',
  'schedule.chooseHospital': 'Choose a hospital',
  'schedule.date': 'Date',
  'schedule.time': 'Time',
  'schedule.pickDate': 'Choose a date',
  'schedule.pickTime': 'Choose a time',
  'schedule.age': 'Your age (years)',
  'schedule.weight': 'Your weight (kg)',
  'schedule.selfCheck': 'Quick self-check',
  'schedule.selfCheck.hint':
      'Donors must be 18–65 years old and weigh at least 50 kg.',
  'schedule.confirm': 'I confirm these details are true.',
  'schedule.confirmRequired': 'Please confirm your details.',
  'schedule.disclaimer':
      'This self-check is not medical clearance. Hospital staff will check your health before you donate.',
  'schedule.earliest': 'Earliest date you can book: {date}',
  'schedule.notYet':
      'You can book once your next eligible date ({date}) is within 60 days.',
  'schedule.linkedRequest': 'Linked to a blood request',
  'schedule.submit': 'Book appointment',
  'schedule.booked':
      'Appointment booked. We will remind you 24 hours and 2 hours before.',
  'schedule.err.ageRequired': 'Enter your age',
  'schedule.err.ageWhole': 'Enter your age in whole years',
  'schedule.err.ageRange': 'Donors must be 18–65 years old',
  'schedule.err.weightRequired': 'Enter your weight',
  'schedule.err.weightInvalid': 'Enter a valid weight in kg',
  'schedule.err.weightMin': 'Donors must weigh at least 50 kg',
  'schedule.err.timeRequired': 'Choose a date and time.',
  'schedule.err.past': 'Choose a time at least 30 minutes from now.',
  'schedule.err.tooFar': 'You can book at most 60 days ahead.',
  'schedule.err.notEligible':
      'This is before your next eligible date (90-day rule).',
  'schedule.err.hospitalRequired': 'Choose a hospital.',

  // ------------------------------------------------------- appointments
  'appointments.title': 'Your appointments',
  'appointments.noneBody':
      'No upcoming appointments. Book a time at a hospital and we will remind you before it.',
  'appointments.when': '{date} at {time}',
  'appointments.next': 'Next donation appointment',
  'appointments.cancel': 'Cancel appointment',
  'appointments.cancelTitle': 'Cancel this appointment?',
  'appointments.cancelBody':
      'The hospital is not told automatically. Call them if you arranged anything with them.',
  'appointments.keep': 'Keep it',
  'appointments.cancelled': 'Appointment cancelled.',

  // ---------------------------------------------------- hospital picker
  'hospitals.picker.listed': 'Hospitals in the directory',
  'hospitals.picker.places': 'Places on the map',
  'hospitals.picker.fromDirectory': 'From the hospital directory',
  'hospitals.verifiedIn': 'Verified · {city}',
  'hospitals.suggest.action': 'Suggest adding this hospital',
  'hospitals.suggest.done': 'Suggested. Thank you!',
  'hospitals.suggest.sent': 'Thanks! An admin will review your suggestion.',

  // ------------------------------------------- admin hospitals + drives
  'admin.section.hospitals': 'Hospitals & drives',
  'admin.hospitals.tab.hospitals': 'Hospitals',
  'admin.hospitals.tab.suggestions': 'Suggestions',
  'admin.hospitals.tab.drives': 'Blood drives',
  'admin.hospitals.add': 'Add hospital',
  'admin.hospitals.edit': 'Edit hospital',
  'admin.hospitals.empty':
      'No hospitals yet. Add real hospitals so donors can pick them.',
  'admin.hospitals.loadFailed': 'Could not load the list. Tap to try again.',
  'admin.hospitals.name': 'Name (English)',
  'admin.hospitals.nameUr': 'Name (Urdu, optional)',
  'admin.hospitals.city': 'City',
  'admin.hospitals.phone': 'Phone (optional)',
  'admin.hospitals.phoneInvalid': 'Enter a valid phone number',
  'admin.hospitals.pickLocation': 'Pick the location on the map',
  'admin.hospitals.required': 'Required',
  'admin.hospitals.verified': 'Verified',
  'admin.hospitals.verifiedHint':
      'Turn on after confirming the hospital details.',
  'admin.hospitals.verify': 'Mark verified',
  'admin.hospitals.unverify': 'Remove verification',
  'admin.hospitals.saved': 'Saved.',
  'admin.hospitals.deleted': 'Deleted.',
  'admin.hospitals.deleteTitle': 'Delete "{name}"?',
  'admin.hospitals.deleteBody':
      'This cannot be undone. Existing appointments keep their copy of the details.',
  'admin.hospitals.noSuggestions': 'No pending suggestions.',
  'admin.hospitals.accept': 'Add to directory',
  'admin.hospitals.dismiss': 'Dismiss',
  'admin.hospitals.dismissed': 'Suggestion dismissed.',
  'admin.drives.add': 'Add blood drive',
  'admin.drives.edit': 'Edit blood drive',
  'admin.drives.empty': 'No blood drives yet.',
  'admin.drives.title': 'Title',
  'admin.drives.description': 'Description',
  'admin.drives.organizer': 'Organiser (optional)',
  'admin.drives.location': 'Location',
  'admin.drives.start': 'Starts',
  'admin.drives.end': 'Ends',
  'admin.drives.groups': 'Blood groups needed',
  'admin.drives.target': 'Target donations',
  'admin.drives.current': 'Donations so far',
  'admin.drives.numberInvalid': 'Enter a whole number',
  'admin.drives.datesRequired': 'Choose the start and end times.',
  'admin.drives.endAfterStart': 'The drive must end after it starts.',
  'admin.drives.groupsRequired': 'Choose at least one blood group.',
  'admin.drives.saved': 'Blood drive saved.',
  'admin.drives.deleted': 'Blood drive deleted.',
  'admin.drives.ended': 'Ended',
};

const Map<String, String> urScheduling = {
  // ----------------------------------------------------------- schedule
  'schedule.title': 'عطیے کا وقت مقرر کریں',
  'schedule.action': 'عطیے کا وقت مقرر کریں',
  'schedule.hospital': 'ہسپتال',
  'schedule.chooseHospital': 'ہسپتال منتخب کریں',
  'schedule.date': 'تاریخ',
  'schedule.time': 'وقت',
  'schedule.pickDate': 'تاریخ منتخب کریں',
  'schedule.pickTime': 'وقت منتخب کریں',
  'schedule.age': 'آپ کی عمر (سال)',
  'schedule.weight': 'آپ کا وزن (کلوگرام)',
  'schedule.selfCheck': 'فوری خود جانچ',
  'schedule.selfCheck.hint':
      'ڈونر کی عمر 18 سے 65 سال اور وزن کم از کم 50 کلوگرام ہونا چاہیے۔',
  'schedule.confirm': 'میں تصدیق کرتا/کرتی ہوں کہ یہ معلومات درست ہیں۔',
  'schedule.confirmRequired': 'براہ کرم اپنی معلومات کی تصدیق کریں۔',
  'schedule.disclaimer':
      'یہ خود جانچ طبی اجازت نہیں ہے۔ عطیے سے پہلے ہسپتال کا عملہ آپ کی صحت کا معائنہ کرے گا۔',
  'schedule.earliest': 'سب سے پہلی تاریخ جس کے لیے آپ وقت لے سکتے ہیں: {date}',
  'schedule.notYet':
      'جب آپ کی اگلی اہل تاریخ ({date}) 60 دن کے اندر ہو گی تب آپ وقت لے سکیں گے۔',
  'schedule.linkedRequest': 'خون کی درخواست سے منسلک',
  'schedule.submit': 'وقت بک کریں',
  'schedule.booked':
      'وقت بک ہو گیا۔ ہم آپ کو 24 گھنٹے اور 2 گھنٹے پہلے یاد دلائیں گے۔',
  'schedule.err.ageRequired': 'اپنی عمر درج کریں',
  'schedule.err.ageWhole': 'عمر پورے سالوں میں درج کریں',
  'schedule.err.ageRange': 'ڈونر کی عمر 18 سے 65 سال ہونی چاہیے',
  'schedule.err.weightRequired': 'اپنا وزن درج کریں',
  'schedule.err.weightInvalid': 'کلوگرام میں درست وزن درج کریں',
  'schedule.err.weightMin': 'ڈونر کا وزن کم از کم 50 کلوگرام ہونا چاہیے',
  'schedule.err.timeRequired': 'تاریخ اور وقت منتخب کریں۔',
  'schedule.err.past': 'اب سے کم از کم 30 منٹ بعد کا وقت منتخب کریں۔',
  'schedule.err.tooFar': 'آپ زیادہ سے زیادہ 60 دن آگے کا وقت لے سکتے ہیں۔',
  'schedule.err.notEligible':
      'یہ آپ کی اگلی اہل تاریخ سے پہلے ہے (90 دن کا اصول)۔',
  'schedule.err.hospitalRequired': 'ہسپتال منتخب کریں۔',

  // ------------------------------------------------------- appointments
  'appointments.title': 'آپ کی ملاقاتیں',
  'appointments.noneBody':
      'کوئی آنے والی ملاقات نہیں۔ کسی ہسپتال میں وقت بک کریں، ہم آپ کو پہلے سے یاد دلائیں گے۔',
  'appointments.when': '{date}، {time}',
  'appointments.next': 'عطیے کی اگلی ملاقات',
  'appointments.cancel': 'ملاقات منسوخ کریں',
  'appointments.cancelTitle': 'کیا یہ ملاقات منسوخ کریں؟',
  'appointments.cancelBody':
      'ہسپتال کو خود بخود اطلاع نہیں دی جاتی۔ اگر آپ نے ان سے کچھ طے کیا تھا تو انہیں کال کریں۔',
  'appointments.keep': 'برقرار رکھیں',
  'appointments.cancelled': 'ملاقات منسوخ ہو گئی۔',

  // ---------------------------------------------------- hospital picker
  'hospitals.picker.listed': 'فہرست میں موجود ہسپتال',
  'hospitals.picker.places': 'نقشے پر جگہیں',
  'hospitals.picker.fromDirectory': 'ہسپتالوں کی فہرست سے',
  'hospitals.verifiedIn': 'تصدیق شدہ · {city}',
  'hospitals.suggest.action': 'یہ ہسپتال فہرست میں شامل کرنے کی تجویز دیں',
  'hospitals.suggest.done': 'تجویز بھیج دی گئی۔ شکریہ!',
  'hospitals.suggest.sent': 'شکریہ! ایڈمن آپ کی تجویز کا جائزہ لے گا۔',

  // ------------------------------------------- admin hospitals + drives
  'admin.section.hospitals': 'ہسپتال اور ڈرائیوز',
  'admin.hospitals.tab.hospitals': 'ہسپتال',
  'admin.hospitals.tab.suggestions': 'تجاویز',
  'admin.hospitals.tab.drives': 'بلڈ ڈرائیوز',
  'admin.hospitals.add': 'ہسپتال شامل کریں',
  'admin.hospitals.edit': 'ہسپتال میں ترمیم کریں',
  'admin.hospitals.empty':
      'ابھی کوئی ہسپتال نہیں۔ اصل ہسپتال شامل کریں تاکہ ڈونرز انہیں منتخب کر سکیں۔',
  'admin.hospitals.loadFailed':
      'فہرست لوڈ نہیں ہو سکی۔ دوبارہ کوشش کے لیے ٹیپ کریں۔',
  'admin.hospitals.name': 'نام (انگریزی)',
  'admin.hospitals.nameUr': 'نام (اردو، اختیاری)',
  'admin.hospitals.city': 'شہر',
  'admin.hospitals.phone': 'فون (اختیاری)',
  'admin.hospitals.phoneInvalid': 'درست فون نمبر درج کریں',
  'admin.hospitals.pickLocation': 'نقشے پر مقام منتخب کریں',
  'admin.hospitals.required': 'لازمی',
  'admin.hospitals.verified': 'تصدیق شدہ',
  'admin.hospitals.verifiedHint': 'ہسپتال کی تفصیلات کی تصدیق کے بعد آن کریں۔',
  'admin.hospitals.verify': 'تصدیق شدہ قرار دیں',
  'admin.hospitals.unverify': 'تصدیق ختم کریں',
  'admin.hospitals.saved': 'محفوظ ہو گیا۔',
  'admin.hospitals.deleted': 'حذف ہو گیا۔',
  'admin.hospitals.deleteTitle': '"{name}" حذف کریں؟',
  'admin.hospitals.deleteBody':
      'یہ عمل واپس نہیں ہو سکتا۔ موجودہ ملاقاتوں میں تفصیلات کی اپنی نقل محفوظ رہتی ہے۔',
  'admin.hospitals.noSuggestions': 'کوئی زیرِ التوا تجویز نہیں۔',
  'admin.hospitals.accept': 'فہرست میں شامل کریں',
  'admin.hospitals.dismiss': 'مسترد کریں',
  'admin.hospitals.dismissed': 'تجویز مسترد کر دی گئی۔',
  'admin.drives.add': 'بلڈ ڈرائیو شامل کریں',
  'admin.drives.edit': 'بلڈ ڈرائیو میں ترمیم کریں',
  'admin.drives.empty': 'ابھی کوئی بلڈ ڈرائیو نہیں۔',
  'admin.drives.title': 'عنوان',
  'admin.drives.description': 'تفصیل',
  'admin.drives.organizer': 'منتظم (اختیاری)',
  'admin.drives.location': 'مقام',
  'admin.drives.start': 'آغاز',
  'admin.drives.end': 'اختتام',
  'admin.drives.groups': 'درکار بلڈ گروپس',
  'admin.drives.target': 'عطیات کا ہدف',
  'admin.drives.current': 'اب تک عطیات',
  'admin.drives.numberInvalid': 'پورا عدد درج کریں',
  'admin.drives.datesRequired': 'آغاز اور اختتام کا وقت منتخب کریں۔',
  'admin.drives.endAfterStart': 'ڈرائیو کا اختتام آغاز کے بعد ہونا چاہیے۔',
  'admin.drives.groupsRequired': 'کم از کم ایک بلڈ گروپ منتخب کریں۔',
  'admin.drives.saved': 'بلڈ ڈرائیو محفوظ ہو گئی۔',
  'admin.drives.deleted': 'بلڈ ڈرائیو حذف ہو گئی۔',
  'admin.drives.ended': 'ختم ہو چکی',
};

/// Urdu for English HttpsError messages from functions/src/callables/
/// appointments.ts and hospitals.ts (looked up by AppLocalizations.m).
const Map<String, String> urSchedulingMessages = {
  'Only donors can schedule a donation.':
      'صرف ڈونرز ہی عطیے کا وقت مقرر کر سکتے ہیں۔',
  'You already have an upcoming appointment. Cancel it to book another.':
      'آپ کی پہلے سے ایک ملاقات طے ہے۔ نئی بک کرنے کے لیے اسے منسوخ کریں۔',
  'Choose a time at least 30 minutes from now.':
      'اب سے کم از کم 30 منٹ بعد کا وقت منتخب کریں۔',
  'You can book at most 60 days ahead.':
      'آپ زیادہ سے زیادہ 60 دن آگے کا وقت لے سکتے ہیں۔',
  'Choose a date and time.': 'تاریخ اور وقت منتخب کریں۔',
  'Choose a hospital.': 'ہسپتال منتخب کریں۔',
  'Hospital not found.': 'ہسپتال نہیں ملا۔',
  'Appointment not found.': 'ملاقات نہیں ملی۔',
  'You can only cancel your own appointments.':
      'آپ صرف اپنی ملاقاتیں منسوخ کر سکتے ہیں۔',
  'Only scheduled appointments can be cancelled.':
      'صرف طے شدہ ملاقاتیں ہی منسوخ کی جا سکتی ہیں۔',
  'Enter your age in whole years.': 'عمر پورے سالوں میں درج کریں۔',
  'Donors must be 18–65 years old.': 'ڈونر کی عمر 18 سے 65 سال ہونی چاہیے۔',
  'Donors must weigh at least 50 kg.':
      'ڈونر کا وزن کم از کم 50 کلوگرام ہونا چاہیے۔',
  'You have sent many suggestions today. Please try again tomorrow.':
      'آپ آج کئی تجاویز بھیج چکے ہیں۔ براہ کرم کل دوبارہ کوشش کریں۔',
  'Blood drive not found.': 'بلڈ ڈرائیو نہیں ملی۔',
  'Suggestion not found.': 'تجویز نہیں ملی۔',
};
