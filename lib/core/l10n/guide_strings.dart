import 'app_strings.dart';

/// Copy for the first-run guide (Avi, 7.12.2026): the three "how it works"
/// pages after sign-up, and the one-line hints at the top of each part of the
/// app until the person taps "got it".
extension GuideStrings on AppStrings {
  bool get _he => localeCode == 'he';

  String _t(String he, String en) => _he ? he : en;

  // -- how it works (after sign-up) -------------------------------------------

  String get guideScannedTitle => _t('סרקת.', 'You scanned.');
  String get guideWelcomeTitle => _t('ככה זה עובד.', 'Here is how it works.');
  String get guidePage1Body => _t(
        'כל מי שמופיע כאן וירטואלית נמצא איתך עכשיו באותו מקום פיזית — פנויים ורוצים שיפנו אליהם.',
        'Everyone you see here virtually is in the same place as you right now — single, and happy to be approached.',
      );
  String get guidePage2Title => _t('ראיתם מישהו באפליקציה?', 'Saw someone in the app?');
  String get guidePage2Body => _t(
        'זהו אותו במקום. תראו אם האנרגיה מתאימה לכם — אם כן, שלחו Wink ותמתינו לתגובה.',
        'Spot them in the room. See if the energy is right — if so, send a Wink and wait for a reply.',
      );
  String get guidePage3Title => _t('התקבלה תגובה הדדית.', 'It\'s mutual.');
  String get guidePage3Body => _t(
        'אתם נכנסים לצ\'אט של 10 דקות. בסוף, תחליטו אם להיפגש או להמשיך הלאה. 😄',
        'You get a 10-minute chat. At the end, decide whether to meet or move on. 😄',
      );
  String get guideNext => _t('הבא', 'Next');
  String get guideSkip => _t('דלג', 'Skip');
  String get guideStart => _t('יאללה, נכנסים', 'Let\'s go');

  // -- hints, one per part of the app -------------------------------------------

  String get hintGotIt => _t('הבנתי', 'Got it');
  String get hintHome => _t(
        'לוחצים GO LIVE ובוחרים: "סביבי" או סריקת ה-QR של המקום. רק אז רואים את מי שנמצא כאן — ורק אז רואים אותך.',
        'Press GO LIVE and choose "around me" or scan the place\'s QR. Only then do you see who is here — and only then do they see you.',
      );
  String get hintRoom => _t(
        'אלה האנשים שנמצאים איתך עכשיו. לחיצה על תמונה פותחת את הפרופיל, החלקה — הבא בתור, וכפתור ה-Wink שולח.',
        'These are the people here with you now. Tap a photo for the profile, swipe for the next one, and the Wink button sends.',
      );
  String get hintChats => _t(
        'כששניכם שולחים Wink — יש Match והוא מופיע כאן. הצ\'אט נמשך 10 דקות מהתשובה הראשונה.',
        'When you both send a Wink it\'s a Match, and it shows up here. The chat lasts 10 minutes from the first reply.',
      );
  String get hintChat => _t(
        'יש לכם 10 דקות. כשהן נגמרות כל אחד בוחר: נפגשים, מדברים בטלפון או ממשיכים הלאה.',
        'You have 10 minutes. When they\'re up you each choose: meet, talk on the phone, or move on.',
      );
  String get hintMe => _t(
        'כאן התמונות, האימות והכרטיס הדיגיטלי שלך. תמונות אמיתיות = יותר Wink.',
        'Your photos, verification and digital card live here. Real photos = more Winks.',
      );
}
