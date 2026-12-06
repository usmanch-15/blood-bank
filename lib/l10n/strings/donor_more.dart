// Area strings (donor_more): donation history, rewards, certificates,
// donor profile, verification upload. English and Urdu side by side; same
// keys in both. Spread into enStrings / urStrings in ../strings_en.dart and
// ../strings_ur.dart.

const Map<String, String> enDonorMore = {
  // ------------------------------------------------------------ history
  'history.title': 'Donation history',
  'history.signInAgain': 'Please sign in again.',
  'history.empty.title': 'No donations yet',
  'history.empty.body':
      'When a requester confirms they received your blood, the donation appears here and you earn 50 points.',
  'history.stat.confirmed': 'Confirmed',
  'history.stat.points': 'Points earned',
  'history.note.youDisputed': 'You raised a dispute. An admin will review it.',
  'history.note.requesterDisputed':
      'The requester raised a dispute. An admin will review it.',
  'history.note.cancelledPointsRemoved':
      'Cancelled after admin review — points were removed.',
  'history.note.cancelled': 'Cancelled after admin review.',
  'history.note.kept': 'Kept as confirmed after admin review.',
  'history.donation': 'Donation',
  'history.plusPoints': '+{points} points',
  'history.acknowledged': 'Acknowledged',
  'history.certificate': 'Certificate',
  'history.acknowledge': 'Acknowledge',
  'history.dispute': 'Dispute',
  'history.acknowledgedSnack': 'Thank you — donation acknowledged.',
  'history.disputeSent': 'Dispute sent. An admin will review it.',
  'history.dispute.title': 'Dispute this donation',
  'history.dispute.body':
      'An admin will review the record. Points stay as they are until a decision is made.',
  'history.dispute.reason.did_not_happen': 'The donation did not happen',
  'history.dispute.reason.wrong_details': 'The details are wrong',
  'history.dispute.reason.blood_not_received': 'The blood was not received',
  'history.dispute.reason.other': 'Other',
  'history.dispute.detailsRequired': 'Details (required)',
  'history.dispute.detailsOptional': 'Details (optional)',
  'history.dispute.describe': 'Please describe the problem',
  'history.dispute.send': 'Send dispute',

  // ------------------------------------------------------------ rewards
  'rewards.title': 'Rewards',
  'rewards.profileNotFound': 'Profile not found',
  'rewards.tierDonor': '{tier} donor',
  'rewards.toSpend': '{points} points to spend',
  'rewards.confirmedDonations.one': '{count} confirmed donation',
  'rewards.confirmedDonations.other': '{count} confirmed donations',
  'rewards.lifetime': '{points} lifetime points (decides your tier)',
  'rewards.topTier': 'You have reached the highest tier. Thank you!',
  'rewards.pointsToNext': '{points} points to {tier}',
  'rewards.aboutMore.one': '(about {count} more donation)',
  'rewards.aboutMore.other': '(about {count} more donations)',
  'rewards.howToEarn': 'How to earn points',
  'rewards.perDonation': '+{points} points per confirmed donation',
  'rewards.perDonation.subtitle':
      'Points are added automatically when the requester confirms they received your blood.',
  'rewards.acceptNoPoints': 'Accepting a request does not earn points',
  'rewards.acceptNoPoints.subtitle': 'Only confirmed donations count.',
  'rewards.tiers': 'Tiers',
  'rewards.minPoints': '{points}+ points',
  'rewards.current': 'Current',
  'rewards.usePoints': 'Use your points',
  'rewards.usePoints.subtitle':
      'Redeeming spends points but never lowers your tier.',
  'rewards.certificates': 'Certificates',
  'rewards.myCertificates': 'My donation certificates',
  'rewards.myCertificates.subtitle':
      'Download, print or share a PDF for each confirmed donation.',
  'rewards.verifyCertificate': 'Verify a certificate',
  'rewards.verifyCertificate.subtitle': 'Enter or paste a BLOODBANK-CERT code.',
  'rewards.noRewards': 'No rewards yet',
  'rewards.noRewards.subtitle': 'Keep donating — rewards will appear here.',
  'rewards.stockLeft': '{count} left',
  'rewards.redeem': 'Redeem',
  'rewards.blocker.unavailable': 'Not available right now',
  'rewards.blocker.outOfStock': 'Out of stock',
  'rewards.blocker.needsMore.one': 'Needs {count} more point',
  'rewards.blocker.needsMore.other': 'Needs {count} more points',
  'rewards.redeemTitle': 'Redeem "{title}"?',
  'rewards.redeemBody':
      '{points} points will be deducted. Your tier stays the same. An admin will contact you to hand over the reward.',
  'rewards.redeemFor': 'Redeem for {points} points',
  'rewards.redeemed': 'Redeemed! You can follow it under "My redemptions".',
  'rewards.myRedemptions': 'My redemptions',
  'rewards.refunded': 'points refunded',
  'rewards.redemption.pending': 'Pending',
  'rewards.redemption.fulfilled': 'Fulfilled',
  'rewards.redemption.cancelled': 'Cancelled',

  // ------------------------------------------------------- certificates
  'cert.onlyCompleted':
      'Certificates are available for completed donations only.',
  'cert.title': 'Donation certificate',
  'cert.share': 'Share PDF',
  'cert.print': 'Print or save as PDF',
  'cert.openFailed': 'Could not open the certificate. Please try again.',
  'cert.verify.badCode': 'Enter a code like {example}',
  'cert.verify.failed':
      'Could not verify right now. Check your connection and try again.',
  'cert.verify.intro':
      'Enter the code printed under the QR code on a Blood Connect donation certificate.',
  'cert.verify.code': 'Certificate code',
  'cert.verify.paste': 'Paste',
  'cert.verify.action': 'Verify certificate',
  'cert.verify.donor': 'Donor',
  'cert.verify.date': 'Date',
  'cert.verify.hospital': 'Hospital',

  // ------------------------------------------------------------ profile
  'profile.contactLoadFailed': 'Could not load your phone and CNIC.',
  'profile.discard.title': 'Discard changes?',
  'profile.discard.body': 'Your profile edits have not been saved.',
  'profile.discard.keep': 'Keep editing',
  'profile.discard.action': 'Discard',
  'profile.phoneForCnic': 'Add your phone number to save your CNIC.',
  'profile.saved': 'Profile saved',
  'profile.saveFailed': 'Could not save your profile. {error}',
  'profile.locationShared':
      'Approximate location shared (about 1 km accuracy).',
  'profile.locationOff': 'Location sharing turned off.',
  'profile.locationUpdated': 'Approximate location updated.',
  'profile.locationUnavailable':
      'Could not get your location. Turn on location and allow access, then try again.',
  'profile.photosFailed': 'Could not open your photos.',
  'profile.photoUpdated': 'Profile photo updated.',
  'profile.photoFailed': 'Photo upload failed. {error}',
  'profile.signOutUnsaved': 'Your unsaved profile changes will be lost.',
  'profile.verifiedDonor': 'Verified donor',
  'profile.photo': 'Profile photo',
  'profile.changePhoto': 'Change photo',
  'profile.viewVerification': 'View verification status',
  'profile.getVerified': 'Get verified',
  'profile.section.public': 'Public profile',
  'profile.bloodGroupWarning':
      'Changing your blood group changes which requests you are matched with. Only change it if you are sure.',
  'profile.city': 'City',
  'profile.cityTooLong': 'City name is too long',
  'profile.section.private':
      'Private contact (only you and admins can see this)',
  'profile.verifySms': 'Verify this number by SMS',
  'profile.saveChanges': 'Save changes',
  'profile.allSaved': 'All changes saved',
  'profile.discardChanges': 'Discard changes',
  'profile.section.location': 'Location',
  'profile.shareLocation.subtitle':
      'Rounded to about 1 km. Lets nearby requesters find you. Turning it off removes it from your profile.',
  'profile.updateLocation': 'Update my approximate location',
  'profile.locationNotSet': 'Not set',
  'profile.locationSaved': 'Saved: {coords}',
  'profile.section.more': 'More',
  'profile.eligibility': 'Eligibility',

  // ------------------------------------------------- verification upload
  'verifyUpload.notPhoto': 'Please choose a photo (JPG or PNG).',
  'verifyUpload.tooLarge':
      'That file is larger than 5 MB. Please choose a smaller photo.',
  'verifyUpload.openFailed':
      'Could not open the photo. Check camera / photo permissions.',
  'verifyUpload.uploading': 'Uploading {n} of {total}…',
  'verifyUpload.submitting': 'Submitting…',
  'verifyUpload.submitted':
      'Submitted. An admin will review your documents and notify you.',
  'verifyUpload.uploadFailed':
      'Upload failed. Check your connection and try again.',
  'verifyUpload.intro':
      'Verified donors get a badge that helps receivers trust them. Upload a clear photo of an official document. Only Blood Connect admins can see these files.',
  'verifyUpload.alreadyVerified': 'You are already verified',
  'verifyUpload.underReview': 'Your documents are being reviewed',
  'verifyUpload.docType': 'Document type',
  'verifyUpload.docType.cnic': 'CNIC (front)',
  'verifyUpload.docType.donor_card': 'Blood donor card',
  'verifyUpload.docType.medical_report': 'Blood test / medical report',
  'verifyUpload.docType.other': 'Other document',
  'verifyUpload.photoN': 'Document photo {n}',
  'verifyUpload.removePhoto': 'Remove photo',
  'verifyUpload.takePhoto': 'Take photo',
  'verifyUpload.gallery': 'Choose from gallery',
  'verifyUpload.limits': 'Up to 3 photos, each under 5 MB.',
  'verifyUpload.note': 'Note for the admin (optional)',
  'verifyUpload.submit': 'Submit for verification',
  'verifyUpload.status.pending': 'pending',
  'verifyUpload.status.approved': 'approved',
  'verifyUpload.status.rejected': 'rejected',
  'verifyUpload.status.revoked': 'revoked',
  'verifyUpload.lastSubmission': 'Last submission: {status}',
  'verifyUpload.sent': 'Sent {date}',
};

const Map<String, String> urDonorMore = {
  // ------------------------------------------------------------ history
  'history.title': 'عطیات کی تاریخ',
  'history.signInAgain': 'براہ کرم دوبارہ سائن اِن کریں۔',
  'history.empty.title': 'ابھی تک کوئی عطیہ نہیں',
  'history.empty.body':
      'جب درخواست دہندہ تصدیق کرے گا کہ اسے آپ کا خون مل گیا ہے، تو عطیہ یہاں نظر آئے گا اور آپ کو 50 پوائنٹس ملیں گے۔',
  'history.stat.confirmed': 'تصدیق شدہ',
  'history.stat.points': 'حاصل کردہ پوائنٹس',
  'history.note.youDisputed':
      'آپ نے اعتراض درج کیا ہے۔ ایڈمن اس کا جائزہ لے گا۔',
  'history.note.requesterDisputed':
      'درخواست دہندہ نے اعتراض درج کیا ہے۔ ایڈمن اس کا جائزہ لے گا۔',
  'history.note.cancelledPointsRemoved':
      'ایڈمن کے جائزے کے بعد منسوخ — پوائنٹس واپس لے لیے گئے۔',
  'history.note.cancelled': 'ایڈمن کے جائزے کے بعد منسوخ۔',
  'history.note.kept': 'ایڈمن کے جائزے کے بعد تصدیق شدہ برقرار رکھا گیا۔',
  'history.donation': 'عطیہ',
  'history.plusPoints': '+{points} پوائنٹس',
  'history.acknowledged': 'تسلیم شدہ',
  'history.certificate': 'سرٹیفکیٹ',
  'history.acknowledge': 'تسلیم کریں',
  'history.dispute': 'اعتراض',
  'history.acknowledgedSnack': 'شکریہ — عطیہ تسلیم کر لیا گیا۔',
  'history.disputeSent': 'اعتراض بھیج دیا گیا۔ ایڈمن اس کا جائزہ لے گا۔',
  'history.dispute.title': 'اس عطیے پر اعتراض کریں',
  'history.dispute.body':
      'ایڈمن ریکارڈ کا جائزہ لے گا۔ فیصلہ ہونے تک پوائنٹس جوں کے توں رہیں گے۔',
  'history.dispute.reason.did_not_happen': 'عطیہ نہیں ہوا',
  'history.dispute.reason.wrong_details': 'تفصیلات غلط ہیں',
  'history.dispute.reason.blood_not_received': 'خون موصول نہیں ہوا',
  'history.dispute.reason.other': 'دیگر',
  'history.dispute.detailsRequired': 'تفصیلات (لازمی)',
  'history.dispute.detailsOptional': 'تفصیلات (اختیاری)',
  'history.dispute.describe': 'براہ کرم مسئلہ بیان کریں',
  'history.dispute.send': 'اعتراض بھیجیں',

  // ------------------------------------------------------------ rewards
  'rewards.title': 'انعامات',
  'rewards.profileNotFound': 'پروفائل نہیں ملی',
  'rewards.tierDonor': '{tier} ڈونر',
  'rewards.toSpend': 'خرچ کرنے کے لیے {points} پوائنٹس',
  'rewards.confirmedDonations.one': '{count} تصدیق شدہ عطیہ',
  'rewards.confirmedDonations.other': '{count} تصدیق شدہ عطیات',
  'rewards.lifetime': 'مجموعی {points} پوائنٹس (انہی سے آپ کا درجہ طے ہوتا ہے)',
  'rewards.topTier': 'آپ سب سے اونچے درجے تک پہنچ گئے ہیں۔ شکریہ!',
  'rewards.pointsToNext': '{tier} تک {points} پوائنٹس باقی',
  'rewards.aboutMore.one': '(تقریباً {count} مزید عطیہ)',
  'rewards.aboutMore.other': '(تقریباً {count} مزید عطیات)',
  'rewards.howToEarn': 'پوائنٹس کیسے حاصل کریں',
  'rewards.perDonation': 'ہر تصدیق شدہ عطیے پر +{points} پوائنٹس',
  'rewards.perDonation.subtitle':
      'جب درخواست دہندہ خون ملنے کی تصدیق کرتا ہے تو پوائنٹس خود بخود شامل ہو جاتے ہیں۔',
  'rewards.acceptNoPoints': 'درخواست قبول کرنے پر پوائنٹس نہیں ملتے',
  'rewards.acceptNoPoints.subtitle': 'صرف تصدیق شدہ عطیات شمار ہوتے ہیں۔',
  'rewards.tiers': 'درجے',
  'rewards.minPoints': '{points}+ پوائنٹس',
  'rewards.current': 'موجودہ',
  'rewards.usePoints': 'اپنے پوائنٹس استعمال کریں',
  'rewards.usePoints.subtitle':
      'انعام لینے سے پوائنٹس خرچ ہوتے ہیں لیکن آپ کا درجہ کبھی کم نہیں ہوتا۔',
  'rewards.certificates': 'سرٹیفکیٹس',
  'rewards.myCertificates': 'میرے عطیہ سرٹیفکیٹس',
  'rewards.myCertificates.subtitle':
      'ہر تصدیق شدہ عطیے کی PDF ڈاؤن لوڈ، پرنٹ یا شیئر کریں۔',
  'rewards.verifyCertificate': 'سرٹیفکیٹ کی تصدیق کریں',
  'rewards.verifyCertificate.subtitle':
      'BLOODBANK-CERT کوڈ درج یا پیسٹ کریں۔',
  'rewards.noRewards': 'ابھی کوئی انعام دستیاب نہیں',
  'rewards.noRewards.subtitle': 'عطیہ دیتے رہیں — انعامات یہاں نظر آئیں گے۔',
  'rewards.stockLeft': '{count} باقی',
  'rewards.redeem': 'حاصل کریں',
  'rewards.blocker.unavailable': 'فی الحال دستیاب نہیں',
  'rewards.blocker.outOfStock': 'اسٹاک ختم',
  'rewards.blocker.needsMore.one': 'مزید {count} پوائنٹ درکار',
  'rewards.blocker.needsMore.other': 'مزید {count} پوائنٹس درکار',
  'rewards.redeemTitle': 'کیا "{title}" حاصل کریں؟',
  'rewards.redeemBody':
      '{points} پوائنٹس کاٹ لیے جائیں گے۔ آپ کا درجہ وہی رہے گا۔ انعام دینے کے لیے ایڈمن آپ سے رابطہ کرے گا۔',
  'rewards.redeemFor': '{points} پوائنٹس میں حاصل کریں',
  'rewards.redeemed': 'انعام حاصل کر لیا! آپ اسے "میرے انعامات" میں دیکھ سکتے ہیں۔',
  'rewards.myRedemptions': 'میرے انعامات',
  'rewards.refunded': 'پوائنٹس واپس کر دیے گئے',
  'rewards.redemption.pending': 'زیرِ التوا',
  'rewards.redemption.fulfilled': 'مکمل',
  'rewards.redemption.cancelled': 'منسوخ',

  // ------------------------------------------------------- certificates
  'cert.onlyCompleted': 'سرٹیفکیٹ صرف مکمل عطیات کے لیے دستیاب ہیں۔',
  'cert.title': 'عطیہ سرٹیفکیٹ',
  'cert.share': 'PDF شیئر کریں',
  'cert.print': 'پرنٹ کریں یا PDF محفوظ کریں',
  'cert.openFailed': 'سرٹیفکیٹ نہیں کھل سکا۔ براہ کرم دوبارہ کوشش کریں۔',
  'cert.verify.badCode': 'اس طرح کا کوڈ درج کریں: {example}',
  'cert.verify.failed':
      'ابھی تصدیق نہیں ہو سکی۔ اپنا کنکشن چیک کر کے دوبارہ کوشش کریں۔',
  'cert.verify.intro':
      'بلڈ کنیکٹ کے عطیہ سرٹیفکیٹ پر QR کوڈ کے نیچے چھپا ہوا کوڈ درج کریں۔',
  'cert.verify.code': 'سرٹیفکیٹ کوڈ',
  'cert.verify.paste': 'پیسٹ کریں',
  'cert.verify.action': 'سرٹیفکیٹ کی تصدیق کریں',
  'cert.verify.donor': 'ڈونر',
  'cert.verify.date': 'تاریخ',
  'cert.verify.hospital': 'ہسپتال',

  // ------------------------------------------------------------ profile
  'profile.contactLoadFailed': 'آپ کا فون نمبر اور شناختی کارڈ لوڈ نہیں ہو سکا۔',
  'profile.discard.title': 'کیا تبدیلیاں ختم کر دیں؟',
  'profile.discard.body': 'آپ کی پروفائل میں کی گئی تبدیلیاں محفوظ نہیں ہوئیں۔',
  'profile.discard.keep': 'ترمیم جاری رکھیں',
  'profile.discard.action': 'ختم کریں',
  'profile.phoneForCnic':
      'شناختی کارڈ محفوظ کرنے کے لیے اپنا فون نمبر شامل کریں۔',
  'profile.saved': 'پروفائل محفوظ ہو گئی',
  'profile.saveFailed': 'آپ کی پروفائل محفوظ نہیں ہو سکی۔ {error}',
  'profile.locationShared':
      'تقریبی مقام شیئر کر دیا گیا (تقریباً 1 کلومیٹر درستگی)۔',
  'profile.locationOff': 'مقام کی شیئرنگ بند کر دی گئی۔',
  'profile.locationUpdated': 'تقریبی مقام اپ ڈیٹ ہو گیا۔',
  'profile.locationUnavailable':
      'آپ کا مقام معلوم نہیں ہو سکا۔ لوکیشن آن کریں اور اجازت دیں، پھر دوبارہ کوشش کریں۔',
  'profile.photosFailed': 'آپ کی تصاویر نہیں کھل سکیں۔',
  'profile.photoUpdated': 'پروفائل تصویر اپ ڈیٹ ہو گئی۔',
  'profile.photoFailed': 'تصویر اپ لوڈ نہیں ہو سکی۔ {error}',
  'profile.signOutUnsaved':
      'آپ کی پروفائل کی غیر محفوظ تبدیلیاں ضائع ہو جائیں گی۔',
  'profile.verifiedDonor': 'تصدیق شدہ ڈونر',
  'profile.photo': 'پروفائل تصویر',
  'profile.changePhoto': 'تصویر تبدیل کریں',
  'profile.viewVerification': 'تصدیق کی صورتحال دیکھیں',
  'profile.getVerified': 'تصدیق کروائیں',
  'profile.section.public': 'عوامی پروفائل',
  'profile.bloodGroupWarning':
      'بلڈ گروپ تبدیل کرنے سے یہ بدل جاتا ہے کہ آپ کو کون سی درخواستیں ملیں گی۔ صرف یقین ہونے پر ہی تبدیل کریں۔',
  'profile.city': 'شہر',
  'profile.cityTooLong': 'شہر کا نام بہت لمبا ہے',
  'profile.section.private':
      'نجی رابطہ (صرف آپ اور ایڈمن دیکھ سکتے ہیں)',
  'profile.verifySms': 'اس نمبر کی SMS سے تصدیق کریں',
  'profile.saveChanges': 'تبدیلیاں محفوظ کریں',
  'profile.allSaved': 'تمام تبدیلیاں محفوظ ہیں',
  'profile.discardChanges': 'تبدیلیاں ختم کریں',
  'profile.section.location': 'مقام',
  'profile.shareLocation.subtitle':
      'تقریباً 1 کلومیٹر تک گول کیا جاتا ہے تاکہ قریبی درخواست دہندگان آپ کو تلاش کر سکیں۔ بند کرنے پر یہ آپ کی پروفائل سے ہٹا دیا جاتا ہے۔',
  'profile.updateLocation': 'میرا تقریبی مقام اپ ڈیٹ کریں',
  'profile.locationNotSet': 'مقرر نہیں',
  'profile.locationSaved': 'محفوظ شدہ: {coords}',
  'profile.section.more': 'مزید',
  'profile.eligibility': 'اہلیت',

  // ------------------------------------------------- verification upload
  'verifyUpload.notPhoto': 'براہ کرم تصویر منتخب کریں (JPG یا PNG)۔',
  'verifyUpload.tooLarge':
      'یہ فائل 5 MB سے بڑی ہے۔ براہ کرم چھوٹی تصویر منتخب کریں۔',
  'verifyUpload.openFailed':
      'تصویر نہیں کھل سکی۔ کیمرہ / تصاویر کی اجازت چیک کریں۔',
  'verifyUpload.uploading': '{total} میں سے {n} اپ لوڈ ہو رہی ہے…',
  'verifyUpload.submitting': 'جمع کرایا جا رہا ہے…',
  'verifyUpload.submitted':
      'جمع ہو گیا۔ ایڈمن آپ کے دستاویزات کا جائزہ لے کر آپ کو مطلع کرے گا۔',
  'verifyUpload.uploadFailed':
      'اپ لوڈ ناکام ہو گیا۔ اپنا کنکشن چیک کر کے دوبارہ کوشش کریں۔',
  'verifyUpload.intro':
      'تصدیق شدہ ڈونرز کو ایک بیج ملتا ہے جس سے وصول کنندگان کا اعتماد بڑھتا ہے۔ کسی سرکاری دستاویز کی صاف تصویر اپ لوڈ کریں۔ یہ فائلیں صرف بلڈ کنیکٹ کے ایڈمن دیکھ سکتے ہیں۔',
  'verifyUpload.alreadyVerified': 'آپ پہلے سے تصدیق شدہ ہیں',
  'verifyUpload.underReview': 'آپ کے دستاویزات کا جائزہ لیا جا رہا ہے',
  'verifyUpload.docType': 'دستاویز کی قسم',
  'verifyUpload.docType.cnic': 'شناختی کارڈ (سامنے کا رخ)',
  'verifyUpload.docType.donor_card': 'بلڈ ڈونر کارڈ',
  'verifyUpload.docType.medical_report': 'خون کا ٹیسٹ / میڈیکل رپورٹ',
  'verifyUpload.docType.other': 'دیگر دستاویز',
  'verifyUpload.photoN': 'دستاویز کی تصویر {n}',
  'verifyUpload.removePhoto': 'تصویر ہٹائیں',
  'verifyUpload.takePhoto': 'تصویر کھینچیں',
  'verifyUpload.gallery': 'گیلری سے منتخب کریں',
  'verifyUpload.limits': 'زیادہ سے زیادہ 3 تصاویر، ہر ایک 5 MB سے کم۔',
  'verifyUpload.note': 'ایڈمن کے لیے نوٹ (اختیاری)',
  'verifyUpload.submit': 'تصدیق کے لیے جمع کرائیں',
  'verifyUpload.status.pending': 'زیرِ التوا',
  'verifyUpload.status.approved': 'منظور',
  'verifyUpload.status.rejected': 'مسترد',
  'verifyUpload.status.revoked': 'منسوخ',
  'verifyUpload.lastSubmission': 'آخری درخواست: {status}',
  'verifyUpload.sent': 'بھیجی گئی: {date}',
};

/// Urdu for exact English text returned by non-localised code (pure logic
/// functions, server errors). Looked up by AppLocalizations.msg / m.
const Map<String, String> urDonorMoreMessages = {
  // donor_logic.validateAvatar (shown on the profile screen)
  'Please choose a JPG or PNG photo.': 'براہ کرم JPG یا PNG تصویر منتخب کریں۔',
  'That photo could not be read.': 'یہ تصویر پڑھی نہیں جا سکی۔',
  'Photo must be smaller than 5 MB.': 'تصویر 5 MB سے چھوٹی ہونی چاہیے۔',
  // CertificateVerification.message (rewards_service.dart)
  'Valid donation certificate': 'درست عطیہ سرٹیفکیٹ',
  'No donation found for this code': 'اس کوڈ کا کوئی عطیہ نہیں ملا',
  'This donation was cancelled — the certificate is not valid':
      'یہ عطیہ منسوخ کر دیا گیا تھا — سرٹیفکیٹ درست نہیں ہے',
  'This donation is under review — the certificate is on hold':
      'یہ عطیہ زیرِ جائزہ ہے — سرٹیفکیٹ فی الحال معطل ہے',
  'This is not a valid certificate code': 'یہ درست سرٹیفکیٹ کوڈ نہیں ہے',
};
