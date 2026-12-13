import 'app_strings.dart';

/// Copy for the October 2026 dating features: venues, the people viewer,
/// hide/block, photos and the live face check.
///
/// An extension rather than more fields on [AppStrings], so each sentence sits
/// next to its translation instead of 900 lines away from it. Hebrew is the
/// reference copy, as everywhere else.
extension DatingStrings on AppStrings {
  bool get _he => localeCode == 'he';

  String _t(String he, String en) => _he ? he : en;

  // -- the UP allowance --------------------------------------------------

  String upsLeftHere(int left, int limit) => _t(
        left == 1 ? 'נשאר לך Wink אחד כאן הלילה' : 'נשארו לך $left מתוך $limit Wink כאן הלילה',
        left == 1 ? 'One Wink left here tonight' : '$left of $limit Winks left here tonight',
      );
  String get upsSpentHere => _t(
        'נגמרו ה-Wink שלך כאן הלילה. מחר — 4 חדשים, או במקום אחר.',
        'No Winks left here tonight. Four new ones tomorrow, or at another place.',
      );
  String get upsReplyFree => _t(
        'להחזיר Wink למי ששלח לך — תמיד בחינם',
        'Sending a Wink back is always free',
      );
  String upPendingTo(String name) => _t('Wink ל$name', 'Wink to $name');
  String get upUndo => _t('ביטול', 'Undo');
  String get upTapHint => _t('לוחצים על כפתור ה-Wink כדי לשלוח', 'Press the Wink button to send');
  String get peopleHereTitle => _t('מי כאן', 'Who is here');
  String get nobodyHereYet => _t('עוד אין אף אחד. נשארים — אנשים מגיעים.',
      'Nobody yet. Stay — people arrive.');

  String get youAreAtPrefix => _t('אתם ב-', 'You are at ');
  String hereCount(int count) => _t(' · $count כאן', ' · $count here');

  // -- the chat, then the decision ---------------------------------------------

  String chatTimeLeft(String clock) =>
      _t('נשארו $clock לצ\'אט', '$clock left to chat');
  String get chatTimerIdle => _t(
        'יש לכם 10 דקות לצ\'אט — השעון מתחיל מהתשובה הראשונה',
        'You get 10 minutes to chat — the clock starts at the first reply',
      );
  String get dateNotForMe => _t('לא מתאים לי', 'Not for me');
  String get dateDecideTitle => _t('הזמן נגמר — מה עכשיו?', 'Time is up — what now?');
  String get dateDecideBody => _t(
        'כל אחד בוחר. רק אם שניכם בוחרים "טלפון" — המספרים נחשפים.',
        'You each choose. Numbers are shown only if you both pick the phone.',
      );
  String dateWaitingFor(String name) => _t(
        name.isEmpty ? 'מחכים לבחירה של הצד השני…' : 'מחכים לבחירה של $name…',
        name.isEmpty ? 'Waiting for the other side…' : 'Waiting for $name…',
      );
  String get dateChoiceMeet => _t('ממשיכים לדייט — נפגשים עכשיו', 'Let\'s date — meet now');
  String get dateChoicePhone => _t('נדבר קודם בטלפון', 'Talk on the phone first');
  String get dateChoiceNo => _t('פחות מתאים', 'Not a match');
  String datePhoneTitle(String name) =>
      _t(name.isEmpty ? 'שניכם רוצים לדבר' : 'הטלפון של $name', name.isEmpty ? 'You both want to talk' : '$name\'s number');
  String get dateCallNow => _t('להתקשר', 'Call');
  String get dateCopy => _t('העתקה', 'Copy');
  String get dateMeetBody => _t(
        'שניכם רוצים להמשיך. אתם באותו מקום — לכו להגיד שלום. הצ\'אט פתוח לתיאום.',
        'You both want to go on. You are in the same place — go say hi. The chat stays open to find each other.',
      );
  String get dateEndedBody => _t(
        'הצ\'אט הסתיים. החדר פתוח שוב — אפשר לחזור לראות מי כאן.',
        'This chat has ended. The room is open again.',
      );
  String inDateBanner(String name) => _t(
        name.isEmpty ? 'את/ה באמצע שיחה — Wink חדשים מחכים עד שתחליטו' : 'את/ה באמצע שיחה עם $name — Wink חדשים מחכים עד שתחליטו',
        name.isEmpty ? 'You are in a chat — new Winks wait until you decide' : 'You are in a chat with $name — new Winks wait until you decide',
      );
  String get inDateOpenChat => _t('לצ\'אט', 'Open chat');
  String get liveOffStatus => _t('לא ב-LIVE · אף אחד לא רואה אותך', 'Not LIVE · nobody can see you');
  String get liveOnStatus => _t('ב-LIVE · רואים אותך', 'LIVE · you are visible');
  String get readyWhenYouAre => _t(
        'הכל מוכן. לוחצים על הכפתור כשרוצים להתחיל.',
        'All set. Press the button when you want to start.',
      );
  String get addPhotosHint => _t(
        'אפשר לבחור כמה תמונות יחד מהגלריה. ⭐ = תמונה ראשית — לוחצים על הכוכב כדי להחליף.',
        'Pick several photos at once from the gallery. ⭐ = main photo — tap a star to change it.',
      );
  String get birthDateTypeHint => _t('יום/חודש/שנה', 'DD/MM/YYYY');
  String get saveAndContinue => _t('שמירה והמשך', 'Save and continue');
  String get fillNameAndDate =>
      _t('חסר: שם פרטי ותאריך לידה', 'Missing: first name and birth date');
  String get chatTimeUpTitle => _t('בואו להיפגש!', 'Go and meet!');
  // -- decisions from the operator ------------------------------------------

  String get noticeApprovedTitle => _t('אושרת! ✓', 'You are verified! ✓');
  String get noticeApprovedBody => _t(
        'בדקנו את התמונות שלך ואישרנו. מעכשיו יש לך תג מאומת ואפשר להיכנס ל-Live בלי הגבלת זמן.',
        'We checked your photos and approved them. You now have the verified badge and Live has no time limit.',
      );
  String get noticeApprovedAction => _t('יאללה', "Let's go");
  String get noticeRejectedTitle => _t('האימות לא אושר', 'Verification not approved');
  String get noticeRejectedBody => _t(
        'לא הצלחנו לאשר שהתמונות שלך תואמות לך. אפשר לנסות שוב — זה לוקח חצי דקה.',
        'We could not confirm your photos match you. You can try again — it takes half a minute.',
      );
  String get noticeRetryAction => _t('לנסות שוב', 'Try again');

  String get chatTimeUpBody => _t(
        'זמן הצ\'אט נגמר — עכשיו מחליטים אם ממשיכים לדייט.',
        'Chat time is up — now decide whether to go on to a date.',
      );

  // -- leaving ---------------------------------------------------------------

  String get exitTitle => _t('לצאת מ-AppDate?', 'Leave AppDate?');
  String get exitBody => _t(
        'בטוח שאתה רוצה לצאת מהאפליקציה?',
        'Are you sure you want to leave the app?',
      );
  String get exitStay => _t('להישאר', 'Stay');
  String get exitLeave => _t('יציאה', 'Leave');

  // -- where ---------------------------------------------------------------

  String get whereQuestion => _t('איפה אתם?', 'Where are you?');
  String get modeArea => _t('באזור שלי', 'Around me');
  String get modeAreaHint =>
      _t('כל מי שב-Live בסביבה הקרובה', 'Everyone Live close by');
  String get modeVenue => _t('לסרוק QR של המקום', 'Scan the place QR');
  String get modeVenueHint =>
      _t('סורקים את ה-QR של הפאב, הבר או האולם', 'Scan the bar or hall QR');
  String get scanQr => _t('סריקת QR', 'Scan QR');
  String get scanTitle => _t('סרקו את ה-QR של המקום', 'Scan the place QR');
  String get scanHint => _t(
        'כוונו את המצלמה לקוד שעל הדלפק, השולחן או הקיר',
        'Point the camera at the code on the bar, table or wall',
      );
  String get scanTypeCode => _t('או הקלידו את הקוד', 'Or type the code');
  String get scanCodeHint => _t('הקוד שמתחת ל-QR', 'The code under the QR');
  String get scanInvalid =>
      _t('זה לא קוד של מקום ב-AppDate', 'That is not an AppDate place code');
  String get scanPhoto => _t('לחצו כאן לצלם את הקוד עם המצלמה', 'Tap here to photograph the code with the camera');
  String get scanPhotoNoCode => _t(
        'לא מצאנו QR בתמונה. צלמו שוב מקרוב, שהקוד ימלא את התמונה.',
        'No QR found in the photo. Take it again closer, so the code fills the frame.',
      );
  String get scanStarting => _t('פותחים את המצלמה…', 'Opening the camera…');
  String get scanStuck => _t(
        'המצלמה לא נפתחה. נסו שוב, או סרקו עם אפליקציית המצלמה של הטלפון.',
        'The camera did not open. Try again, or scan with the phone camera app.',
      );
  String get scanRetry => _t('לפתוח שוב את המצלמה', 'Open the camera again');
  String get scanCameraUnavailable => _t(
        'המצלמה לא זמינה כאן. אפשר להקליד את הקוד שמתחת ל-QR.',
        'The camera is not available here. Type the code under the QR.',
      );

  // -- joining a venue -----------------------------------------------------

  String get joinBody => _t(
        'כדי להיכנס נוודא שאתם באמת כאן — לפי המיקום של הטלפון. '
            'המיקום משמש רק לבדיקה הזו ולא נשמר.',
        'To get in we check you are really here, using the phone location. '
            'It is used for this check only and not stored.',
      );
  String get joinButton => _t('אימות מיקום וכניסה', 'Check location and join');
  String joinHour(int minutes) => _t(
        'הכניסה ל-$minutes דקות. אחרי זה סורקים שוב.',
        'You are in for $minutes minutes, then scan again.',
      );
  String distanceFromPlace(int metres, int accuracy) {
    final String d = metres >= 1000
        ? '${(metres / 1000).toStringAsFixed(1)} ${_t('ק"מ', 'km')}'
        : '$metres ${_t('מ\'', 'm')}';
    return _t(
      'הטלפון נמצא במרחק כ-$d מהמקום (דיוק ±$accuracy מ\').',
      'Your phone is about $d from the place (±$accuracy m).',
    );
  }

  String welcomeTo(String name) =>
      _t('ברוכים הבאים ל-$name!', 'Welcome to $name!');

  String get joinUnknown =>
      _t('המקום הזה לא רשום ב-AppDate', 'This place is not on AppDate');
  String get locating => _t('מאתרים מיקום…', 'Finding your location…');
  String get joining => _t('נכנסים…', 'Joining…');
  String venueLiveTitle(String name) => _t('אתם ב-$name', 'You are at $name');
  String venueEnded(String name) =>
      _t('השעה שלכם ב-$name נגמרה', 'Your hour at $name is over');
  String get scanAgain => _t('סריקה חוזרת', 'Scan again');
  String get areaLiveTitle => _t('אתם באזור', 'You are Live around here');
  String get quietAreaBody => _t(
        'עוד אין אנשים ב-Live סביבך. השאירו את AppDate פתוחה — מי שיצטרף יופיע כאן.',
        'Nobody Live around you yet. Keep AppDate open — whoever joins shows up here.',
      );
  String get seePeople => _t('לראות מי כאן', 'See who is here');
  String get stillHere => _t('עדיין כאן? סרקו שוב כדי להישאר', 'Still here? Scan again to stay');

  // -- people viewer -------------------------------------------------------

  String get upAction => 'Wink';
  String get upSentShort => _t('נשלח', 'Sent');
  String get sentYouUpBadge => _t('שלח/ה לך Wink', 'Sent you a Wink');
  String get noOneLeft => _t('אין עוד אנשים כרגע', 'Nobody else right now');
  String photoOf(int index, int count) =>
      _t('תמונה $index מתוך $count', 'Photo $index of $count');

  // -- celebrations --------------------------------------------------------

  String incomingUpTitle(String name) =>
      _t('$name שלח/ה לך Wink!', '$name sent you a Wink!');
  String get incomingUpBody =>
      _t('נמצאים כאן עכשיו. מחזירים?', 'They are here right now. Wink back?');
  String get upBackAction => _t('Wink בחזרה', 'Wink back');
  String get laterAction => _t('אחר כך', 'Later');
  String newMatchTitle(String name) =>
      _t('את/ה ו-$name — יש Wink הדדי!', 'You and $name — it is mutual!');
  String get openChat => _t('לשיחה', 'Open chat');

  // -- hide and block ------------------------------------------------------

  String get hideForVisit => _t('הסתרה זמנית', 'Hide for now');
  String get hideForVisitHint => _t(
        'לא תראו אותו/ה עד הפעם הבאה שתהיו באותו מקום',
        'You will not see them until next time you are in the same place',
      );
  String hiddenDone(String name) => _t(
        '$name הוסתר/ה עד הביקור הבא',
        '$name is hidden until next time',
      );
  String get blockHint =>
      _t('לא תראו זה את זה יותר — עד שתשחררו', 'Neither of you sees the other until you unblock');
  String get blockedTitle => _t('חסומים', 'Blocked');
  String get blockedEmpty => _t('אין אף אחד ברשימה', 'Nobody here');
  String get blockedBody => _t(
        'שחרור חסימה מאפשר לכם לראות זה את זה שוב. Wink והתאמות שנמחקו לא חוזרים.',
        'Unblocking lets you see each other again. Deleted Winks and matches do not come back.',
      );
  String get unblock => _t('שחרור', 'Unblock');
  String unblockedDone(String name) =>
      _t('$name שוחרר/ה מחסימה', '$name is unblocked');

  // -- photos --------------------------------------------------------------

  String get photosFourBody => _t(
        'עד 4 תמונות. הראשית היא זו שכולם רואים קודם — לחצו על תמונה כדי לבחור אותה.',
        'Up to 4 photos. The main one is what everyone sees first — tap a photo to choose it.',
      );
  String get takePhoto => _t('צילום עכשיו', 'Take a photo');
  String get chooseFromGallery => _t('בחירה מהגלריה', 'Choose from gallery');
  String get makeMain => _t('הגדרה כתמונה ראשית', 'Make main photo');
  String get deletePhoto => _t('מחיקת התמונה', 'Delete photo');
  String get photoInReview => _t('בבדיקה', 'In review');
  String get photoRejected => _t('לא תואם · מוסתרת', 'No match · hidden');
  String get photoRejectedHint => _t(
        'התמונה לא תואמת לפנים שאימתת, ולכן אחרים לא רואים אותה.',
        'This photo does not match your verified face, so others cannot see it.',
      );

  // -- live face check -----------------------------------------------------

  String get faceTitle => _t('אימות פנים', 'Face check');
  String get faceHeadline =>
      _t('נראה שזה באמת את/ה', 'Show it is really you');
  String get faceBody => _t(
        'המצלמה תיפתח ונבקש ממך לסובב את הראש לפי הוראות. זה לוקח כ-15 שניות. '
            'אחרי האימות, כל תמונה שתעלו תיבדק שהיא שלך.',
        'The camera opens and we ask you to turn your head a few times. About 15 '
            'seconds. After that, every photo you upload is checked to be you.',
      );
  String get consentTitle => _t('לפני שמתחילים', 'Before we start');
  String get consentBody => _t(
        'נשמור תבנית מספרית מוצפנת של הפנים (לא תמונה), רק כדי להשוות אליה את '
            'תמונות הפרופיל שלך. התמונות מהמצלמה נמחקות מיד. אפשר למחוק את התבנית '
            'בכל רגע מההגדרות.',
        'We keep an encrypted numeric template of your face (not a picture), only '
            'to compare your profile photos with it. Camera frames are deleted right '
            'away. You can delete the template at any time in settings.',
      );
  String get consentAgree => _t('מסכים/ה, מתחילים', 'I agree, start');
  String get startCheck => _t('התחלת אימות', 'Start the check');
  String get stepCenter => _t('הסתכלו ישר למצלמה', 'Look straight at the camera');
  String get stepLeft => _t('סובבו את הראש שמאלה', 'Turn your head to the left');
  String get stepRight => _t('סובבו את הראש ימינה', 'Turn your head to the right');
  String get holdStill => _t('החזיקו…', 'Hold…');
  String get checkingFace => _t('בודקים…', 'Checking…');
  String get faceApproved => _t('הפנים אומתו!', 'Face verified!');
  String get faceApprovedBody => _t(
        'מעכשיו אפשר להיכנס ל-Live, ותמונות חדשות ייבדקו אוטומטית.',
        'You can go Live now, and new photos are checked automatically.',
      );
  String get facePending => _t('כמעט — מישהו יעבור על זה', 'Almost — someone will take a look');
  String get facePendingBody => _t(
        'חלק מהצילומים לא היו חדים מספיק, אז אדם יבדוק. בדרך כלל תוך שעות.',
        'Some frames were not sharp enough, so a person will check. Usually within hours.',
      );
  /// "Until 21:40" today, "until tomorrow 09:15" otherwise.
  String pendingGraceUntil(DateTime ends) {
    final DateTime now = DateTime.now();
    final String hm =
        '${ends.hour.toString().padLeft(2, '0')}:${ends.minute.toString().padLeft(2, '0')}';
    final bool today =
        ends.year == now.year && ends.month == now.month && ends.day == now.day;
    return today
        ? _t('בינתיים הכול פתוח לך — עד היום ב-$hm.',
            'Meanwhile everything is open to you — until $hm today.')
        : _t('בינתיים הכול פתוח לך — עד מחר ב-$hm.',
            'Meanwhile everything is open to you — until tomorrow at $hm.');
  }

  String get pendingContinue => _t('להמשיך ל-Live', 'Continue to Live');
  String get pendingNotifyMe =>
      _t('תודיעו לי לטלפון כשמאשרים', 'Notify my phone when approved');
  String get pendingWillNotify =>
      _t('נשלח לך התראה לטלפון ברגע שנאשר.', 'We will notify your phone as soon as it is approved.');
  String get pendingPushBlocked => _t(
        'ההתראות חסומות בדפדפן. תראו את התשובה כאן כשתיכנסו.',
        'Notifications are blocked in this browser. You will see the answer here next time.',
      );
  String get tryAgain => _t('לנסות שוב', 'Try again');
  String get manualFallback =>
      _t('אימות ידני במקום זה (סלפי בתנוחה)', 'Verify manually instead (pose selfie)');
  String get cameraDenied => _t(
        'אין גישה למצלמה. אשרו גישה בדפדפן או בהגדרות ונסו שוב.',
        'No camera access. Allow it in the browser or settings and try again.',
      );
  String get deleteFace => _t('מחיקת נתוני הפנים', 'Delete face data');
  String get deleteFaceDone => _t('נתוני הפנים נמחקו', 'Face data deleted');
  String get pendingVerificationTag => _t('ממתין לאימות', 'Pending verification');
  String graceBanner(int hours) => _t(
        hours <= 1
            ? 'חשבון חדש: אפשר להשתמש בהכל עוד פחות משעה, עד שהאימות שלך יאושר.'
            : 'חשבון חדש: אפשר להשתמש בהכל עוד $hours שעות, עד שהאימות שלך יאושר.',
        hours <= 1
            ? 'New account: you can use everything for less than an hour more, until your verification is approved.'
            : 'New account: you can use everything for $hours more hours, until your verification is approved.',
      );
  String get verifyToGoLive => _t('אימות פנים', 'Verify face');

  String faceReason(String? reason) {
    switch (reason) {
      case 'no_face':
        return _t('לא זיהינו פנים. ודאו תאורה טובה ופנים במרכז.',
            'No face found. Use good light and keep your face centred.');
      case 'multiple_faces':
        return _t('יש יותר מאדם אחד בצילום.', 'More than one person in the frame.');
      case 'face_too_small':
        return _t('התקרבו למצלמה.', 'Come closer to the camera.');
      case 'wrong_direction':
        return _t('הסיבוב לא זוהה. סובבו את הראש יותר, לאט.',
            'The turn was not detected. Turn further, slowly.');
      case 'identity_mismatch':
      case 'replayed_frame':
        return _t('משהו לא הסתדר בין הצילומים. נסו שוב.',
            'The frames did not line up. Try again.');
      default:
        return _t('לא הצלחנו לאמת. נסו שוב באור טוב.',
            'We could not verify. Try again in good light.');
    }
  }

  // -- errors --------------------------------------------------------------

  /// Sentences for the server and device codes added with these features.
  /// Null for a code this file does not know.
  String? datingError(String? code) {
    switch (code) {
      case 'chat_time_up':
        return chatTimeUpBody;
      case 'in_a_date':
        return _t('את/ה באמצע שיחה. קודם מחליטים שם — ואז אפשר לשלוח Wink שוב.',
            'You are in a chat. Decide there first — then you can Wink again.');
      case 'person_unavailable':
        return _t('באמצע שיחה עכשיו. אפשר לשלוח Wink כשהיא תסתיים.',
            'In a chat right now. You can Wink once it ends.');
      case 'chat_not_started':
        return _t('אפשר לבחור אחרי שמישהו ענה.', 'You can choose once someone has replied.');
      case 'match_closed':
        return dateEndedBody;
      case 'account_suspended':
        return _t('החשבון הושעה. לבירור — פנו לצוות AppDate.',
            'This account is suspended. Contact the AppDate team.');
      case 'too_far':
        return _t('נראה שאתם לא במקום. היכנסו פנימה ונסו שוב.',
            'You do not seem to be there. Step inside and try again.');
      case 'location_required':
      case 'location_denied':
        return _t('צריך לאשר גישה למיקום כדי להיכנס.',
            'Location access is needed to join.');
      case 'location_blocked':
        return _t('המיקום חסום לאתר בדפדפן. צריך לפתוח אותו בהגדרות.',
            'Location is blocked for this site. It has to be allowed in settings.');
      case 'location_off':
        return _t('שירותי המיקום כבויים בטלפון.', 'Location services are off.');
      case 'location_timeout':
        return _t('לא הצלחנו לקבל מיקום. נסו שוב, אולי ליד חלון.',
            'Could not get a location. Try again, maybe near a window.');
      case 'venue_unknown':
        return joinUnknown;
      case 'verification_required':
        return _t('כדי להופיע לאחרים צריך קודם לאמת פנים.',
            'Verify your face first to appear to others.');
      case 'photo_no_face':
        return _t('לא מצאנו פנים בתמונה. העלו תמונה שרואים בה אתכם.',
            'No face in that photo. Upload one that shows you.');
      case 'photo_face_mismatch':
        return _t('זה לא נראה כמוך. אפשר להעלות רק תמונות שלך.',
            'That does not look like you. Only photos of you.');
      case 'face_service_unavailable':
        return _t('בדיקת הפנים לא זמינה כרגע. נסו שוב בעוד דקה.',
            'Face checks are unavailable right now. Try again in a minute.');
      case 'too_many_attempts':
        return _t('יותר מדי ניסיונות היום. נסו שוב מחר.',
            'Too many attempts today. Try again tomorrow.');
      case 'photo_limit_reached':
        return _t('אפשר עד 4 תמונות.', 'Up to 4 photos.');
      case 'consent_required':
        return _t('צריך הסכמה כדי להתחיל.', 'Consent is needed to start.');
      case 'not_live':
        return _t('צריך להיות ב-Live כדי להסתיר.', 'You need to be Live to hide someone.');
      default:
        return null;
    }
  }
}
