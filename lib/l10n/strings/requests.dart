// Area strings (requests). English and Urdu side by side; same keys in both.
// Spread into enStrings / urStrings in ../strings_en.dart and ../strings_ur.dart.

const Map<String, String> enRequests = {
  // ------------------------------------------------ request tracking screen
  'tracking.title': 'Request details',
  'tracking.notAllowed': 'You are not allowed to do that.',
  'tracking.actionFailed': 'Action failed ({code}). Please try again.',
  'tracking.goBack': 'Go back',
  'tracking.loadError': 'Could not load this request. Check your connection.',
  'tracking.notFound': 'This request no longer exists.',
  'tracking.expiredBanner':
      'This request has expired: its required-by time has passed.',
  'tracking.fulfilledBanner': 'All units received. Thank you to every donor!',
  'tracking.replyTitle': 'Reply to admin',
  'tracking.replyBody':
      'An admin asked for more information about this emergency request. The question is in your notifications.',
  'tracking.replyAnswer': 'Your answer',
  'tracking.replySend': 'Send reply',
  'tracking.replySent': 'Reply sent. The request is back in the review queue.',
  'tracking.donors': 'Donors',
  'tracking.findDonors': 'Find donors',
  'tracking.donorsLoadError': 'Could not load donors.',
  'tracking.noDonorsYet':
      'No donor has accepted yet. Compatible donors nearby have been alerted.',
  'tracking.alertAfterApproval': 'Donors will be alerted after admin approval.',
  'tracking.cancelTitle': 'Cancel this request?',
  'tracking.cancelBody':
      'Donors will no longer see it and committed donors are released.',
  'tracking.cancelAction': 'Cancel request',
  'tracking.cancelled': 'Request cancelled.',
  'tracking.closeAction': 'Close request',
  'tracking.closeTitle': 'Close this request?',
  'tracking.closeBody':
      'Use this when you no longer need blood, for example you got it elsewhere. Committed donors are released and chats are closed.',
  'tracking.closeReason': 'Reason (optional)',
  'tracking.closeReasonHint': 'For example: got blood elsewhere',
  'tracking.closed': 'Request closed.',
  'tracking.viewSos': 'View SOS status',
  'tracking.notReadyTitle': 'Mark {name} as not ready?',
  'tracking.notReadyBody':
      'Their commitment is released, the unit opens for other donors, and {name} will not appear in donor search for this request again.',
  'tracking.notReadyAction': 'Mark not ready',
  'tracking.notReadyDone': '{name} marked as not ready.',
  'tracking.donorFallback': 'Donor',
  'tracking.requesterFallback': 'Requester',
  // Requester-perspective commitment labels
  'tracking.commitment.accepted': 'Accepted',
  'tracking.commitment.agreed': 'Agreed to donate',
  'tracking.commitment.awaiting_confirmation':
      'Ready – awaiting your confirmation',
  'tracking.commitment.completed': 'Donation confirmed',
  'tracking.commitment.declined': 'Declined',
  'tracking.commitment.withdrawn': 'Withdrew',
  'tracking.commitment.released': 'Released',
  'tracking.callName': 'Call {name}',
  'tracking.chatWith': 'Chat with {name}',
  'tracking.confirmTitle': 'Confirm blood received?',
  'tracking.confirmBody':
      'Only confirm after {name} has actually donated. This records the donation and awards points. It cannot be undone.',
  'tracking.bloodReceived': 'Blood received',
  'tracking.confirmedSnack': 'Donation confirmed. Thank you!',
  'tracking.releaseTitle': 'Release {name}?',
  'tracking.releaseBody': 'The unit becomes open again for other donors.',
  'tracking.release': 'Release',
  'tracking.releasedSnack': '{name} released.',
  'tracking.receivedHint':
      '"Blood received" unlocks when the donor taps "I\'m ready".',
  'tracking.myCommitmentError': 'Could not load your commitment.',
  'tracking.yourResponse': 'Your response',
  'tracking.chat': 'Chat',
  'tracking.donor.accepted':
      'You accepted. Confirm you will donate by tapping "Agree".',
  'tracking.donor.agreed':
      'You agreed to donate. Go to the hospital and tap "I\'m ready" when you are there.',
  'tracking.donor.awaiting':
      'Waiting for the requester to confirm they received your blood.',
  'tracking.donor.completed': 'Donation confirmed. Thank you for saving a life!',
  'tracking.donor.released': 'The requester released you from this request.',
  'tracking.donor.withdrawn': 'You withdrew from this request.',
  'tracking.donor.canCommit': 'You can commit one unit to this request.',
  'tracking.donor.notAccepting':
      'This request is not accepting donors right now.',
  'tracking.acceptedSnack': 'Accepted. The requester has been notified.',
  'tracking.agreedSnack': 'Thanks! The requester knows you are coming.',
  'tracking.readySnack': 'The requester has been asked to confirm.',
  'tracking.accept': 'Accept request',
  'tracking.agree': 'Agree to donate',
  'tracking.ready': "I'm ready",
  'tracking.withdraw': 'Withdraw',
  'tracking.withdrawTitle': 'Withdraw?',
  'tracking.withdrawBody':
      'The requester will be notified and the unit reopened for other donors.',
  'tracking.inReview': 'In review',
  'tracking.onHold': 'On hold',
  'tracking.patient': 'Patient',
  'tracking.ageYears': '{age} yrs',
  'tracking.gender.male': 'Male',
  'tracking.gender.female': 'Female',
  'tracking.gender.other': 'Other',
  'tracking.requestedBy': 'Requested by {name}',
  'tracking.unitsReceived.one': '{done} of {count} unit received',
  'tracking.unitsReceived.other': '{done} of {count} units received',
  'tracking.neededByPassed': 'Needed by {date} (passed)',
  'tracking.neededByLeft': 'Needed by {date} · {time} left',
  'tracking.dur.dh': '{d}d {h}h',
  'tracking.dur.hm': '{h}h {m}m',
  'tracking.dur.m': '{m}m',
  'tracking.hospital': 'Hospital',
  'tracking.notes': 'Notes: {notes}',
  'tracking.mapLabel': 'Map showing the location of {hospital}',
  'tracking.noMapsApp': 'No maps app or browser available.',
  'tracking.directions': 'Directions',
  'tracking.loadingContact': 'Loading contact…',
  'tracking.noContact': 'Contact number not available yet',
  'tracking.noContactSub':
      'It is shared once the server records your commitment.',
  'tracking.requesterContact': 'Requester contact',

  // ------------------------------------------------------ donor travel panel
  'travel.theRequester': 'the requester',
  'travel.theHospital': 'the hospital',
  'travel.consentTitle': 'Share your live location?',
  'travel.consentBody':
      'While you travel to {hospital}, {who} can see your exact location on a map with a route and an estimated arrival time.\n\n'
          'Who sees it: only {who} (the person who made this request). Blood Connect admins can view it only when investigating a misuse report. Other donors and users cannot.\n\n'
          'When it stops: automatically when you tap "I\'ve arrived", withdraw, are released, the donation is confirmed or the request closes — or any time you tap "Stop sharing".\n\n'
          'On Android a notification stays visible while sharing, so it keeps working if you switch apps or lock the screen.',
  'travel.goWithoutSharing': 'Go without sharing',
  'travel.shareLive': 'Share live location',
  'travel.sharingStarted': 'Sharing your live location with the requester.',
  'travel.serviceDisabled':
      'Turn on location services to share your live location.',
  'travel.permissionDenied':
      'Location permission is needed to share your live location.',
  'travel.permissionForever':
      'Allow location for Blood Connect in app settings to share.',
  'travel.onTheWaySnack': 'The requester knows you are on the way.',
  'travel.arrivedSnack': 'The requester knows you have arrived.',
  'travel.stoppedSnack': 'Live location sharing stopped.',
  'travel.noLocation': 'Could not get your location.',
  'travel.arrivedAgreed':
      'You have arrived. Tap "I\'m ready" once you have donated.',
  'travel.arrivedWaiting':
      'You have arrived. Waiting for the requester to confirm.',
  'travel.tripTitle': 'Trip to the hospital',
  'travel.tripBody':
      'Let the requester know when you leave. You can share your live location so they can see you on the map.',
  'travel.onMyWay': "I'm on my way",
  'travel.iveArrived': "I've arrived",
  'travel.youreOnYourWay': "You're on your way",
  'travel.sharingWithRequester': 'Sharing live location with the requester',
  'travel.notSharing': 'Live location is not being shared',
  'travel.showRoute': 'Show my route to the hospital',
  'travel.stopSharing': 'Stop sharing',
  'travel.you': 'You',

  // ----------------------------------------------- live tracker / route map
  'live.arrived': 'Arrived at the hospital',
  'live.arrivedAt': 'Arrived at the hospital · {time}',
  'live.onTheWay': 'On the way',
  'live.onTheWaySince': 'On the way since {time}',
  'live.statusLine': '{state} · {detail}',
  'live.unavailable': 'live location unavailable',
  'live.notSharedYet': 'live location not shared yet',
  'live.sharingStopped': 'live location sharing stopped',
  'live.live': 'live',
  'live.fit': 'Show donor and hospital',
  'live.noHospital': 'Hospital location not set · ETA unavailable',
  'live.waitingFirst': 'Waiting for the first location…',
  'live.waitingFirstShort': 'Waiting for first location…',
  'live.calculating': 'Calculating route…',
  'live.stale':
      "Location may be out of date: no update for over 2 minutes (weak signal or the donor's phone is offline).",
  'live.osrmNote':
      'Route and ETA from the public OSRM service (no uptime guarantee); times are estimates.',
  'live.eta': 'Arrives in ~{duration} · {distance}',
  'live.etaFallback': 'ETA unavailable · ~{distance} away (straight line)',
  'live.unit.m': '{n} m',
  'live.unit.km': '{n} km',
  'live.unit.min': '{n} min',
  'live.unit.h': '{n} h',
  'live.unit.hMin': '{h} h {m} min',
  'live.updatedNow': 'Updated just now',
  'live.updatedSec': 'Updated {n} s ago',
  'live.updatedMin': 'Updated {n} min ago',
  'live.updatedHour': 'Updated {n} h ago',
};

const Map<String, String> urRequests = {
  'tracking.title': 'درخواست کی تفصیلات',
  'tracking.notAllowed': 'آپ کو یہ کرنے کی اجازت نہیں ہے۔',
  'tracking.actionFailed': 'کارروائی ناکام ہو گئی ({code})۔ براہ کرم دوبارہ کوشش کریں۔',
  'tracking.goBack': 'واپس جائیں',
  'tracking.loadError': 'یہ درخواست لوڈ نہیں ہو سکی۔ اپنا کنکشن چیک کریں۔',
  'tracking.notFound': 'یہ درخواست اب موجود نہیں ہے۔',
  'tracking.expiredBanner':
      'اس درخواست کی میعاد ختم ہو گئی ہے: مطلوبہ وقت گزر چکا ہے۔',
  'tracking.fulfilledBanner': 'تمام یونٹس مل گئے۔ ہر ڈونر کا شکریہ!',
  'tracking.replyTitle': 'ایڈمن کو جواب دیں',
  'tracking.replyBody':
      'ایک ایڈمن نے اس ہنگامی درخواست کے بارے میں مزید معلومات مانگی ہیں۔ سوال آپ کی اطلاعات میں موجود ہے۔',
  'tracking.replyAnswer': 'آپ کا جواب',
  'tracking.replySend': 'جواب بھیجیں',
  'tracking.replySent': 'جواب بھیج دیا گیا۔ درخواست دوبارہ جائزے کی قطار میں ہے۔',
  'tracking.donors': 'ڈونرز',
  'tracking.findDonors': 'ڈونرز تلاش کریں',
  'tracking.donorsLoadError': 'ڈونرز لوڈ نہیں ہو سکے۔',
  'tracking.noDonorsYet':
      'ابھی تک کسی ڈونر نے قبول نہیں کیا۔ قریبی موزوں ڈونرز کو اطلاع دے دی گئی ہے۔',
  'tracking.alertAfterApproval': 'ایڈمن کی منظوری کے بعد ڈونرز کو اطلاع دی جائے گی۔',
  'tracking.cancelTitle': 'کیا یہ درخواست منسوخ کریں؟',
  'tracking.cancelBody':
      'ڈونرز اسے مزید نہیں دیکھ سکیں گے اور وعدہ کرنے والے ڈونرز فارغ کر دیے جائیں گے۔',
  'tracking.cancelAction': 'درخواست منسوخ کریں',
  'tracking.cancelled': 'درخواست منسوخ کر دی گئی۔',
  'tracking.closeAction': 'درخواست بند کریں',
  'tracking.closeTitle': 'کیا یہ درخواست بند کریں؟',
  'tracking.closeBody':
      'یہ تب استعمال کریں جب آپ کو مزید خون کی ضرورت نہ ہو، مثلاً آپ کو کہیں اور سے مل گیا۔ وعدہ کرنے والے ڈونرز فارغ کر دیے جائیں گے اور چیٹس بند ہو جائیں گی۔',
  'tracking.closeReason': 'وجہ (اختیاری)',
  'tracking.closeReasonHint': 'مثلاً: خون کہیں اور سے مل گیا',
  'tracking.closed': 'درخواست بند کر دی گئی۔',
  'tracking.viewSos': 'SOS کی صورتحال دیکھیں',
  'tracking.notReadyTitle': 'کیا {name} کو غیر تیار قرار دیں؟',
  'tracking.notReadyBody':
      'ان کا وعدہ ختم ہو جائے گا، یونٹ دوسرے ڈونرز کے لیے کھل جائے گا، اور {name} اس درخواست کی ڈونر تلاش میں دوبارہ ظاہر نہیں ہوں گے۔',
  'tracking.notReadyAction': 'غیر تیار قرار دیں',
  'tracking.notReadyDone': '{name} کو غیر تیار قرار دے دیا گیا۔',
  'tracking.donorFallback': 'ڈونر',
  'tracking.requesterFallback': 'درخواست دہندہ',
  'tracking.commitment.accepted': 'قبول کر لی',
  'tracking.commitment.agreed': 'عطیہ دینے پر رضامند',
  'tracking.commitment.awaiting_confirmation': 'تیار – آپ کی تصدیق کا انتظار',
  'tracking.commitment.completed': 'عطیے کی تصدیق ہو گئی',
  'tracking.commitment.declined': 'انکار کر دیا',
  'tracking.commitment.withdrawn': 'دستبردار ہو گئے',
  'tracking.commitment.released': 'فارغ کر دیا گیا',
  'tracking.callName': '{name} کو کال کریں',
  'tracking.chatWith': '{name} سے چیٹ کریں',
  'tracking.confirmTitle': 'کیا خون ملنے کی تصدیق کریں؟',
  'tracking.confirmBody':
      'صرف اس وقت تصدیق کریں جب {name} واقعی خون دے چکے ہوں۔ اس سے عطیہ ریکارڈ ہو گا اور پوائنٹس دیے جائیں گے۔ یہ عمل واپس نہیں ہو سکتا۔',
  'tracking.bloodReceived': 'خون مل گیا',
  'tracking.confirmedSnack': 'عطیے کی تصدیق ہو گئی۔ شکریہ!',
  'tracking.releaseTitle': 'کیا {name} کو فارغ کریں؟',
  'tracking.releaseBody': 'یونٹ دوسرے ڈونرز کے لیے دوبارہ کھل جائے گا۔',
  'tracking.release': 'فارغ کریں',
  'tracking.releasedSnack': '{name} کو فارغ کر دیا گیا۔',
  'tracking.receivedHint':
      '"خون مل گیا" اس وقت فعال ہو گا جب ڈونر "میں تیار ہوں" دبائیں گے۔',
  'tracking.myCommitmentError': 'آپ کا وعدہ لوڈ نہیں ہو سکا۔',
  'tracking.yourResponse': 'آپ کا جواب',
  'tracking.chat': 'چیٹ',
  'tracking.donor.accepted':
      'آپ نے قبول کر لیا۔ "رضامند" دبا کر تصدیق کریں کہ آپ عطیہ دیں گے۔',
  'tracking.donor.agreed':
      'آپ عطیہ دینے پر رضامند ہیں۔ ہسپتال جائیں اور وہاں پہنچ کر "میں تیار ہوں" دبائیں۔',
  'tracking.donor.awaiting':
      'درخواست دہندہ کی جانب سے آپ کا خون ملنے کی تصدیق کا انتظار ہے۔',
  'tracking.donor.completed': 'عطیے کی تصدیق ہو گئی۔ ایک زندگی بچانے کا شکریہ!',
  'tracking.donor.released': 'درخواست دہندہ نے آپ کو اس درخواست سے فارغ کر دیا۔',
  'tracking.donor.withdrawn': 'آپ اس درخواست سے دستبردار ہو گئے۔',
  'tracking.donor.canCommit': 'آپ اس درخواست کے لیے ایک یونٹ کا وعدہ کر سکتے ہیں۔',
  'tracking.donor.notAccepting': 'یہ درخواست فی الحال ڈونرز قبول نہیں کر رہی۔',
  'tracking.acceptedSnack': 'قبول کر لی گئی۔ درخواست دہندہ کو اطلاع دے دی گئی ہے۔',
  'tracking.agreedSnack': 'شکریہ! درخواست دہندہ کو معلوم ہے کہ آپ آ رہے ہیں۔',
  'tracking.readySnack': 'درخواست دہندہ سے تصدیق کرنے کو کہا گیا ہے۔',
  'tracking.accept': 'درخواست قبول کریں',
  'tracking.agree': 'عطیہ دینے پر رضامند',
  'tracking.ready': 'میں تیار ہوں',
  'tracking.withdraw': 'دستبردار ہوں',
  'tracking.withdrawTitle': 'کیا دستبردار ہونا چاہتے ہیں؟',
  'tracking.withdrawBody':
      'درخواست دہندہ کو اطلاع دی جائے گی اور یونٹ دوسرے ڈونرز کے لیے دوبارہ کھل جائے گا۔',
  'tracking.inReview': 'زیرِ جائزہ',
  'tracking.onHold': 'روک دی گئی',
  'tracking.patient': 'مریض',
  'tracking.ageYears': '{age} سال',
  'tracking.gender.male': 'مرد',
  'tracking.gender.female': 'خاتون',
  'tracking.gender.other': 'دیگر',
  'tracking.requestedBy': 'درخواست دہندہ: {name}',
  'tracking.unitsReceived.one': '{count} میں سے {done} یونٹ مل گیا',
  'tracking.unitsReceived.other': '{count} میں سے {done} یونٹس مل گئے',
  'tracking.neededByPassed': '{date} تک درکار (وقت گزر گیا)',
  'tracking.neededByLeft': '{date} تک درکار · {time} باقی',
  'tracking.dur.dh': '{d} دن {h} گھنٹے',
  'tracking.dur.hm': '{h} گھنٹے {m} منٹ',
  'tracking.dur.m': '{m} منٹ',
  'tracking.hospital': 'ہسپتال',
  'tracking.notes': 'نوٹس: {notes}',
  'tracking.mapLabel': '{hospital} کا مقام دکھانے والا نقشہ',
  'tracking.noMapsApp': 'کوئی نقشہ ایپ یا براؤزر دستیاب نہیں۔',
  'tracking.directions': 'راستہ',
  'tracking.loadingContact': 'رابطہ نمبر لوڈ ہو رہا ہے…',
  'tracking.noContact': 'رابطہ نمبر ابھی دستیاب نہیں',
  'tracking.noContactSub': 'سرور پر آپ کا وعدہ درج ہوتے ہی یہ شیئر کر دیا جاتا ہے۔',
  'tracking.requesterContact': 'درخواست دہندہ کا رابطہ',

  'travel.theRequester': 'درخواست دہندہ',
  'travel.theHospital': 'ہسپتال',
  'travel.consentTitle': 'کیا اپنی لائیو لوکیشن شیئر کریں؟',
  'travel.consentBody':
      '{hospital} جاتے ہوئے {who} نقشے پر آپ کا درست مقام، راستہ اور پہنچنے کا متوقع وقت دیکھ سکیں گے۔\n\n'
          'کون دیکھ سکتا ہے: صرف {who} (جنہوں نے یہ درخواست کی ہے)۔ بلڈ کنیکٹ کے ایڈمن اسے صرف غلط استعمال کی رپورٹ کی تحقیق کے دوران دیکھ سکتے ہیں۔ دوسرے ڈونرز اور صارفین نہیں دیکھ سکتے۔\n\n'
          'کب رکے گی: خود بخود جب آپ "میں پہنچ گیا" دبائیں، دستبردار ہوں، فارغ کیے جائیں، عطیے کی تصدیق ہو جائے یا درخواست بند ہو جائے — یا جب بھی آپ "شیئرنگ بند کریں" دبائیں۔\n\n'
          'اینڈرائیڈ پر شیئرنگ کے دوران ایک اطلاع نظر آتی رہتی ہے، تاکہ ایپ بدلنے یا اسکرین لاک کرنے پر بھی یہ کام کرتی رہے۔',
  'travel.goWithoutSharing': 'شیئر کیے بغیر جائیں',
  'travel.shareLive': 'لائیو لوکیشن شیئر کریں',
  'travel.sharingStarted': 'آپ کی لائیو لوکیشن درخواست دہندہ کے ساتھ شیئر ہو رہی ہے۔',
  'travel.serviceDisabled': 'لائیو لوکیشن شیئر کرنے کے لیے لوکیشن سروس آن کریں۔',
  'travel.permissionDenied': 'لائیو لوکیشن شیئر کرنے کے لیے لوکیشن کی اجازت درکار ہے۔',
  'travel.permissionForever':
      'شیئر کرنے کے لیے ایپ سیٹنگز میں بلڈ کنیکٹ کو لوکیشن کی اجازت دیں۔',
  'travel.onTheWaySnack': 'درخواست دہندہ کو معلوم ہے کہ آپ راستے میں ہیں۔',
  'travel.arrivedSnack': 'درخواست دہندہ کو معلوم ہے کہ آپ پہنچ گئے ہیں۔',
  'travel.stoppedSnack': 'لائیو لوکیشن شیئرنگ بند ہو گئی۔',
  'travel.noLocation': 'آپ کا مقام معلوم نہیں ہو سکا۔',
  'travel.arrivedAgreed': 'آپ پہنچ گئے ہیں۔ عطیہ دینے کے بعد "میں تیار ہوں" دبائیں۔',
  'travel.arrivedWaiting': 'آپ پہنچ گئے ہیں۔ درخواست دہندہ کی تصدیق کا انتظار ہے۔',
  'travel.tripTitle': 'ہسپتال کا سفر',
  'travel.tripBody':
      'روانہ ہوتے وقت درخواست دہندہ کو بتائیں۔ آپ اپنی لائیو لوکیشن شیئر کر سکتے ہیں تاکہ وہ آپ کو نقشے پر دیکھ سکیں۔',
  'travel.onMyWay': 'میں راستے میں ہوں',
  'travel.iveArrived': 'میں پہنچ گیا',
  'travel.youreOnYourWay': 'آپ راستے میں ہیں',
  'travel.sharingWithRequester': 'لائیو لوکیشن درخواست دہندہ کے ساتھ شیئر ہو رہی ہے',
  'travel.notSharing': 'لائیو لوکیشن شیئر نہیں ہو رہی',
  'travel.showRoute': 'ہسپتال تک میرا راستہ دکھائیں',
  'travel.stopSharing': 'شیئرنگ بند کریں',
  'travel.you': 'آپ',

  'live.arrived': 'ہسپتال پہنچ گئے',
  'live.arrivedAt': 'ہسپتال پہنچ گئے · {time}',
  'live.onTheWay': 'راستے میں',
  'live.onTheWaySince': '{time} سے راستے میں',
  'live.statusLine': '{state} · {detail}',
  'live.unavailable': 'لائیو لوکیشن دستیاب نہیں',
  'live.notSharedYet': 'لائیو لوکیشن ابھی شیئر نہیں ہوئی',
  'live.sharingStopped': 'لائیو لوکیشن شیئرنگ بند ہو گئی',
  'live.live': 'لائیو',
  'live.fit': 'ڈونر اور ہسپتال دکھائیں',
  'live.noHospital': 'ہسپتال کا مقام درج نہیں · متوقع وقت دستیاب نہیں',
  'live.waitingFirst': 'پہلے مقام کا انتظار ہے…',
  'live.waitingFirstShort': 'پہلے مقام کا انتظار ہے…',
  'live.calculating': 'راستہ معلوم کیا جا رہا ہے…',
  'live.stale':
      'مقام پرانا ہو سکتا ہے: 2 منٹ سے زیادہ سے کوئی اپ ڈیٹ نہیں (کمزور سگنل یا ڈونر کا فون آف لائن ہے)۔',
  'live.osrmNote':
      'راستہ اور متوقع وقت عوامی OSRM سروس سے لیے گئے ہیں (دستیابی کی ضمانت نہیں)؛ اوقات اندازاً ہیں۔',
  'live.eta': 'تقریباً {duration} میں پہنچیں گے · {distance}',
  'live.etaFallback': 'متوقع وقت دستیاب نہیں · تقریباً {distance} دور (سیدھی لکیر)',
  'live.unit.m': '{n} میٹر',
  'live.unit.km': '{n} کلومیٹر',
  'live.unit.min': '{n} منٹ',
  'live.unit.h': '{n} گھنٹے',
  'live.unit.hMin': '{h} گھنٹے {m} منٹ',
  'live.updatedNow': 'ابھی اپ ڈیٹ ہوا',
  'live.updatedSec': '{n} سیکنڈ پہلے اپ ڈیٹ ہوا',
  'live.updatedMin': '{n} منٹ پہلے اپ ڈیٹ ہوا',
  'live.updatedHour': '{n} گھنٹے پہلے اپ ڈیٹ ہوا',
};

/// Urdu for exact English text returned by non-localised code (pure logic
/// functions, server errors). Looked up by AppLocalizations.msg / m.
const Map<String, String> urRequestsMessages = {
  // reviewBannerText() in request_tracking_logic.dart
  'Critical and urgent requests are checked by an admin before donors are alerted. You will be notified once it is approved.':
      'انتہائی نازک اور فوری درخواستوں کو ڈونرز کو اطلاع دینے سے پہلے ایک ایڈمن چیک کرتا ہے۔ منظوری کے بعد آپ کو اطلاع دی جائے گی۔',
  'An admin rejected this request. Donors will not see it.':
      'ایک ایڈمن نے یہ درخواست مسترد کر دی۔ ڈونرز اسے نہیں دیکھ سکیں گے۔',
  'This request was flagged by an admin and is hidden from donors.':
      'ایک ایڈمن نے اس درخواست کو نشان زد کیا ہے اور یہ ڈونرز سے چھپی ہوئی ہے۔',
  'An admin needs more information about this request. Check your notifications.':
      'ایک ایڈمن کو اس درخواست کے بارے میں مزید معلومات درکار ہیں۔ اپنی اطلاعات دیکھیں۔',
  // LiveLocationService auto-stop messages
  'Location became unavailable, so sharing stopped.':
      'مقام دستیاب نہیں رہا، اس لیے شیئرنگ بند ہو گئی۔',
  'You arrived, so live location sharing stopped.':
      'آپ پہنچ گئے، اس لیے لائیو لوکیشن شیئرنگ بند ہو گئی۔',
  'Your donation is no longer active, so live location sharing stopped.':
      'آپ کا عطیہ اب فعال نہیں، اس لیے لائیو لوکیشن شیئرنگ بند ہو گئی۔',
  'Live location sharing was stopped.': 'لائیو لوکیشن شیئرنگ بند کر دی گئی۔',
  'Live location sharing is no longer allowed for this request.':
      'اس درخواست کے لیے اب لائیو لوکیشن شیئرنگ کی اجازت نہیں ہے۔',
};
