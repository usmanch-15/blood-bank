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

/// English strings. Keys are grouped by screen; `{name}` marks a placeholder.
/// Every key here must also exist in strings_ur.dart (see l10n_test.dart).
const Map<String, String> enStrings = {
  // ------------------------------------------------------------- common
  'app.name': 'Blood Connect',
  'common.cancel': 'Cancel',
  'common.close': 'Close',
  'common.ok': 'OK',
  'common.save': 'Save',
  'common.error': 'Something went wrong. Please try again.',
  'offline.banner': "You're offline. Changes will sync when you reconnect.",
  'language.en': 'English',
  'language.ur': 'اردو (Urdu)',

  // --------------------------------------------------------------- auth
  'auth.email': 'Email',
  'auth.password': 'Password',
  'auth.confirmPassword': 'Confirm password',
  'auth.signIn': 'Sign in',
  'auth.createAccount': 'Create account',
  'auth.showPassword': 'Show password',
  'auth.hidePassword': 'Hide password',

  'login.subtitle': 'Sign in to donate or request blood',
  'login.forgot': 'Forgot password?',
  'login.noAccount': "Don't have an account?",
  'login.resetTitle': 'Reset password',
  'login.resetBody':
      "Enter your account email and we'll send you a link to set a new password.",
  'login.sendReset': 'Send reset link',
  'login.resetFailed': 'Could not send the link. Please try again.',
  'login.resetSent':
      'If an account exists for {email}, a reset link is on its way. Check your inbox and spam folder.',

  'signup.aboutYou': 'About you',
  'signup.fullName': 'Full name',
  'signup.phone': 'Phone number',
  'signup.cnic': 'CNIC (optional)',
  'signup.cnicHelper': 'Private. Used only for identity verification.',
  'signup.bloodGroup': 'Blood group',
  'signup.bloodGroupRequired': 'Please select your blood group',
  'signup.iWantTo': 'I want to',
  'signup.donate': 'Donate',
  'signup.request': 'Request',
  'signup.pickHint':
      'Pick one or both. You can switch between donating and requesting at any time.',
  'signup.agree': 'I agree to the ',
  'signup.termsLink': 'Terms & Privacy Policy',
  'signup.acceptTerms': 'Please accept the terms to continue',
  'signup.haveAccount': 'Already have an account?',
  'signup.createdTitle': 'Account created',
  'signup.createdBody':
      'We sent a verification link to your email.\n\nVerify your phone number {phone} now? Verified numbers help hospitals and donors trust your requests.',
  'signup.later': 'Later',
  'signup.verifyNow': 'Verify now',
  'signup.termsTitle': 'Terms & Privacy',
  'signup.termsSummary':
      '• Blood Connect connects voluntary donors with people who need blood. It does not replace hospital screening.\n\n'
          '• Only post genuine requests. Fake or misleading requests can lead to account suspension.\n\n'
          '• Your phone number and CNIC are private. They are visible only to you and administrators, and your phone is shared with a requester or donor only after you commit to a donation.\n\n'
          '• Your location is stored rounded to about 1 km, and only if you turn on location sharing.\n\n'
          '• You can download your data or delete your account at any time from Settings.',

  'otp.title': 'Verify phone',
  'otp.skip': 'Skip for now',
  'otp.sending': 'Sending a code to {phone}...',
  'otp.enterCode': 'Enter the 6-digit code sent to {phone}',
  'otp.code': 'Verification code',
  'otp.verify': 'Verify',
  'otp.resendIn': 'Resend code in {seconds}s',
  'otp.resend': 'Resend code',
  'otp.sendingShort': 'Sending...',
  'otp.sendFailed': 'Could not send the code. Please try again.',
  'otp.wait': 'Please wait for the code to arrive.',
  'otp.failed': 'Verification failed. Please try again.',
  'otp.verified': 'Phone number verified',

  'role.title': 'What would you like to do?',
  'role.subtitle':
      'You can use one account for both. Switch any time from the top bar of your dashboard.',
  'role.donate': 'Donate Blood',
  'role.donate.subtitle':
      'See nearby requests that match your blood group, track eligibility and earn rewards.',
  'role.request': 'Request Blood',
  'role.request.subtitle':
      'Post a request for a patient and find compatible donors near the hospital.',
  'role.savedOffline':
      'Saved on this device. Your profile will update when you are back online.',

  'signOut.title': 'Sign out?',
  'signOut.body': 'You will need to sign in again to continue.',
  'signOut.stay': 'Stay signed in',
  'signOut.action': 'Sign out',

  // ---------------------------------------------------------- dashboards
  'nav.home': 'Home',
  'nav.requests': 'Requests',
  'nav.donors': 'Donors',
  'nav.settings': 'Settings',
  'nav.history': 'History',
  'nav.profile': 'Profile',
  'receiver.title.requests': 'My requests',
  'receiver.title.donors': 'Nearby donors',
  'receiver.newRequest': 'New request',
  'mode.switchToDonor': 'Switch to donor mode',
  'mode.switchToReceiver': 'Switch to receiver mode',

  // ------------------------------------------------------------ settings
  'settings.title': 'Settings',
  'settings.saveFailed': 'Could not save. Check your connection and try again.',
  'settings.section.profile': 'Profile',
  'settings.section.notifications': 'Notifications',
  'settings.section.availability': 'Availability',
  'settings.section.privacy': 'Location & privacy',
  'settings.section.appearance': 'Appearance & language',
  'settings.section.support': 'Support & about',
  'settings.section.account': 'Account & security',
  'settings.profile': 'My profile',
  'settings.profile.subtitle': 'Name, blood group, phone and CNIC',
  'settings.notifications.all': 'Push notifications',
  'settings.notifications.all.subtitle':
      'Off: no push alerts at all, except incoming voice calls. Updates still appear in your notification inbox.',
  'settings.notifications.sos': 'SOS alerts',
  'settings.notifications.sos.subtitle': 'Emergencies near you that match your blood group',
  'settings.notifications.bloodRequests': 'New requests nearby',
  'settings.notifications.bloodRequests.subtitle': 'Compatible requests within 25 km',
  'settings.notifications.rewards': 'Rewards & eligibility',
  'settings.notifications.rewards.subtitle': 'Donation confirmed, reward redemptions and when you can donate again',
  'settings.notifications.announcements': 'Announcements',
  'settings.notifications.announcements.subtitle': 'Blood drives and news from the Blood Connect team',
  'settings.available': 'Available to donate',
  'settings.available.on': 'You can receive requests and invitations.',
  'settings.available.off': "You won't be matched with new requests.",
  'settings.shareLocation': 'Share my approximate location',
  'settings.shareLocation.subtitle':
      'Rounded to about 1 km so requesters nearby can find you. Turning this off removes it and hides you from donor searches.',
  'settings.locationUnavailable':
      'Could not get your location. Allow location access and try again.',
  'settings.theme': 'Theme',
  'settings.theme.light': 'Light',
  'settings.theme.dark': 'Dark',
  'settings.theme.system': 'System default',
  'settings.language': 'Language',

  // --------------------------------------------------------------- help
  'help.title': 'Help & support',
  'help.faqTitle': 'Frequently asked questions',
  'help.faq.eligibility.q': 'When can I donate blood?',
  'help.faq.eligibility.a':
      'Healthy adults (usually 18–60 years, at least 50 kg) can donate whole blood once every 90 days. The app counts the 90 days from your last confirmed donation and shows the date on the Eligibility screen. The hospital always does its own screening before collecting blood.',
  'help.faq.phone.q': 'Who can see my phone number?',
  'help.faq.phone.a':
      'Your phone number and CNIC are never shown on your public profile. A requester sees your number only after you accept their request, and you see theirs the same way. Administrators can see it to investigate misuse.',
  'help.faq.sos.q': 'How does SOS work?',
  'help.faq.sos.a':
      'An SOS alerts compatible, available donors within 5 km immediately and widens to 10, 25 and 50 km every few minutes until someone responds or you resolve it. You can send at most 3 SOS alerts per hour, so please use it only for real emergencies and call emergency services too.',
  'help.faq.hide.q': 'How do I stop appearing in donor searches?',
  'help.faq.hide.a':
      'Turn off "Available to donate" or "Share my approximate location" in Settings. You will no longer be matched or shown on the map. You will also be hidden automatically for 90 days after each donation.',
  'help.faq.rewards.q': 'How do rewards work?',
  'help.faq.rewards.a':
      'Each donation confirmed by the requester earns 50 points. Points unlock tiers: Bronze (0), Silver (1000), Gold (3000) and Platinum (5000). Points are awarded by the server only, after confirmation.',
  'help.faq.verify.q': 'What does the verified badge mean?',
  'help.faq.verify.a':
      'Verified donors have had their identity checked by an administrator. Verified phone numbers were confirmed with an SMS code.',
  'help.faq.delete.q': 'How do I delete my account?',
  'help.faq.delete.a':
      'Go to Settings → Account & security → Delete account. You can download a copy of your data first. Deleting closes your open requests and cannot be undone.',
  'help.contact': 'Email support',
  'help.emailFailed': 'No email app found. Write to us at {email}.',
  'help.reportsHint': 'See the status of reports you have filed',
  'help.emergency': 'In a medical emergency',
  'help.emergency.subtitle': 'Call 1122 (Rescue) or go to the nearest hospital.',

  // ------------------------------------------------------------ reports
  'reports.title': 'My reports',
  'reports.empty': "You haven't reported anything. Thank you for keeping Blood Connect safe.",
  'reports.error': 'Could not load your reports. Check your connection.',
  'reports.adminNote': 'Admin note',
  'reports.type.fraud': 'Fraud',
  'reports.type.misuse': 'Misuse',
  'reports.type.fake_profile': 'Fake profile',
  'reports.type.harassment': 'Harassment',
  'reports.type.other': 'Other',
  'reports.status.pending': 'Pending',
  'reports.status.investigating': 'Investigating',
  'reports.status.resolved': 'Resolved',
  'reports.status.dismissed': 'Dismissed',

  // -------------------------------------------------------------- about
  'about.title': 'About',
  'about.version': 'Version {version}',
  'about.body':
      'Blood Connect links voluntary blood donors with patients and families who need blood in Pakistan, quickly and privately.',
  'about.licenses': 'Open-source licenses',

  // -------------------------------------------------------------- legal
  'legal.terms': 'Terms of use',
  'legal.privacy': 'Privacy policy',
  'legal.updated': 'Last updated: December 2026',
  'legal.terms.s1.title': '1. What Blood Connect is',
  'legal.terms.s1.body':
      'Blood Connect is a free service that helps voluntary donors and people who need blood find each other. It is not a blood bank or a medical provider and does not replace hospital screening, cross-matching or medical advice.',
  'legal.terms.s2.title': '2. Your account',
  'legal.terms.s2.body':
      'Give accurate information, keep your password secret and use one account per person. You must be old enough to donate or be acting for a patient.',
  'legal.terms.s3.title': '3. Genuine requests only',
  'legal.terms.s3.body':
      'Post only real requests for real patients. Never ask for or offer money for blood. Fake, misleading or commercial requests, harassment and misuse of other users\' phone numbers lead to suspension.',
  'legal.terms.s4.title': '4. Donating',
  'legal.terms.s4.body':
      'Donating is always voluntary. You can withdraw before donating. Follow the hospital\'s instructions; they decide whether you can donate.',
  'legal.terms.s5.title': '5. Rewards',
  'legal.terms.s5.body':
      'Points and badges are a thank-you, have no cash value and are awarded only for donations confirmed by the requester. Points gained by abuse are removed.',
  'legal.terms.s6.title': '6. Ending your account',
  'legal.terms.s6.body':
      'You can delete your account at any time in Settings. We may suspend accounts that break these terms.',
  'legal.privacy.s1.title': '1. What we collect',
  'legal.privacy.s1.body':
      'Name, email, blood group, city, phone number, optional CNIC, your requests and donations, chat messages and photos, call history (who, when, how long — never the audio), and your approximate location. Your exact location is collected only during a live trip you agree to share (section 7).',
  'legal.privacy.s2.title': '2. What others can see',
  'legal.privacy.s2.body':
      'Other users see your name, blood group, city and approximate location (rounded to about 1 km) — never your exact position. Your phone number is shared only when you choose to, for example by tapping "Share my phone number" in a chat. This includes chats opened before a donor accepts a request: nothing is shared until you act. CNIC is visible only to administrators.',
  'legal.privacy.s3.title': '3. How we use it',
  'legal.privacy.s3.body':
      'To match donors and requests, send notifications you have allowed, prevent fraud and improve the service. We do not sell your data.',
  'legal.privacy.s4.title': '4. Notifications',
  'legal.privacy.s4.body':
      'You choose which alerts you receive in Settings → Notifications. Turning off "Push notifications" stops every push alert except incoming voice calls; updates still appear in your in-app notification inbox. If you have no device signed in, urgent SOS alerts may be sent by SMS instead (section 9).',
  'legal.privacy.s5.title': '5. Your choices',
  'legal.privacy.s5.body':
      'You can turn off location sharing, stop being available, download all your data as a file, or permanently delete your account from Settings.',
  'legal.privacy.s6.title': '6. Deletion',
  'legal.privacy.s6.body':
      'When you delete your account we remove your profile, contact details, devices and notifications, close your open requests and replace your name on past requests with "Deleted user". Donation records are kept without your profile so other users\' history stays correct.',

  // ------------------------------------------------------------ account
  'account.changePassword': 'Change password',
  'account.changePassword.done': 'Password changed',
  'account.currentPassword': 'Current password',
  'account.newPassword': 'New password',
  'account.samePassword': 'Choose a password different from your current one',
  'account.weakPassword':
      'Use at least 10 characters with upper and lower case letters, a number and a symbol',
  'account.changeEmail': 'Change email',
  'account.changeEmail.explain':
      'We will send a link to the new address. Your email changes after you open it.',
  'account.newEmail': 'New email',
  'account.changeEmail.send': 'Send link',
  'account.changeEmail.sentTitle': 'Check your inbox',
  'account.changeEmail.sent':
      'We sent a verification link to {email}. Your email will change after you open it. You may need to sign in again.',
  'account.download': 'Download my data',
  'account.download.subtitle': 'A JSON file with your profile, requests and donations',
  'account.download.preparing': 'Preparing your data…',
  'account.download.subject': 'My Blood Connect data',
  'account.delete': 'Delete account',
  'account.delete.heading': 'Delete your account permanently?',
  'account.delete.point1': 'Your profile, phone number, CNIC, devices and notifications are deleted.',
  'account.delete.point2':
      'Your open requests are closed and donors are released. Your name on past requests becomes "Deleted user".',
  'account.delete.point3': 'Any donation you committed to is withdrawn and the requester is told.',
  'account.delete.point4': 'Your points and badges are lost. This cannot be undone.',
  'account.delete.downloadFirst': 'Download my data first',
  'account.delete.typeLabel': 'Type {word} to confirm',
  'account.delete.action': 'Delete my account',

  // ------------------------------------------------- area string files
  ...enDonorMain,
  ...enDonorMore,
  ...enReceiver,
  ...enRequests,
  ...enComms,
  ...enAdmin,
  ...enServerErrors,
  ...enEnums,
  ...enScheduling,
  ...enChatCalls,
  ...enLegal,
};
