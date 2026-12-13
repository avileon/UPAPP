import '../../domain/entities/browser_kind.dart';
import 'app_strings.dart';

/// Copy for the December 2026 QA round: location help, quick sign-up, the
/// "in a chat" tag, ending a chat and taking back a Wink.
extension QaStrings on AppStrings {
  bool get _he => localeCode == 'he';

  String _t(String he, String en) => _he ? he : en;

  // -- location -------------------------------------------------------------

  String get locWhyTitle => _t('רגע לפני — מיקום', 'One thing first — location');
  String get locWhyBody => _t(
        'כדי להראות לך רק את מי שנמצא איתך עכשיו, הטלפון ישאל אם לשתף מיקום. '
            'לחצו "אישור" / "Allow".\n\nאנחנו לא שומרים את המיקום שלך ולא מראים אותו לאף אחד.',
        'To show you only the people who are here with you right now, your phone '
            'will ask to share your location. Tap "Allow".\n\nWe never store your '
            'location or show it to anyone.',
      );
  String get locWhyOk => _t('הבנתי, להמשיך', 'Got it, continue');

  String get locBlockedTitle => _t('המיקום חסום', 'Location is blocked');
  String get locOffTitle => _t('המיקום כבוי בטלפון', 'Location is off');
  String get locBlockedLead => _t(
        'בלי מיקום אי אפשר לדעת מי איתך. הטלפון לא ישאל שוב בעצמו — צריך לפתוח את זה פעם אחת:',
        'Without location we cannot tell who is with you. Your phone will not ask '
            'again by itself — allow it once:',
      );
  String get locOffLead => _t(
        'שירותי המיקום של הטלפון כבויים:',
        'Your phone\'s location services are off:',
      );
  String get locRetry => _t('סידרתי — לנסות שוב', 'Done — try again');
  String get locCancel => _t('לא עכשיו', 'Not now');
  String get locStillBlocked => _t(
        'עדיין חסום. אם שיניתם הגדרה — סגרו ופתחו את האפליקציה.',
        'Still blocked. If you changed a setting, close and reopen the app.',
      );

  List<String> locSteps(BrowserKind kind) => switch (kind) {
        BrowserKind.chromeAndroid => <String>[
            _t('לחצו על סמל המנעול / ההגדרות ליד הכתובת למעלה',
                'Tap the lock / settings icon next to the address bar'),
            _t('"הרשאות" ← "מיקום" ← "אפשר"', '"Permissions" → "Location" → "Allow"'),
            _t('אם זה לא עוזר: הגדרות הטלפון ← אפליקציות ← Chrome ← הרשאות ← מיקום ← "אפשר"',
                'If that does not help: phone Settings → Apps → Chrome → Permissions → Location → "Allow"'),
          ],
        BrowserKind.samsung => <String>[
            _t('תפריט (☰) למטה ← הגדרות ← אתרים והורדות ← הרשאות אתר ← מיקום',
                'Menu (☰) → Settings → Sites and downloads → Site permissions → Location'),
            _t('מצאו את appdate.co.il ואפשרו', 'Find appdate.co.il and allow it'),
            _t('אם זה לא עוזר: הגדרות הטלפון ← אפליקציות ← Samsung Internet ← הרשאות ← מיקום',
                'If that does not help: phone Settings → Apps → Samsung Internet → Permissions → Location'),
          ],
        BrowserKind.iosSafari => <String>[
            _t('הגדרות האייפון ← פרטיות ואבטחה ← שירותי מיקום ← מופעל',
                'iPhone Settings → Privacy & Security → Location Services → On'),
            _t('באותו מסך: "אתרי Safari" ← "בזמן השימוש"',
                'Same screen: "Safari Websites" → "While Using the App"'),
            _t('בספארי: "aA" ליד הכתובת ← הגדרות אתר ← מיקום ← "אפשר"',
                'In Safari: "aA" by the address → Website Settings → Location → "Allow"'),
          ],
        BrowserKind.desktop => <String>[
            _t('לחצו על סמל המנעול ליד הכתובת', 'Click the lock icon next to the address'),
            _t('מיקום ← "אפשר", ואז רעננו את הדף', 'Location → "Allow", then reload the page'),
          ],
        BrowserKind.native => <String>[
            _t('הגדרות הטלפון ← אפליקציות ← AppDate ← הרשאות ← מיקום ← "אפשר"',
                'Phone Settings → Apps → AppDate → Permissions → Location → "Allow"'),
          ],
      };

  List<String> get locOffSteps => <String>[
        _t('משכו את סרגל ההתראות למטה והדליקו "מיקום"',
            'Pull down the quick settings and turn on "Location"'),
        _t('באייפון: הגדרות ← פרטיות ואבטחה ← שירותי מיקום',
            'On iPhone: Settings → Privacy & Security → Location Services'),
      ];

  // -- quick sign-up ----------------------------------------------------------

  String get quickTitle => _t('כמה פרטים וזהו', 'A few details and you are in');
  String get quickPhotoTitle => _t('תמונה אחת שלך', 'One photo of you');
  String get quickPhotoHint => _t(
        'מספיקה אחת כדי להתחיל. עוד תמונות וקצת עליך — אחר כך, מהטאב "אני".',
        'One is enough to start. More photos and a line about you — later, from the "Me" tab.',
      );
  String get quickPhotoNeeded => _t('צריך תמונה אחת כדי להמשיך', 'Add one photo to continue');
  String get quickVerifyTitle => _t('אימות פנים קצר', 'A quick face check');
  String get quickVerifyBody => _t(
        'שלוש שניות מול המצלמה — כך כולם יודעים שאת/ה זה באמת את/ה. '
            'אם זה לא מצליח עכשיו, נכנסים בכל זאת ומשלימים תוך 48 שעות.',
        'Three seconds in front of the camera, so everyone knows it is really you. '
            'If it does not work now, you are in anyway — finish within 48 hours.',
      );
  String get quickVerifyNow => _t('לאמת עכשיו', 'Verify now');
  String get quickVerifyLater => _t('אחר כך', 'Later');
  String quickGraceBanner(int hours) => _t(
        hours <= 1
            ? 'נשארה פחות משעה להשלים אימות פנים'
            : 'נשארו $hours שעות להשלים אימות פנים — אחר כך לא תופיע/י לאחרים',
        hours <= 1
            ? 'Less than an hour left to finish the face check'
            : '$hours hours left to finish the face check — after that others will not see you',
      );

  // -- chats ------------------------------------------------------------------

  String get inChatTag => _t('בשיחה', 'In a chat');
  String inChatLocked(String name) => _t(
        '$name באמצע שיחה עכשיו. אפשר לשלוח Wink כשהיא תסתיים.',
        '$name is in a chat right now. You can Wink once it ends.',
      );
  String get endChat => _t('לא בשבילי — לסיים', 'Not for me — end it');
  String endChatConfirmTitle(String name) =>
      _t('לסיים את השיחה עם $name?', 'End the chat with $name?');
  String endChatConfirmBody(String name) => _t(
        'השיחה תיסגר לשניכם ותחזרו לחדר. $name לא יראה סיבה — רק שהשיחה הסתיימה.',
        'The chat closes for both of you and you are back in the room. $name sees no reason — only that it ended.',
      );
  String get endChatYes => _t('לסיים', 'End it');
  String get endChatNo => _t('להמשיך לדבר', 'Keep talking');

  // -- taking back a Wink -----------------------------------------------------

  String get winkCancel => _t('ביטול Wink', 'Take back Wink');
  String winkCancelled(String name) =>
      _t('ה-Wink ל$name בוטל', 'Wink to $name taken back');
}
