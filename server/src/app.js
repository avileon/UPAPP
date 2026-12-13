import { config, revealsOtp } from './config.js';
import { openDatabase } from './db/db.js';
import {
  intentsMeet,
  normaliseIntent,
  preferencesGateDiscovery,
} from './domain/intent.js';
import {
  FaceClient,
  FaceServiceUnavailable,
  judgeLiveAttempt,
  judgeProfilePhoto,
  LiveChallengeStore,
  TemplateSealer,
} from './domain/face.js';
import { nightKey } from './domain/night.js';
import { DATE_CHOICES, dateState } from './domain/date_flow.js';
import { normaliseVenue, PresenceStore } from './domain/presence.js';
import { CardStore } from './domain/cards.js';
import { cardGonePage, cardPage } from './site/card_page.js';
import {
  ChallengeStore,
  findPose,
  POSES,
} from './domain/verification.js';
import {
  isOfAge,
  mutuallyCompatible,
  REALITY_ANSWERS,
} from './domain/rules.js';
import {
  generateOtp,
  hashSecret,
  issueAccessToken,
  randomToken,
  safeEqual,
  verifyAccessToken,
} from './lib/crypto.js';
import {
  badRequest,
  createRouter,
  forbidden,
  HttpError,
  notFound,
  readJsonBody,
  sendBinary,
  etagMatches,
  sendJson,
  tooManyRequests,
  unauthorized,
} from './lib/http.js';
import { distanceM, insideVenue, readPosition } from './lib/geo.js';
import { PhotoStore, readBinaryBody, sniffImage } from './lib/media.js';
import { adminPage } from './lib/admin_page.js';
import { WalletSigner } from './lib/wallet.js';
import { Geocoder, RateLimiter, clientIp } from './lib/geocode.js';
import { siteAsset, sitePages } from './site/pages.js';
import { StaticSite } from './lib/static.js';
import { Mailer, MailSettings } from './lib/mailer.js';
import {
  notifyIncomingUp,
  notifyMatch,
  notifyNewMessage,
  notifyVenueEnding,
  notifyVerificationDecided,
  pushConfigured,
} from './push.js';
import { randomBytes } from 'node:crypto';
import { dirname, join } from 'node:path';
import { Store } from './store.js';

const GENDERS = ['male', 'female', 'other'];
const INTERESTS = ['men', 'women', 'everyone'];

/** Israeli-friendly normalisation: digits and a single leading +. */
function normalisePhone(raw) {
  if (typeof raw !== 'string') return null;
  const trimmed = raw.trim();
  const digits = trimmed.replace(/[^\d+]/g, '');
  const normalised = digits.startsWith('+')
    ? `+${digits.slice(1).replace(/\D/g, '')}`
    : digits.replace(/\D/g, '');
  const bare = normalised.replace(/^\+/, '');
  if (bare.length < 9 || bare.length > 15) return null;
  return normalised;
}

const str = (value, max) =>
  typeof value === 'string' ? value.trim().slice(0, max) : '';

/**
 * What one user is allowed to see about another.
 *
 * This is the only place a profile crosses the boundary, and it is deliberately
 * a whitelist. There is no distance, no last-seen, no phone, no vote count —
 * not hidden in the client, simply never sent.
 */
/**
 * The photos other people may see: checked against the owner's face, or
 * uploaded before checks existed. Anything waiting, unverified or rejected
 * stays visible to its owner only.
 */
function visiblePhotos(store, userId, profile) {
  const photos = JSON.parse(profile?.photos ?? '[]');
  const checks = store.photoChecks(userId);
  // New and not yet approved: what is waiting for a look is shown meanwhile.
  // A photo the face check rejected stays hidden, grace or not.
  const grace = graceEndsAt(store, store.findUser(userId)) !== null;
  return photos.filter(
    (key) =>
      checks[key] === undefined ||
      checks[key] === 'ok' ||
      (grace && checks[key] !== 'rejected'),
  );
}

/**
 * Until when a not-yet-approved account may use everything (ms), or null.
 *
 * Two windows, the later one wins:
 *
 * - New account (13.12.2026, quick sign-up): `newAccountGraceHours` from
 *   sign-up. The face check is offered during sign-up, and failing or
 *   skipping it does not keep anyone out — the window does the waiting.
 * - Sent to a human: `verificationGraceHours` from the moment a borderline
 *   check went to review, whatever the account's age — the doubt is ours.
 *
 * A reviewer's "no" closes both at once. An automatic "no" does not: that is
 * the case the new-account window exists for.
 */
function graceEndsAt(store, user, now = Date.now()) {
  if (!user || store.isSelfieVerified(user.id)) return null;
  const latest = store.latestVerification(user.id);
  // Decided later than it was filed = a person looked at it.
  const rejectedByReviewer =
    latest?.status === 'rejected' &&
    latest.decided_at !== null &&
    latest.decided_at !== latest.created_at;
  if (rejectedByReviewer) return null;

  let ends = null;
  const signupHours = config.live.newAccountGraceHours;
  const created = Date.parse(user.created_at ?? '');
  if (signupHours > 0 && !Number.isNaN(created)) {
    ends = created + signupHours * 3600_000;
  }
  const reviewHours = config.live.verificationGraceHours;
  const reviewFrom = Date.parse(user.review_grace_from ?? '');
  if (reviewHours > 0 && !Number.isNaN(reviewFrom) && latest?.status === 'pending') {
    const reviewEnds = reviewFrom + reviewHours * 3600_000;
    ends = ends === null ? reviewEnds : Math.max(ends, reviewEnds);
  }
  return ends !== null && ends > now ? ends : null;
}

/** Verified, or still inside the new-account grace window. */
function mayUseLive(store, user) {
  if (!config.live.requireVerification) return true;
  return store.isSelfieVerified(user.id) || graceEndsAt(store, user) !== null;
}

function publicProfile(store, user, profile) {
  return {
    id: user.id,
    firstName: profile?.first_name ?? '',
    age: (() => {
      const born = user.birth_date ? new Date(user.birth_date) : null;
      if (!born || Number.isNaN(born.getTime())) return null;
      const now = new Date();
      let age = now.getUTCFullYear() - born.getUTCFullYear();
      const m = now.getUTCMonth() - born.getUTCMonth();
      if (m < 0 || (m === 0 && now.getUTCDate() < born.getUTCDate())) age -= 1;
      return age;
    })(),
    bio: profile?.bio_short ?? '',
    photos: visiblePhotos(store, user.id, profile),
    photoVerified: store.realityBadge(user.id),
    // A different claim from `photoVerified`, and worth its own field. That
    // one is other people's opinion after meeting you; this one is somebody
    // having looked at a selfie in a pose this person could not have known in
    // advance. Neither substitutes for the other.
    selfieVerified: store.isSelfieVerified(user.id),
    // New account inside its grace window: using the app, not yet checked.
    pendingVerification: graceEndsAt(store, user) !== null,
    // 'live' (automatic face check) or 'manual' (a human looked), or null.
    verifiedBy: store.verificationMethod(user.id),
  };
}

function privateProfile(store, user, profile) {
  return {
    ...publicProfile(store, user, profile),
    // Your own profile shows every photo, with what the face check said.
    photos: JSON.parse(profile?.photos ?? '[]'),
    photoChecks: store.photoChecks(user.id),
    phone: user.phone,
    gender: user.gender,
    interestedIn: user.interested_in,
    birthDate: user.birth_date,
    termsAcceptedAt: user.terms_accepted_at,
    verificationGraceEndsAt: (() => {
      const ends = graceEndsAt(store, user);
      return ends === null ? null : new Date(ends).toISOString();
    })(),
  };
}

export function createApp({
  wallet,
  database = ':memory:',
  presence,
  photos,
  selfies,
  site,
  face,
  sealer,
  geocoder,
  mailer,
} = {}) {
  const db = openDatabase(database);
  const store = new Store(db);
  const live = presence ?? new PresenceStore();
  const media = photos ?? new PhotoStore();
  // A store of its own, unreachable from `GET /media/:key`. See
  // `config.verification.directory` for why that separation is the point.
  const selfieStore = selfies ?? new PhotoStore(config.verification.directory);
  const challenges = new ChallengeStore({
    ttlSeconds: config.verification.challengeTtlSeconds,
  });
  const web = site ?? new StaticSite(config.siteDirectory);
  const faces = face ?? new FaceClient();
  const mailSettings = new MailSettings(config.mailSettingsFile);
  const mail = mailer ?? new Mailer(mailSettings);

  /** Someone is waiting on a human. Tell the human. */
  const notifyReviewer = (userId, { method, reason }) => {
    const name = store.findProfile(userId)?.first_name || '(ללא שם)';
    const hours = config.live.verificationGraceHours;
    mail.notify({
      subject: `AppDate · אימות פנים ממתין לאישור — ${name}`,
      text: [
        `${name} עבר/ה לבדיקה ידנית.`,
        method === 'live'
          ? `בדיקת הפנים האוטומטית הייתה גבולית${reason ? ` (${reason})` : ''}.`
          : 'נשלח סלפי בתנוחה לבדיקה ידנית.',
        '',
        `בינתיים האפליקציה פתוחה לו/לה ל-${hours} שעות.`,
        `לאישור או דחייה: ${config.publicUrl}/admin`,
      ].join('\n'),
    });
  };
  const templates =
    sealer ??
    new TemplateSealer({
      keyFile:
        config.face.keyFile ||
        (database === ':memory:' ? '' : join(dirname(database), '.face-key')),
    });
  const liveChallenges = new LiveChallengeStore();
  const cards = new CardStore(db);
  const walletSigner =
    wallet ??
    new WalletSigner({
      issuerId: config.wallet.issuerId,
      serviceAccountFile: config.wallet.serviceAccountFile,
      publicUrl: config.publicUrl,
    });
  // Per giver: a card per tap is fine, a script minting thousands is not.
  const cardIssue = new RateLimiter({ limit: 120, windowMs: 3600_000 });
  // Per address, for the public card page and its photo.
  const cardViews = new RateLimiter({ limit: 120, windowMs: 3600_000 });

  const faceUnavailable = () => new HttpError(503, 'face_service_unavailable');

  /** The person's verified face, or null. */
  const templateFor = (userId) => {
    const row = store.findFaceTemplate(userId);
    if (!row || row.model !== config.face.model) return null;
    return templates.open(row.embedding);
  };

  /**
   * Re-checks a person's photos against a template that has just appeared.
   *
   * Photos uploaded before verification were saved as `unverified` (or never
   * checked at all); now there is a face to compare them with. Ones that do
   * not match are hidden, not deleted — the owner sees why and decides.
   */
  const recheckPhotos = async (userId) => {
    const template = templateFor(userId);
    if (!template) return;
    const photos = JSON.parse(store.findProfile(userId)?.photos ?? '[]');
    const checks = store.photoChecks(userId);
    for (const key of photos) {
      const current = checks[key];
      if (current === 'ok' || current === 'review') continue;
      const file = media.open(key);
      if (!file) continue;
      try {
        const verdict = judgeProfilePhoto(await faces.analyze(file.body), template);
        const status =
          verdict.result === 'ok' ? 'ok' : verdict.result === 'review' ? 'review' : 'rejected';
        store.setPhotoCheck(userId, key, status, verdict.score);
      } catch {
        return; // face-svc down: leave the rest for the next attempt.
      }
    }
  };
  const recheckLater = (userId) => {
    recheckPhotos(userId).catch(() => {});
  };
  const router = createRouter();

  const requireUser = (req) => {
    const header = req.headers.authorization ?? '';
    const token = header.startsWith('Bearer ') ? header.slice(7) : null;
    const userId = verifyAccessToken(token);
    if (!userId) throw unauthorized();
    const user = store.findUser(userId);
    if (!user) throw unauthorized('account_gone');
    // Suspended by the operator: every device is out until it is lifted.
    if (user.suspended_at) throw unauthorized('account_suspended');
    store.touchLastSeen(user.id);
    return user;
  };

  const hoursAgo = (n) => new Date(Date.now() - n * 3600_000).toISOString();

  /**
   * Tonight's UP allowance at the place the user is in, or null when there is
   * no limit (area mode, not live, or the limit is switched off).
   */
  const tonight = () =>
    nightKey(Date.now(), {
      timeZone: config.likes.nightTimeZone,
      resetHour: config.likes.nightResetHour,
    });
  const upQuota = (userId) => {
    const limit = config.likes.perVenueNight;
    const venue = live.activeSession(userId)?.venue;
    if (!venue || !(limit > 0)) return null;
    const used = Math.min(limit, store.countVenueUps(userId, venue, tonight()));
    return { venue, limit, used, remaining: limit - used };
  };

  // -- auth ----------------------------------------------------------------

  router.post('/auth/request-otp', async (req) => {
    const body = await readJsonBody(req);
    const phone = normalisePhone(body.phone);
    if (!phone) throw badRequest('invalid_phone');

    const recent = store.countRecentOtpRequests(phone, hoursAgo(1));
    if (recent >= config.otp.maxPerNumberPerHour) {
      // Without this an attacker bills the project for unlimited SMS.
      throw tooManyRequests('otp_rate_limited', 'too many codes requested');
    }

    const code = generateOtp();
    const expiresAt = new Date(Date.now() + config.otp.ttlSeconds * 1000).toISOString();
    store.recordOtpRequest(phone, hashSecret(code), expiresAt);

    if (revealsOtp()) {
      console.log(`[otp] ${phone} -> ${code}`);
    }
    return {
      status: 200,
      body: { sent: true, ...(revealsOtp() ? { devCode: code } : {}) },
    };
  });

  router.post('/auth/verify-otp', async (req) => {
    const body = await readJsonBody(req);
    const phone = normalisePhone(body.phone);
    const code = str(body.code, 10);
    if (!phone || !code) throw badRequest('invalid_request');

    const record = store.findOtp(phone);
    if (!record) throw badRequest('otp_not_requested');
    if (new Date(record.expires_at).getTime() <= Date.now()) {
      store.clearOtp(phone);
      throw badRequest('otp_expired');
    }
    if (record.attempts >= config.otp.maxAttempts) {
      store.clearOtp(phone);
      throw tooManyRequests('otp_attempts_exhausted');
    }
    if (!safeEqual(hashSecret(code), record.code_hash)) {
      store.bumpOtpAttempts(phone);
      throw badRequest('otp_incorrect');
    }

    store.clearOtp(phone);
    if (store.findUserByPhone(phone)?.suspended_at) throw forbidden('account_suspended');
    const user = store.findUserByPhone(phone) ?? store.createUser(phone);
    if (body.acceptedTerms === true) store.acceptTerms(user.id);

    return {
      status: 200,
      body: {
        accessToken: issueAccessToken(user.id),
        refreshToken: store.issueRefreshToken(user.id),
        profileComplete: Boolean(user.birth_date && store.findProfile(user.id)?.first_name),
      },
    };
  });

  router.post('/auth/refresh', async (req) => {
    const body = await readJsonBody(req);
    const userId = store.consumeRefreshToken(str(body.refreshToken, 200));
    if (!userId || !store.findUser(userId)) throw unauthorized('refresh_invalid');
    if (store.findUser(userId).suspended_at) throw unauthorized('account_suspended');
    return {
      status: 200,
      body: {
        accessToken: issueAccessToken(userId),
        refreshToken: store.issueRefreshToken(userId),
      },
    };
  });

  // -- me ------------------------------------------------------------------

  router.get('/me/profile', async (req) => {
    const user = requireUser(req);
    return { status: 200, body: privateProfile(store, user, store.findProfile(user.id)) };
  });

  router.put('/me/profile', async (req) => {
    const user = requireUser(req);
    const body = await readJsonBody(req);

    const firstName = str(body.firstName, 40);
    if (!firstName) throw badRequest('first_name_required');

    const birthDate = str(body.birthDate, 32);
    if (!isOfAge(birthDate)) {
      // 18+ is enforced here, with the server's clock. A device flag is not
      // evidence, and both stores treat an unenforced claim as a rejection.
      throw forbidden('under_minimum_age');
    }

    const gender = GENDERS.includes(body.gender) ? body.gender : null;
    const interestedIn = INTERESTS.includes(body.interestedIn) ? body.interestedIn : null;
    if (!gender || !interestedIn) throw badRequest('gender_and_preference_required');

    const saved = store.saveProfile(user.id, {
      firstName,
      bioShort: str(body.bio, 120),
      birthDate,
      gender,
      interestedIn,
    });
    return { status: 200, body: privateProfile(store, saved.user, saved.profile) };
  });

  /**
   * Uploads one photo. The body is the image itself, not a JSON envelope or a
   * multipart form: the app has exactly one file to send, and base64 in JSON
   * would cost a third more bytes over a phone connection for nothing.
   *
   * The declared content type is ignored. `PhotoStore` reads the magic bytes
   * and stores the file under the extension those bytes justify, so an
   * executable renamed to `.jpg` is refused here rather than served later.
   */
  router.post('/media/photo', async (req) => {
    const user = requireUser(req);
    const existing = JSON.parse(store.findProfile(user.id)?.photos ?? '[]');
    if (existing.length >= config.maxPhotos) throw badRequest('photo_limit_reached');

    const body = await readBinaryBody(req);
    if (body.length === 0) throw badRequest('empty_body');
    if (!sniffImage(body)) throw badRequest('not_an_image');

    // The face check runs before anything is written. A photo that is not
    // the verified person never touches the disk.
    // No verified face yet: nothing to compare with, so no check is recorded
    // and the photo is treated like any unchecked one. Verifying later runs
    // the comparison over everything already uploaded (see recheckPhotos).
    const template = templateFor(user.id);
    let faceMatch = null;
    let score = null;
    if (template) {
      let verdict;
      try {
        verdict = judgeProfilePhoto(await faces.analyze(body), template);
      } catch (error) {
        if (error instanceof FaceServiceUnavailable) throw faceUnavailable();
        throw error;
      }
      if (verdict.result === 'no_face') throw badRequest('photo_no_face');
      if (verdict.result === 'mismatch') throw badRequest('photo_face_mismatch');
      faceMatch = verdict.result;
      score = verdict.score;
    }

    const saved = media.save(body);
    const result = store.addPhoto(user.id, saved.key);
    if (!result.added) {
      // Losing the race for the last slot should not leave an orphan on disk.
      media.remove(saved.key);
      throw badRequest('photo_limit_reached');
    }
    if (faceMatch) store.setPhotoCheck(user.id, saved.key, faceMatch, score);
    return {
      status: 200,
      body: { key: saved.key, photos: result.photos, faceMatch },
    };
  });

  /** Makes one photo the main one — first everywhere it is shown. */
  router.put('/me/photos/primary', async (req) => {
    const user = requireUser(req);
    const body = await readJsonBody(req);
    const key = str(body.key, 64);
    if (store.photoChecks(user.id)[key] === 'rejected') {
      throw badRequest('photo_not_approved');
    }
    const result = store.setPrimaryPhoto(user.id, key);
    if (!result.updated) throw notFound('photo_not_found');
    return { status: 200, body: { photos: result.photos } };
  });

  /**
   * Serves one photo, to a signed-in caller only.
   *
   * Authentication rather than an unguessable URL: a link that works for
   * anyone who has it is a link that works forever once it is forwarded, and
   * these are photographs of real people. The next step, when the app has more
   * than a handful of users, is to decide per request whether *this* caller is
   * allowed to see *this* person — the same question `/nearby/resolve` already
   * answers — and it goes here.
   */
  router.get('/media/:key', async (req, params) => {
    requireUser(req);
    const file = media.open(params.key);
    if (!file) throw notFound('photo_not_found');
    if (etagMatches(req.headers['if-none-match'], file.etag)) {
      return {
        binary: {
          status: 304,
          body: Buffer.alloc(0),
          mime: file.mime,
          etag: file.etag,
        },
      };
    }
    return { binary: { status: 200, ...file } };
  });

  router.delete('/media/:key', async (req, params) => {
    const user = requireUser(req);
    const result = store.removePhoto(user.id, params.key);
    if (!result.removed) throw notFound('photo_not_found');
    media.remove(params.key);
    store.removePhotoCheck(params.key);
    return { status: 200, body: { photos: result.photos } };
  });

  /** What the operator decided about you since you last looked. */
  router.get('/me/notices', async (req) => {
    const user = requireUser(req);
    return {
      status: 200,
      body: {
        notices: store.unseenNotices(user.id).map((n) => ({
          id: n.id,
          kind: n.kind,
          createdAt: n.created_at,
        })),
      },
    };
  });

  router.post('/me/notices/:id/seen', async (req, params) => {
    const user = requireUser(req);
    store.markNoticeSeen(user.id, params.id);
    return { status: 200, body: { seen: true } };
  });

  router.delete('/me', async (req) => {
    const user = requireUser(req);
    live.stopLive(user.id);
    // The photos go before the row that names them, or nothing is left to say
    // which files on disk belonged to this person.
    for (const key of JSON.parse(store.findProfile(user.id)?.photos ?? '[]')) {
      media.remove(key);
    }
    store.deleteUser(user.id);
    return { status: 200, body: { deleted: true } };
  });

  // -- live ----------------------------------------------------------------

  /**
   * Going Live, in one of three ways.
   *
   * - **At a venue** (`venue` + location): the code came off a QR on the wall,
   *   and the phone has to be inside that place's radius. One hour, then scan
   *   again. An unregistered code is refused — a code anyone can type from
   *   home is not a room.
   * - **In the area** (location only): everyone else in area mode within
   *   `config.area.radiusM`.
   * - **Radio only** (neither): BLE tokens, for the native app.
   *
   * The location is used for the check and then dropped; an area session keeps
   * its last position in memory, for its own lifetime, and never sends it.
   */
  router.post('/live/start', async (req) => {
    const user = requireUser(req);
    if (!isOfAge(user.birth_date)) throw forbidden('profile_incomplete');
    if (!mayUseLive(store, user)) {
      throw forbidden('verification_required');
    }
    const body = await readJsonBody(req);
    const position = readPosition(body, config.venues.maxAcceptedAccuracyM);
    const options = { intent: body.intent, note: body.note };
    let seconds = Number(body.durationSeconds) || 3600;
    let venueRow = null;

    if (body.venue !== undefined && body.venue !== null && body.venue !== '') {
      const code = normaliseVenue(String(body.venue));
      venueRow = code ? store.findVenue(code) : null;
      if (!venueRow || !venueRow.active) throw notFound('venue_unknown');
      if (!position) throw badRequest('location_required');
      if (!insideVenue(position, venueRow, config.venues.maxAccuracyCreditM)) {
        // How far, rounded — so the person (and whoever set the place up)
        // can tell "the next street" from "the venue pin is in another town".
        // A distance to a public place, not a location.
        const error = forbidden('too_far');
        error.message = String(Math.round(distanceM(position, venueRow) / 10) * 10);
        error.details = {
          distanceM: Math.round(distanceM(position, venueRow) / 10) * 10,
          accuracyM: Math.round(position.accuracy),
          radiusM: venueRow.radius_m,
        };
        throw error;
      }
      options.venue = venueRow.code;
      options.venueName = venueRow.name;
      seconds = config.venues.sessionSeconds;
      options.maxSeconds = config.venues.sessionSeconds;
    } else if (body.lat !== undefined || body.lng !== undefined || body.mode === 'area') {
      if (!position) throw badRequest('location_required');
      options.position = position;
    }

    const { session, tokens } = live.startLive(user.id, seconds, options);
    return {
      status: 200,
      body: {
        sessionId: session.id,
        expiresAt: new Date(session.expiresAt).toISOString(),
        // Echoed back normalised so the client can show the key it actually
        // joined rather than the characters the user typed. The same goes for
        // the intent and the note: an unknown intent silently becomes "meet",
        // and the phone has to be told which one it got.
        venue: session.venue,
        venueName: session.venueName,
        mode: session.venue ? 'venue' : session.position ? 'area' : 'radio',
        intent: session.intent,
        note: session.note,
        tokens,
      },
    };
  });

  /** The name of a registered place, for the screen that asks to join it. */
  router.get('/venues/:code', async (req, params) => {
    requireUser(req);
    const code = normaliseVenue(params.code);
    const venue = code ? store.findVenue(code) : null;
    if (!venue || !venue.active) throw notFound('venue_unknown');
    return {
      status: 200,
      body: {
        code: venue.code,
        name: venue.name,
        // A media key: the app fetches it like any photo. Null = no logo.
        logo: venue.logo_key ?? null,
        sessionMinutes: config.venues.sessionSeconds / 60,
      },
    };
  });

  router.post('/live/refresh', async (req) => {
    const user = requireUser(req);
    const session = live.activeSession(user.id);
    if (!session) throw badRequest('not_live');
    return {
      status: 200,
      body: {
        sessionId: session.id,
        expiresAt: new Date(session.expiresAt).toISOString(),
        venue: session.venue,
        tokens: live.mintTokens(user.id),
      },
    };
  });

  router.post('/live/stop', async (req) => {
    const user = requireUser(req);
    live.stopLive(user.id);
    return { status: 200, body: { live: false } };
  });

  /**
   * The privacy boundary of the whole product.
   *
   * Observed BLE tokens go in; profiles the caller is allowed to see come out.
   * Everything is decided here — token validity, both live sessions, blocks in
   * either direction, mutual preference. Nothing is filtered on the client,
   * because a client filter is a client that received the data.
   *
   * People found through the venue key join the same list through the same
   * gate. Which of the two channels surfaced a person is decided here and
   * never leaves: the response carries profiles, not provenance, so the app
   * has nothing to render a "found by radio" badge from even if someone later
   * wanted one.
   */
  router.post('/nearby/resolve', async (req) => {
    const user = requireUser(req);
    const body = await readJsonBody(req);
    const tokens = Array.isArray(body.tokens) ? body.tokens.slice(0, 100) : [];

    const session = live.activeSession(user.id);
    if (!session) throw forbidden('not_live');
    // Area mode follows the phone. A fix that is missing or too vague changes
    // nothing — the last good one stands.
    const position = readPosition(body, config.venues.maxAcceptedAccuracyM);
    if (position) live.updatePosition(user.id, position);

    const profile = store.findProfile(user.id);
    const seen = new Set([user.id]);
    const people = [];
    // While you are in a chat the room stays on screen (Avi, 13.12.2026) —
    // it used to empty for both people. Sending UPs is what stays locked
    // (`in_a_date` / `person_unavailable` in POST /likes).
    const hold = roomHold(user.id);

    /** One gate, whichever channel found them. */
    const admit = (otherId) => {
      if (!otherId || seen.has(otherId)) return;
      seen.add(otherId);

      const other = store.findUser(otherId);
      if (!other) return;
      // In a chat with someone else: still shown, tagged.
      const theirHold = roomHold(otherId);
      const inChat = theirHold !== null && theirHold.partnerId !== user.id;
      if (store.isBlockedEitherWay(user.id, otherId)) return;
      // Hidden for this visit. Back next time.
      if (live.hasHidden(user.id, otherId)) return;

      const otherSession = live.activeSession(otherId);
      if (!otherSession) return;
      // Same reason for being here, or you do not see each other at all.
      if (!intentsMeet(otherSession.intent, session.intent)) return;
      // Gender preference gates dating and nothing else. Applying it to a
      // five-a-side game or a professional meetup made half of every room
      // invisible for a reason nobody could have explained to the people in
      // it — which is why this app read as a dating app even when it was not
      // being used as one.
      if (preferencesGateDiscovery(session.intent) && !mutuallyCompatible(user, other)) {
        return;
      }

      people.push({
        ...publicProfile(store, other, store.findProfile(otherId)),
        // What they are doing right now, in their words. Dies with their
        // session, which is the only reason it can be this specific.
        note: otherSession.note,
        // Two facts about *this pair*, and the only two the caller is party to.
        //
        // `sentYouUp` is the whole point of an UP: without it the person who
        // received one has no way to know, and the feature is a button that
        // does nothing anybody can observe. It is not a leak of the sender's
        // intent — telling the recipient is what sending means. What stays
        // hidden is the other direction, which is why `/likes` still answers a
        // sender with nothing about the person they sent to.
        //
        // `youSentUp` is the caller's own action reflected back, so the "UP
        // sent" state survives a reload instead of living in the app's memory
        // until the page is refreshed.
        sentYouUp: store.hasLiked(otherId, user.id),
        youSentUp: store.hasLiked(user.id, otherId),
        // Busy with someone else right now: shown, not available.
        inChat,
      });
    };

    for (const raw of tokens) {
      if (typeof raw !== 'string') continue;
      admit(live.resolveToken(raw));
    }
    const peers = [...live.venuePeers(user.id), ...live.areaPeers(user.id)];
    for (const peerId of peers) {
      admit(peerId);
    }

    return {
      status: 200,
      body: {
        people,
        // A coarse count so the home screen can say "3 people nearby" without
        // any of them being identifiable.
        liveNearbyCount: people.length,
        // The room this session actually joined, and how many other people are
        // live in it. Not a nicety: without them "nobody is here" is
        // indistinguishable from "you never joined the room" and from "you are
        // both here but your preferences rule each other out", and a person
        // holding a phone cannot tell those apart by staring at an empty list.
        // A count carries no identity — a venue key is a label two people
        // already agreed on, and everyone counted here typed it themselves.
        room: session.venue,
        roomName: session.venueName,
        mode: session.venue ? 'venue' : session.position ? 'area' : 'radio',
        expiresAt: new Date(session.expiresAt).toISOString(),
        roomPeers: peers.length,
        // How many UPs are left here tonight. Null = no limit (area mode).
        upQuota: upQuota(user.id),
        // The match holding this room closed, if any — the app shows its chat
        // instead of the faces.
        inDate: hold
          ? {
              matchId: hold.match.id,
              personId: hold.partnerId,
              phase: hold.state.phase,
              firstName: store.findProfile(hold.partnerId)?.first_name ?? '',
            }
          : null,
        // Echoed so a phone that reconnected mid-session knows which room it
        // is actually in — the answer to "why is this list empty" is usually
        // one of these two fields.
        intent: session.intent,
        self: { firstName: profile?.first_name ?? '' },
      },
    };
  });

  /**
   * Rooms that already have people in them.
   *
   * Typing a code is a fine way to join a room somebody told you about and a
   * useless way to find one: a person standing in a bar has nothing to type.
   * This is the other half — the rooms that exist right now, for the intent
   * you are about to go Live with.
   *
   * Signing in is required, and the response holds counts only. A room key is
   * a label people agreed on rather than a secret, but listing one that holds
   * a single person would turn that label into a way to locate them, so those
   * are not listed at all.
   */
  router.get('/rooms', async (req, _params, url) => {
    requireUser(req);
    const intent = normaliseIntent(url.searchParams.get('intent'));
    return { status: 200, body: { intent, rooms: live.rooms(intent) } };
  });

  // -- likes and matches ---------------------------------------------------

  router.post('/likes/:userId', async (req, params) => {
    const user = requireUser(req);
    const targetId = params.userId;
    if (targetId === user.id) throw badRequest('cannot_like_self');

    const target = store.findUser(targetId);
    if (!target) throw notFound('user_not_found');
    if (store.isBlockedEitherWay(user.id, targetId)) throw forbidden('blocked');
    // Same gate as Live: no face check, no UP. Otherwise an UP from a link or
    // an old screen is a way around the verification everyone else did.
    if (!mayUseLive(store, user)) throw forbidden('verification_required');
    // One match at a time.
    const myHold = roomHold(user.id);
    if (myHold && myHold.partnerId !== targetId) throw forbidden('in_a_date');
    const theirHold = roomHold(targetId);
    if (theirHold && theirHold.partnerId !== user.id) throw forbidden('person_unavailable');

    if (store.countRecentLikes(user.id, hoursAgo(1)) >= config.likes.maxPerHour) {
      throw tooManyRequests('like_rate_limited');
    }

    // Four per place per night. Answering an UP you received is free, and so
    // is pressing again on someone you already sent one to.
    const quota = upQuota(user.id);
    const night = tonight();
    let spent = false;
    if (
      quota &&
      !store.hasLiked(user.id, targetId) &&
      !store.hasLiked(targetId, user.id)
    ) {
      if (!store.trySpendVenueUp(user.id, targetId, quota.venue, night, quota.limit)) {
        throw tooManyRequests('venue_up_limit');
      }
      spent = true;
    }

    let result;
    try {
      result = store.sendLike(user.id, targetId);
    } catch (error) {
      if (spent) store.refundVenueUp(user.id, targetId, quota.venue, night);
      throw error;
    }
    if (result.outcome === 'recorded' && live.isLive(targetId)) {
      // Someone in the same room just sent you an UP. Worth a buzz: they are
      // here, now, and the whole point is that you can look up.
      notifyIncomingUp(store, { recipientId: targetId });
    }
    if (result.match) {
      // Only the other person is told. The sender is looking at the match
      // screen this call just produced.
      notifyMatch(store, {
        recipientId: targetId,
        otherName: store.findProfile(user.id)?.first_name ?? '',
        matchId: result.match.id,
      });
    }
    return {
      status: 200,
      body: {
        outcome: result.outcome,
        // Only ever populated on mutuality. A one-way UP tells the sender
        // nothing about the other side, which is the entire point.
        match: result.match
          ? { id: result.match.id, personId: targetId, matchedAt: result.match.matched_at }
          : null,
        upQuota: upQuota(user.id),
      },
    };
  });

  router.delete('/likes/:userId', async (req, params) => {
    const user = requireUser(req);
    if (store.findMatchByPair(user.id, params.userId)?.status === 'active') {
      throw badRequest('already_matched');
    }
    store.removeLike(user.id, params.userId);
    return { status: 200, body: { removed: true } };
  });

  // -- business cards ------------------------------------------------------

  /** The giver's main photo, if other people are allowed to see it. */
  const cardPhotoKey = (userId) => {
    const profile = store.findProfile(userId);
    const key = profile?.photo_primary;
    if (!key) return null;
    return visiblePhotos(store, userId, profile).includes(key) ? key : null;
  };

  const cardOwner = (card) => {
    const owner = store.findUser(card.user_id);
    if (!owner || owner.status !== 'active') return null;
    return owner;
  };

  const viewAllowed = (req) => {
    if (!cardViews.take(clientIp(req))) throw tooManyRequests('card_rate_limited');
  };

  /**
   * A fresh card to hand over: by NFC, or as a QR on the screen. Every tap
   * gets its own token, so each one answers one person.
   */
  router.post('/me/card', async (req) => {
    const user = requireUser(req);
    const body = await readJsonBody(req).catch(() => ({}));
    if (!cardIssue.take(user.id)) throw tooManyRequests('card_rate_limited');
    const profile = store.findProfile(user.id);
    if (!profile?.first_name) throw forbidden('profile_incomplete');
    const kind = body?.kind === 'physical' || body?.kind === 'wallet' ? body.kind : 'share';
    const issued = cards.issue(user.id, kind);
    return {
      status: 200,
      body: {
        token: issued.token,
        kind: issued.kind,
        url: `${config.publicUrl}/c/${issued.token}`,
        expiresAt: issued.expiresAt,
        wallet: walletSigner.available,
      },
    };
  });

  /**
   * "Add to Google Wallet": a long-lived card, as a QR on a pass. One Wallet
   * card per person — making a new one retires the previous pass's QR.
   */
  router.post('/me/card/wallet', async (req) => {
    const user = requireUser(req);
    if (!walletSigner.available) throw new HttpError(503, 'wallet_unavailable');
    if (!cardIssue.take(user.id)) throw tooManyRequests('card_rate_limited');
    const profile = store.findProfile(user.id);
    if (!profile?.first_name) throw forbidden('profile_incomplete');
    cards.revokeKind(user.id, 'wallet');
    const issued = cards.issue(user.id, 'wallet');
    const cardUrl = `${config.publicUrl}/c/${issued.token}`;
    const saveUrl = walletSigner.saveUrl({
      objectSuffix: `card_${user.id}_${Date.now()}`,
      firstName: profile.first_name,
      cardUrl,
    });
    return { status: 200, body: { saveUrl, url: cardUrl } };
  });

  /** Lost the sticker, regret the Wallet pass: everything handed out stops. */
  router.delete('/me/cards', async (req) => {
    const user = requireUser(req);
    return { status: 200, body: { revoked: cards.revokeAll(user.id) } };
  });

  /** What the card shows, for the app's own "someone gave you a card" screen. */
  router.get('/cards/:token', async (req, params) => {
    viewAllowed(req);
    const { card, problem } = cards.resolve(params.token);
    if (problem) throw new HttpError(410, problem);
    const owner = cardOwner(card);
    if (!owner) throw new HttpError(410, 'card_unknown');
    return {
      status: 200,
      body: {
        firstName: store.findProfile(owner.id)?.first_name ?? '',
        photo: cardPhotoKey(owner.id) !== null,
        verified: store.isSelfieVerified(owner.id),
        kind: card.kind,
      },
    };
  });

  /**
   * Her answer. The card was his UP; this is hers — so this is a match, not a
   * one-way like, and the chat opens for both.
   */
  router.post('/cards/:token/up', async (req, params) => {
    const user = requireUser(req);
    const { card, problem } = cards.resolve(params.token, { forUser: user.id });
    if (problem) throw new HttpError(410, problem);
    const owner = cardOwner(card);
    if (!owner) throw new HttpError(410, 'card_unknown');
    if (owner.id === user.id) throw badRequest('cannot_like_self');
    if (!isOfAge(user.birth_date)) throw forbidden('profile_incomplete');
    if (!mayUseLive(store, user)) {
      throw forbidden('verification_required');
    }
    if (store.isBlockedEitherWay(user.id, owner.id)) throw forbidden('blocked');
    if (store.countRecentLikes(user.id, hoursAgo(1)) >= config.likes.maxPerHour) {
      throw tooManyRequests('like_rate_limited');
    }
    if (!cards.claim(card, user.id)) throw new HttpError(410, 'card_used');

    store.sendLike(owner.id, user.id);
    const result = store.sendLike(user.id, owner.id);
    const match = result.match;
    if (match) {
      notifyMatch(store, {
        recipientId: owner.id,
        otherName: store.findProfile(user.id)?.first_name ?? '',
        matchId: match.id,
      });
    }
    return {
      status: 200,
      body: {
        match: match
          ? { id: match.id, personId: owner.id, matchedAt: match.matched_at }
          : null,
        person: publicProfile(store, owner, store.findProfile(owner.id)),
      },
    };
  });

  /** The card page itself. Public: the person reading it has no account yet. */
  router.get('/c/:token', async (req, params) => {
    viewAllowed(req);
    const { card, problem } = cards.resolve(params.token);
    const owner = card ? cardOwner(card) : null;
    const html = owner
      ? cardPage({
          token: params.token,
          firstName: store.findProfile(owner.id)?.first_name ?? '',
          hasPhoto: cardPhotoKey(owner.id) !== null,
          verified: store.isSelfieVerified(owner.id),
        })
      : cardGonePage(problem ?? 'card_unknown');
    return {
      page: {
        status: owner ? 200 : 410,
        body: html,
        type: 'text/html; charset=utf-8',
        cache: 'no-store',
        private: true,
      },
    };
  });

  /**
   * The one photo a card shows, to anyone holding a live card. Only the main
   * photo, only while the card works: when it expires, so does the picture.
   */
  router.get('/c/:token/photo', async (req, params) => {
    viewAllowed(req);
    const { card, problem } = cards.resolve(params.token);
    if (problem) throw notFound('photo_not_found');
    const owner = cardOwner(card);
    const key = owner ? cardPhotoKey(owner.id) : null;
    const file = key ? media.open(key) : null;
    if (!file) throw notFound('photo_not_found');
    return { binary: { status: 200, ...file, cacheControl: 'private, no-store' } };
  });

  const matchFor = (user, matchId) => {
    const match = store.findMatch(matchId);
    if (!match) throw notFound('match_not_found');
    if (match.user_a !== user.id && match.user_b !== user.id) throw forbidden();
    return match;
  };

  const otherSide = (match, user) =>
    match.user_a === user.id ? match.user_b : match.user_a;

  const dateOf = (match) =>
    dateState({
      match,
      messages: store.listMessages(match.id),
      choices: store.matchChoices(match.id),
      config,
    });

  /**
   * The match that is holding [userId]'s room right now, or null.
   *
   * From the moment of a match until "not a match" (or silence past the
   * deadlines), both people are out of the room for everyone else, and
   * everyone else is out of it for them. Newest first, so a fresh match wins
   * over an old one that has not timed out yet.
   */
  const roomHold = (userId) => {
    const since = new Date(Date.now() - config.date.lockHours * 3600_000).toISOString();
    for (const match of store.recentActiveMatches(userId, since)) {
      const state = dateOf(match);
      if (state.holdsRoom) {
        const partnerId = match.user_a === userId ? match.user_b : match.user_a;
        return { match, partnerId, state };
      }
    }
    return null;
  };

  /** The `date` block a phone renders under a chat. */
  const dateView = (match, user) => {
    const state = dateOf(match);
    const choices = store.matchChoices(match.id);
    const partnerId = otherSide(match, user);
    return {
      phase: state.phase,
      holdsRoom: state.holdsRoom,
      canWrite: state.canWrite,
      chatStartedAt: state.replyAt === null ? null : new Date(state.replyAt).toISOString(),
      chatEndsAt: state.chatEndsAt === null ? null : new Date(state.chatEndsAt).toISOString(),
      decideBy: state.decideBy === null ? null : new Date(state.decideBy).toISOString(),
      myChoice: choices[user.id] ?? null,
      // Whether they have chosen, never what — until both have.
      theyChose: choices[partnerId] !== undefined,
      outcome: state.outcome,
      // Only when both asked for the phone.
      theirPhone: state.outcome === 'phone' ? store.findUser(partnerId)?.phone ?? null : null,
    };
  };

  router.get('/matches', async (req) => {
    const user = requireUser(req);
    const matches = store.listMatches(user.id).map((match) => {
      const otherId = otherSide(match, user);
      const other = store.findUser(otherId);
      const messages = store.listMessages(match.id);
      return {
        id: match.id,
        matchedAt: match.matched_at,
        person: other
          ? publicProfile(store, other, store.findProfile(otherId))
          : null,
        lastMessage: messages.at(-1)?.body ?? null,
        messageCount: messages.length,
        realityAnswered: store.hasRealityAnswer(match.id, user.id),
        date: dateView(match, user),
      };
    });
    return { status: 200, body: { matches } };
  });

  router.post('/matches/:id/unmatch', async (req, params) => {
    const user = requireUser(req);
    const match = matchFor(user, params.id);
    store.unmatch(match.id);
    return { status: 200, body: { unmatched: true } };
  });

  router.get('/matches/:id/messages', async (req, params) => {
    const user = requireUser(req);
    const match = matchFor(user, params.id);
    const messages = store.listMessages(match.id).map((m) => ({
      id: m.id,
      body: m.body,
      mine: m.sender_id === user.id,
      sentAt: m.created_at,
    }));
    return { status: 200, body: { messages } };
  });

  router.post('/matches/:id/messages', async (req, params) => {
    const user = requireUser(req);
    const match = matchFor(user, params.id);
    if (match.status !== 'active') throw forbidden('match_closed');
    const body = await readJsonBody(req);
    const text = str(body.body, config.maxMessageLength);
    if (!text) throw badRequest('empty_message');
    // Seven minutes from the first reply, then decide. The app shows the
    // countdown; this is what makes it true for a client that ignores it.
    if (!dateOf(match).canWrite) throw forbidden('chat_time_up');
    const message = store.addMessage(match.id, user.id, text);

    // Not awaited, deliberately: the message is saved, the app polls, and a
    // push service having a bad minute must never turn a successful send into
    // an error on the sender's screen.
    const recipientId = otherSide(match, user);
    notifyNewMessage(store, {
      recipientId,
      senderName: store.findProfile(user.id)?.first_name ?? '',
      body: message.body,
      matchId: match.id,
    });

    return {
      status: 201,
      body: { id: message.id, body: message.body, mine: true, sentAt: message.created_at },
    };
  });

  /**
   * After the chat: meet now, talk on the phone, or not a match.
   *
   * "No" works at any moment and ends it for both: the room opens again and
   * the two are hidden from each other for the rest of the visit. The other
   * two need the chat to have started (someone replied).
   */
  router.post('/matches/:id/decision', async (req, params) => {
    const user = requireUser(req);
    const match = matchFor(user, params.id);
    if (match.status !== 'active') throw forbidden('match_closed');
    const body = await readJsonBody(req);
    const choice = str(body.choice, 8);
    if (!DATE_CHOICES.includes(choice)) throw badRequest('invalid_choice');
    const before = dateOf(match);
    if (before.phase === 'ended') throw forbidden('match_closed');
    if (choice !== 'no' && before.replyAt === null) throw badRequest('chat_not_started');
    store.setMatchChoice(match.id, user.id, choice);
    const partnerId = otherSide(match, user);
    if (choice === 'no') {
      live.hide(user.id, partnerId);
      live.hide(partnerId, user.id);
    }
    return { status: 200, body: { date: dateView(store.findMatch(match.id), user) } };
  });

  /**
   * Reality Check.
   *
   * Three guards, all of them the point of the feature: the answer comes from
   * someone who actually matched, the conversation has to have happened, and
   * one answer per match forever. The reviewer is never stored in anything the
   * reviewed user can read.
   */
  router.post('/matches/:id/reality-feedback', async (req, params) => {
    const user = requireUser(req);
    const match = matchFor(user, params.id);
    const body = await readJsonBody(req);
    const answer = str(body.answer, 16);
    if (!REALITY_ANSWERS.includes(answer)) throw badRequest('invalid_answer');
    if (store.hasRealityAnswer(match.id, user.id)) throw badRequest('already_answered');
    if (store.countMessages(match.id) < 4) throw badRequest('conversation_too_short');

    store.addRealityAnswer(match.id, user.id, otherSide(match, user), answer);
    return { status: 200, body: { recorded: true } };
  });

  // -- safety --------------------------------------------------------------

  router.post('/users/:id/block', async (req, params) => {
    const user = requireUser(req);
    if (params.id === user.id) throw badRequest('cannot_block_self');
    if (!store.findUser(params.id)) throw notFound('user_not_found');
    store.block(user.id, params.id);
    return { status: 200, body: { blocked: true } };
  });

  /** Unblocks. What the block deleted — UPs, a match — does not come back. */
  router.delete('/users/:id/block', async (req, params) => {
    const user = requireUser(req);
    const removed = store.unblock(user.id, params.id);
    if (!removed) throw notFound('not_blocked');
    return { status: 200, body: { blocked: false } };
  });

  router.get('/me/blocks', async (req) => {
    const user = requireUser(req);
    return {
      status: 200,
      body: {
        blocked: store.listBlocked(user.id).map((row) => ({
          id: row.id,
          firstName: row.first_name ?? '',
          // Their main photo, so the list is recognisable. The photo route
          // still serves it only to a signed-in caller.
          photo: JSON.parse(row.photos ?? '[]')[0] ?? null,
          blockedAt: row.created_at,
        })),
      },
    };
  });

  /**
   * Hides someone until this visit ends.
   *
   * The next time both are live in the same place, they show up again — the
   * difference from a block, which is forever until lifted.
   */
  router.post('/users/:id/hide', async (req, params) => {
    const user = requireUser(req);
    if (params.id === user.id) throw badRequest('cannot_hide_self');
    if (!live.hide(user.id, params.id)) throw badRequest('not_live');
    return { status: 200, body: { hidden: true } };
  });

  router.post('/users/:id/report', async (req, params) => {
    const user = requireUser(req);
    if (!store.findUser(params.id)) throw notFound('user_not_found');
    const body = await readJsonBody(req);
    // Reporting deliberately does not block: a report should be cheap enough
    // that people actually file one.
    store.report(user.id, params.id, str(body.category, 40) || 'other', str(body.notes, 500));
    return { status: 200, body: { reported: true } };
  });

  // -- photo verification ---------------------------------------------------

  /**
   * Asks for a pose.
   *
   * The pose comes from here and nowhere else, seconds before the photo, which
   * is the entire security property: a person cannot prepare a picture for a
   * pose they have not been told yet. Everything downstream — the camera, the
   * review — is about raising cost, not about proof.
   */
  router.post('/me/verification/challenge', async (req) => {
    const user = requireUser(req);
    const body = await readJsonBody(req);

    if (body.mode === 'live') {
      // Biometric data is "special category" data. No template without an
      // explicit yes, and the manual route below stays open for anyone who
      // says no.
      if (!user.biometric_consent_at) throw forbidden('consent_required');
      if (
        store.countRecentLiveAttempts(user.id, hoursAgo(24)) >= config.face.attemptsPerDay
      ) {
        throw tooManyRequests('too_many_attempts');
      }
      const challenge = liveChallenges.issue(user.id);
      return {
        status: 200,
        body: {
          challengeId: challenge.id,
          mode: 'live',
          steps: challenge.steps,
          expiresAt: new Date(challenge.expiresAt).toISOString(),
        },
      };
    }

    const challenge = challenges.issue(user.id);
    const pose = findPose(challenge.pose);
    return {
      status: 200,
      body: {
        challengeId: challenge.id,
        mode: 'manual',
        pose: challenge.pose,
        // Both languages: the app decides which to show, and a pose nobody can
        // read is a pose nobody can strike.
        instructionHe: pose?.he ?? '',
        instructionEn: pose?.en ?? '',
        expiresAt: new Date(challenge.expiresAt).toISOString(),
      },
    };
  });

  router.post('/me/biometric/consent', async (req) => {
    const user = requireUser(req);
    const body = await readJsonBody(req);
    if (body.accepted !== true) throw badRequest('consent_not_given');
    store.recordBiometricConsent(user.id);
    return { status: 200, body: { consent: true } };
  });

  router.delete('/me/biometric', async (req) => {
    const user = requireUser(req);
    store.deleteBiometrics(user.id);
    return { status: 200, body: { deleted: true } };
  });

  /**
   * The live check: one frame per step, taken by the app's own camera
   * preview, judged here.
   *
   * Frames arrive as base64 in one JSON body and leave memory when this
   * request does — except the single centre frame of a borderline attempt,
   * which waits in the review directory for a human and is deleted when they
   * decide.
   */
  router.post('/me/verification/frames', async (req) => {
    const user = requireUser(req);
    const body = await readJsonBody(req, 24 * 1024 * 1024);
    const challenge = liveChallenges.take(user.id, str(body.challengeId, 64));
    if (!challenge) throw badRequest('challenge_expired');

    const frames = Array.isArray(body.frames) ? body.frames : [];
    if (frames.length !== challenge.steps.length) throw badRequest('wrong_frame_count');
    const images = frames.map((f) => Buffer.from(typeof f === 'string' ? f : '', 'base64'));
    if (images.some((img) => !sniffImage(img))) throw badRequest('not_an_image');

    const analyses = [];
    try {
      for (const img of images) analyses.push(await faces.analyze(img));
    } catch (error) {
      if (error instanceof FaceServiceUnavailable) throw faceUnavailable();
      throw error;
    }

    const verdict = judgeLiveAttempt(challenge.steps, analyses);
    if (verdict.status === 'rejected') {
      store.recordLiveVerification(user.id, { status: 'rejected', reason: verdict.reason });
      return { status: 200, body: { status: 'rejected', reason: verdict.reason } };
    }

    store.saveFaceTemplate(user.id, templates.seal(verdict.template), config.face.model);

    if (verdict.status === 'pending') {
      const saved = selfieStore.save(images[verdict.centerIndex]);
      const result = store.recordLiveVerification(user.id, {
        status: 'pending',
        reason: verdict.reason,
        score: verdict.score,
        storageKey: saved.key,
      });
      if (result.replacedKey) selfieStore.remove(result.replacedKey);
      notifyReviewer(user.id, { method: 'live', reason: verdict.reason });
      return { status: 200, body: { status: 'pending' } };
    }

    store.recordLiveVerification(user.id, { status: 'approved', score: verdict.score });
    recheckLater(user.id);
    return { status: 200, body: { status: 'approved' } };
  });

  /**
   * The selfie itself. Raw bytes, exactly like a profile photo.
   *
   * Stored in a directory the public media route cannot reach, and deleted the
   * moment somebody decides — see `Store.decideVerification`.
   */
  router.post('/me/verification/selfie', async (req, _params, url) => {
    const user = requireUser(req);
    const challengeId = url.searchParams.get('challenge') ?? '';
    const challenge = challenges.take(user.id, challengeId);
    // Expired, already used, or for a different pose than the one asked for.
    // One error for all three: telling them apart helps nobody but an attacker.
    if (!challenge) throw badRequest('challenge_expired');

    const body = await readBinaryBody(req);
    if (body.length === 0) throw badRequest('empty_body');

    const saved = selfieStore.save(body);
    const result = store.submitVerification(user.id, {
      pose: challenge.pose,
      storageKey: saved.key,
    });
    // An attempt this person has already replaced should not sit on disk
    // waiting for a review that will never come.
    if (result.replacedKey) selfieStore.remove(result.replacedKey);
    notifyReviewer(user.id, { method: 'manual' });

    return { status: 201, body: { status: 'pending' } };
  });

  router.get('/me/verification', async (req) => {
    const user = requireUser(req);
    const latest = store.latestVerification(user.id);
    const approved = store.isSelfieVerified(user.id);
    return {
      status: 200,
      body: {
        // "approved" wins over a later rejected attempt: the badge is a fact
        // about the person, and it does not come and go with a bad photograph.
        status: approved
          ? 'approved'
          : latest?.status === 'revoked'
            ? 'none'
            : (latest?.status ?? 'none'),
        submittedAt: latest?.created_at ?? null,
        reason: approved ? null : (latest?.reason ?? null),
        method: store.verificationMethod(user.id),
        consent: Boolean(user.biometric_consent_at),
        // Until when the app works without approval; null = no grace left.
        graceEndsAt: (() => {
          const ends = graceEndsAt(store, user);
          return ends === null ? null : new Date(ends).toISOString();
        })(),
        hasTemplate: Boolean(store.findFaceTemplate(user.id)),
        poses: POSES.map((pose) => pose.key),
      },
    };
  });

  // -- review (operator only) ------------------------------------------------

  /**
   * A shared key rather than an account role.
   *
   * There is exactly one operator and no admin UI to speak of, so a role
   * column, a permissions table and an audit trail would all be scaffolding
   * around a person checking photographs on a laptop. An unset key disables
   * these routes entirely — a deployment that forgot to configure one has no
   * review queue rather than an open one.
   */
  const OWNER = { id: 'owner', name: 'בעלים', owner: true };
  const requireOperator = (req, { ownerOnly = false } = {}) => {
    if (!config.adminToken) throw notFound('no_such_route');
    const offered = req.headers['x-admin-token'];
    if (typeof offered !== 'string' || !offered) throw unauthorized();
    let who = null;
    if (safeEqual(offered, config.adminToken)) {
      who = OWNER;
    } else {
      const row = store.findOperatorByKeyHash(hashSecret(offered));
      if (row) {
        store.touchOperator(row.id);
        who = { id: row.id, name: row.name, email: row.email, owner: false };
      }
    }
    if (!who) throw unauthorized();
    if (ownerOnly && !who.owner) throw forbidden('owner_only');
    // Every change is written down with a name on it. Reads are not: looking
    // is the job, and a log of every list refresh would bury the changes.
    if (req.method !== 'GET') {
      store.logAdminAction({
        operatorId: who.id,
        operator: who.name,
        method: req.method,
        path: (req.url ?? '').split('?')[0],
      });
    }
    return who;
  };

  // -- operators (owner only) --------------------------------------------------

  router.get('/admin/me', async (req) => {
    const who = requireOperator(req);
    return { status: 200, body: { name: who.name, owner: who.owner } };
  });

  const operatorJson = (o) => ({
    id: o.id,
    name: o.name,
    email: o.email,
    createdAt: o.created_at,
    lastUsedAt: o.last_used_at,
    revokedAt: o.revoked_at,
  });

  router.get('/admin/operators', async (req) => {
    requireOperator(req, { ownerOnly: true });
    return { status: 200, body: { operators: store.listOperators().map(operatorJson) } };
  });

  /** A new person with a key of their own. The key is shown once and stored hashed. */
  router.post('/admin/operators', async (req) => {
    requireOperator(req, { ownerOnly: true });
    const body = await readJsonBody(req);
    const name = str(body.name, 60);
    if (!name) throw badRequest('name_required');
    const key = `upk_${randomToken(24)}`;
    const row = store.createOperator({ name, email: str(body.email, 120), keyHash: hashSecret(key) });
    return { status: 201, body: { ...operatorJson(row), key } };
  });

  router.delete('/admin/operators/:id', async (req, params) => {
    requireOperator(req, { ownerOnly: true });
    if (!store.revokeOperator(params.id)) throw notFound('operator_unknown');
    return { status: 200, body: { revoked: true } };
  });

  router.get('/admin/log', async (req) => {
    requireOperator(req, { ownerOnly: true });
    return {
      status: 200,
      body: {
        log: store.adminLog().map((l) => ({
          operator: l.operator,
          operatorId: l.operator_id,
          method: l.method,
          path: l.path,
          targetName: l.target_name ?? null,
          at: l.at,
        })),
      },
    };
  });

  router.get('/admin/verifications', async (req) => {
    requireOperator(req);
    return {
      status: 200,
      body: {
        pending: store.pendingVerifications().map((row) => ({
          id: row.id,
          pose: row.pose,
          method: row.method,
          score: row.score,
          reason: row.reason,
          instruction:
            row.method === 'live'
              ? 'בדיקת פנים חיה — גבולית'
              : (findPose(row.pose)?.he ?? row.pose),
          firstName: row.first_name ?? '',
          // The profile photos, to compare the face against. This is the whole
          // job: is the person in the selfie the person in the profile.
          photos: JSON.parse(row.photos ?? '[]'),
          selfie: row.storage_key,
          createdAt: row.created_at,
        })),
      },
    };
  });

  /** The selfie, for the review screen only. Never reachable via `/media`. */
  router.get('/admin/verifications/:key/photo', async (req, params) => {
    requireOperator(req);
    const file = selfieStore.open(params.key);
    if (!file) throw notFound('photo_not_found');
    return { binary: { status: 200, ...file } };
  });

  router.post('/admin/verifications/:id/decide', async (req, params) => {
    requireOperator(req);
    const body = await readJsonBody(req);
    const status = body.approve === true ? 'approved' : 'rejected';
    const row = store.findVerification(params.id);
    const decided = store.decideVerification(params.id, status);
    if (!decided) throw notFound('verification_not_found');
    if (row?.method === 'live') {
      // A rejected borderline attempt leaves no face behind; an approved one
      // turns on photo checks for everything already uploaded.
      if (status === 'rejected') store.deleteBiometrics(decided.userId);
      else recheckLater(decided.userId);
    }
    // The photograph has done its job. Keeping a library of face photographs
    // taken on demand is a liability that grows every day and protects nobody.
    if (decided.key) selfieStore.remove(decided.key);
    // They have been waiting for this; tell the phone, not just the next poll.
    notifyVerificationDecided(store, { recipientId: decided.userId, approved: status === 'approved' });
    return { status: 200, body: { status } };
  });

  // -- operator email ----------------------------------------------------------

  router.get('/admin/mail', async (req) => {
    requireOperator(req, { ownerOnly: true });
    return { status: 200, body: mailSettings.describe() };
  });

  router.post('/admin/mail', async (req) => {
    requireOperator(req, { ownerOnly: true });
    const body = await readJsonBody(req);
    const next = {
      host: str(body.host, 200),
      port: Number(body.port) || undefined,
      user: str(body.user, 200),
      pass: str(body.pass, 200),
      to: str(body.to, 200),
    };
    for (const k of ['user', 'to']) {
      if (next[k] && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(next[k])) throw badRequest(`bad_${k}`);
    }
    mailSettings.write(next);
    return { status: 200, body: mailSettings.describe() };
  });

  router.post('/admin/mail/test', async (req) => {
    requireOperator(req, { ownerOnly: true });
    if (!mail.configured) throw badRequest('mail_not_configured');
    try {
      await mail.deliver({
        subject: 'AppDate · בדיקת מייל',
        text: 'אם הגיע אליך המייל הזה, התראות על אימות פנים יגיעו לכאן.',
      });
    } catch (error) {
      return { status: 502, body: { error: 'mail_failed', detail: error.message } };
    }
    return { status: 200, body: { sent: true } };
  });

  router.get('/admin/photo-reviews', async (req) => {
    requireOperator(req);
    return {
      status: 200,
      body: {
        pending: store.pendingPhotoReviews().map((row) => ({
          key: row.storage_key,
          userId: row.user_id,
          firstName: row.first_name ?? '',
          score: row.score,
          checkedAt: row.checked_at,
        })),
      },
    };
  });

  router.get('/admin/photos/:key', async (req, params) => {
    requireOperator(req);
    const file = media.open(params.key);
    if (!file) throw notFound('photo_not_found');
    return { binary: { status: 200, ...file } };
  });

  router.post('/admin/photo-reviews/:key/decide', async (req, params) => {
    requireOperator(req);
    const body = await readJsonBody(req);
    const check = store.findPhotoCheck(params.key);
    if (!check || check.face_match !== 'review') throw notFound('review_not_found');
    store.setPhotoCheck(check.user_id, params.key, body.approve === true ? 'ok' : 'rejected', check.score);
    return { status: 200, body: { status: body.approve === true ? 'ok' : 'rejected' } };
  });

  // -- users (operator) --------------------------------------------------------

  const ageOf = (birth) => {
    const born = birth ? new Date(birth) : null;
    if (!born || Number.isNaN(born.getTime())) return null;
    const now = new Date();
    let age = now.getUTCFullYear() - born.getUTCFullYear();
    const m = now.getUTCMonth() - born.getUTCMonth();
    if (m < 0 || (m === 0 && now.getUTCDate() < born.getUTCDate())) age -= 1;
    return age;
  };

  const liveJson = (session) =>
    session
      ? {
          mode: session.venue ? 'venue' : 'area',
          venue: session.venue,
          venueName: session.venueName,
          intent: session.intent,
          note: session.note,
          startedAt: new Date(session.startedAt).toISOString(),
          endsAt: new Date(session.expiresAt).toISOString(),
        }
      : null;

  /** One line of the list. The phone is shown: the operator is the one person who may call. */
  const adminUserJson = (row) => {
    const grace = row.status === 'active' ? graceEndsAt(store, row) : null;
    const verification = row.verified
      ? 'approved'
      : row.latest_verification === 'pending'
        ? 'pending'
        : row.latest_verification === 'rejected'
          ? 'rejected'
          : 'none';
    return {
      id: row.id,
      firstName: row.first_name ?? '',
      phone: row.status === 'deleted' ? null : row.phone,
      age: ageOf(row.birth_date),
      gender: row.gender,
      interestedIn: row.interested_in,
      bio: row.bio_short ?? '',
      status: row.suspended_at ? 'suspended' : row.status, // active | suspended | deleted
      suspendedAt: row.suspended_at,
      suspendedReason: row.suspended_reason,
      createdAt: row.created_at,
      lastSeenAt: row.last_seen_at,
      profileComplete: Boolean(row.birth_date && row.first_name),
      mainPhoto: row.photo_primary ?? JSON.parse(row.photos ?? '[]')[0] ?? null,
      photoCount: JSON.parse(row.photos ?? '[]').length,
      verification,
      graceEndsAt: grace === null ? null : new Date(grace).toISOString(),
      live: liveJson(live.activeSession(row.id)),
      counts: {
        upsSent: row.ups_sent,
        upsReceived: row.ups_received,
        matches: row.matches,
        messagesSent: row.messages_sent,
        reports: row.reports_against,
        reportsOpen: row.reports_open,
        blockedBy: row.blocked_by,
        devices: row.devices,
      },
    };
  };

  const reportJson = (r) => ({
    id: r.id,
    category: r.category,
    notes: r.notes,
    createdAt: r.created_at,
    resolvedAt: r.resolved_at ?? null,
    reporter: { id: r.reporter_id, firstName: r.reporter_name ?? '' },
    reported: { id: r.reported_id, firstName: r.reported_name ?? '' },
  });

  router.get('/admin/stats', async (req) => {
    requireOperator(req);
    return {
      status: 200,
      body: { ...store.adminStats(), liveNow: live.liveSessions().length },
    };
  });

  router.get('/admin/users', async (req) => {
    requireOperator(req);
    return { status: 200, body: { users: store.adminUsers().map(adminUserJson) } };
  });

  /** Everything about one person — except what they wrote to anybody. */
  router.get('/admin/users/:id', async (req, params) => {
    requireOperator(req);
    const row = store.adminUser(params.id);
    if (!row) throw notFound('user_unknown');
    const checks = store.photoChecks(row.id);
    return {
      status: 200,
      body: {
        ...adminUserJson(row),
        birthDate: row.birth_date,
        termsAcceptedAt: row.terms_accepted_at,
        photos: JSON.parse(row.photos ?? '[]').map((key) => ({ key, check: checks[key] ?? null })),
        realityVerified: store.realityBadge(row.id),
        verifications: store.adminVerifications(row.id).map((v) => ({
          id: v.id,
          status: v.status,
          method: v.method,
          score: v.score,
          reason: v.reason,
          createdAt: v.created_at,
          decidedAt: v.decided_at,
          hasSelfie: Boolean(v.has_selfie),
        })),
        matches: store.adminMatches(row.id).map((m) => ({
          id: m.id,
          status: m.status,
          matchedAt: m.matched_at,
          other: { id: m.other_id, firstName: m.other_name ?? '' },
          messages: { mine: m.mine, theirs: m.theirs },
          lastMessageAt: m.last_message_at,
        })),
        reports: store.listReports({ userId: row.id, includeResolved: true }).map(reportJson),
      },
    };
  });

  router.post('/admin/users/:id/suspend', async (req, params) => {
    requireOperator(req);
    const body = await readJsonBody(req);
    if (!store.suspendUser(params.id, str(body.reason, 200) ?? '')) throw notFound('user_unknown');
    live.stopLive(params.id);
    return { status: 200, body: adminUserJson(store.adminUser(params.id)) };
  });

  router.post('/admin/users/:id/unsuspend', async (req, params) => {
    requireOperator(req);
    if (!store.unsuspendUser(params.id)) throw notFound('user_unknown');
    return { status: 200, body: adminUserJson(store.adminUser(params.id)) };
  });

  /** Approve (or take back) the verification straight from the person's card. */
  router.post('/admin/users/:id/verification', async (req, params) => {
    requireOperator(req);
    const body = await readJsonBody(req);
    if (!store.findUser(params.id)) throw notFound('user_unknown');
    const approve = body.approve === true;
    const leftovers = approve
      ? store.approveVerificationManually(params.id)
      : store.revokeVerification(params.id);
    for (const key of leftovers) selfieStore.remove(key);
    if (approve) recheckLater(params.id);
    if (body.notify !== false) {
      notifyVerificationDecided(store, { recipientId: params.id, approved: approve });
    }
    return { status: 200, body: adminUserJson(store.adminUser(params.id)) };
  });

  /** Gone for good — the account, its photos, its face, and every trace in others' lists. */
  router.delete('/admin/users/:id', async (req, params) => {
    requireOperator(req);
    live.stopLive(params.id);
    const removed = store.hardDeleteUser(params.id);
    if (!removed) throw notFound('user_unknown');
    for (const key of removed.photos) media.remove(key);
    for (const key of removed.selfies) selfieStore.remove(key);
    return { status: 200, body: { deleted: true } };
  });

  router.get('/admin/reports', async (req, _params, url) => {
    requireOperator(req);
    const all = url.searchParams.get('all') === '1';
    return {
      status: 200,
      body: { reports: store.listReports({ includeResolved: all }).map(reportJson) },
    };
  });

  router.post('/admin/reports/:id/resolve', async (req, params) => {
    requireOperator(req);
    const body = await readJsonBody(req);
    if (!store.resolveReport(params.id, body.resolved !== false)) throw notFound('report_unknown');
    return { status: 200, body: { resolved: body.resolved !== false } };
  });

  // -- venues (operator) -------------------------------------------------------

  const venueJson = (v) => ({
    code: v.code,
    name: v.name,
    lat: v.lat,
    lng: v.lng,
    radiusM: v.radius_m,
    active: Boolean(v.active),
    createdAt: v.created_at,
    // What goes on the sticker. Scanning it opens the app on the join screen;
    // the phone's location is what actually lets you in.
    joinUrl: `${config.publicUrl}/?venue=${v.code}`,
    logo: v.logo_key ?? null,
    // Self-service sign-ups carry who to call; operator-made places do not.
    status: v.status ?? 'approved',
    kind: v.kind ?? null,
    address: v.address ?? null,
    contact: v.status
      ? { name: v.contact_name, phone: v.contact_phone, email: v.contact_email }
      : null,
    live: ['meet', 'date'].reduce(
      (sum, intent) =>
        sum +
        (live.rooms(intent, { minimum: 1, limit: 1000 }).find((r) => r.code === v.code)?.people ?? 0),
      0,
    ),
  });

  const readVenueFields = (body, { partial = false } = {}) => {
    const fields = {};
    if (body.name !== undefined || !partial) {
      const name = str(body.name, 60);
      if (!name) throw badRequest('name_required');
      fields.name = name;
    }
    if (body.lat !== undefined || body.lng !== undefined || !partial) {
      const lat = Number(body.lat);
      const lng = Number(body.lng);
      if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
        throw badRequest('invalid_location');
      }
      fields.lat = lat;
      fields.lng = lng;
    }
    if (body.radiusM !== undefined || !partial) {
      const radius = Math.round(Number(body.radiusM ?? config.venues.defaultRadiusM));
      if (!Number.isFinite(radius) || radius < 20 || radius > 2000) throw badRequest('invalid_radius');
      fields.radius_m = radius;
    }
    if (body.active !== undefined) fields.active = body.active === true;
    return fields;
  };

  router.get('/admin/venues', async (req) => {
    requireOperator(req);
    return { status: 200, body: { venues: store.listVenues().map(venueJson) } };
  });

  router.post('/admin/venues', async (req) => {
    requireOperator(req);
    const body = await readJsonBody(req);
    const fields = readVenueFields(body);
    let code = body.code ? normaliseVenue(String(body.code)) : null;
    if (body.code && !code) throw badRequest('invalid_code');
    if (!code) {
      // Names are usually Hebrew; the code is what fits in a URL.
      const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
      do {
        code = Array.from(randomBytes(6), (b) => alphabet[b % alphabet.length]).join('');
      } while (store.findVenue(code));
    }
    if (store.findVenue(code)) throw badRequest('code_taken');
    const venue = store.createVenue({
      code,
      name: fields.name,
      lat: fields.lat,
      lng: fields.lng,
      radiusM: fields.radius_m,
    });
    return { status: 201, body: venueJson(venue) };
  });

  router.patch('/admin/venues/:code', async (req, params) => {
    requireOperator(req);
    const body = await readJsonBody(req);
    const venue = store.updateVenue(params.code, readVenueFields(body, { partial: true }));
    if (!venue) throw notFound('venue_unknown');
    return { status: 200, body: venueJson(venue) };
  });

  /**
   * The place's logo — the body is the image, like a profile photo. It pops
   * up with confetti on the phone of whoever just checked in there.
   */
  router.post('/admin/venues/:code/logo', async (req, params) => {
    requireOperator(req);
    const venue = store.findVenue(params.code);
    if (!venue) throw notFound('venue_unknown');
    const body = await readBinaryBody(req);
    if (body.length === 0) throw badRequest('empty_body');
    const saved = media.save(body);
    const { previous } = store.setVenueLogo(venue.code, saved.key);
    if (previous) media.remove(previous);
    return { status: 200, body: venueJson(store.findVenue(venue.code)) };
  });

  router.delete('/admin/venues/:code/logo', async (req, params) => {
    requireOperator(req);
    const { found, previous } = store.setVenueLogo(params.code, null);
    if (!found) throw notFound('venue_unknown');
    if (previous) media.remove(previous);
    return { status: 200, body: { removed: true } };
  });

  router.delete('/admin/venues/:code', async (req, params) => {
    requireOperator(req);
    const doomed = store.findVenue(params.code);
    if (doomed?.logo_key) media.remove(doomed.logo_key);
    if (!store.deleteVenue(params.code)) throw notFound('venue_unknown');
    return { status: 200, body: { deleted: true } };
  });

  router.post('/admin/venues/:code/approve', async (req, params) => {
    requireOperator(req);
    if (!store.setVenueStatus(params.code, 'approved', true)) throw notFound('venue_unknown');
    return { status: 200, body: venueJson(store.findVenue(params.code)) };
  });

  router.post('/admin/venues/:code/reject', async (req, params) => {
    requireOperator(req);
    if (!store.setVenueStatus(params.code, 'rejected', false)) throw notFound('venue_unknown');
    return { status: 200, body: venueJson(store.findVenue(params.code)) };
  });

  // -- coaster QR links (operator) ---------------------------------------------

  const QR_MAX = 999;

  /** `?qr=7` or `?qr-7` → 7; anything else → null. */
  const qrNumberFrom = (url) => {
    let raw = url.searchParams.get('qr');
    if (raw === null) {
      for (const key of url.searchParams.keys()) {
        const m = /^qr-(\d+)$/i.exec(key);
        if (m) { raw = m[1]; break; }
      }
    }
    if (raw === null || !/^\d{1,4}$/.test(raw.trim())) return null;
    const n = Number(raw.trim());
    return n >= 1 && n <= QR_MAX ? n : null;
  };

  /** Where scan N goes now, counting the scan. Null when it points nowhere. */
  const qrTarget = (n) => {
    const link = store.findQrLink(n);
    if (!link) return null;
    let target = null;
    if (link.venue) {
      const venue = store.findVenue(link.venue);
      if (venue) target = `/?venue=${encodeURIComponent(venue.code)}&src=qr${n}`;
    } else if (link.url) {
      target = link.url;
    }
    if (target) store.countQrScan(n);
    return target;
  };

  const qrJson = (l) => {
    const venue = l.venue ? store.findVenue(l.venue) : null;
    return {
      n: l.n,
      venue: l.venue,
      venueName: venue?.name ?? null,
      url: l.url,
      label: l.label,
      scans: l.scans,
      lastScanAt: l.last_scan_at,
      updatedAt: l.updated_at,
      link: `${config.publicUrl}/?qr=${l.n}`,
    };
  };

  const readQrTarget = (body) => {
    const venueCode = body.venue ? String(body.venue) : null;
    if (venueCode && !store.findVenue(venueCode)) throw badRequest('venue_unknown');
    let target = null;
    if (!venueCode && body.url) {
      target = str(body.url, 500);
      if (!/^https?:\/\/[^\s]+$/i.test(target)) throw badRequest('invalid_url');
    }
    return { venue: venueCode, url: target, label: body.label ? str(body.label, 60) : null };
  };

  const readQrNumber = (raw) => {
    const n = Number(raw);
    if (!Number.isInteger(n) || n < 1 || n > QR_MAX) throw badRequest('invalid_qr_number');
    return n;
  };

  router.get('/admin/qr', async (req) => {
    requireOperator(req);
    return { status: 200, body: { links: store.listQrLinks().map(qrJson), max: QR_MAX } };
  });

  router.put('/admin/qr/:n', async (req, params) => {
    requireOperator(req);
    const n = readQrNumber(params.n);
    const body = await readJsonBody(req);
    return { status: 200, body: qrJson(store.setQrLink(n, readQrTarget(body))) };
  });

  /** A whole range at once: "coasters 1–10 go to Pub HaNamal". */
  router.post('/admin/qr/assign', async (req) => {
    requireOperator(req);
    const body = await readJsonBody(req);
    const from = readQrNumber(body.from);
    const to = readQrNumber(body.to ?? body.from);
    if (to < from || to - from > 200) throw badRequest('invalid_range');
    const target = readQrTarget(body);
    const links = [];
    for (let n = from; n <= to; n += 1) links.push(qrJson(store.setQrLink(n, target)));
    return { status: 200, body: { links } };
  });

  // -- businesses (public sign-up) ----------------------------------------------

  const VENUE_KINDS = ['bar', 'pub', 'club', 'cafe', 'restaurant', 'events', 'other'];
  const applyLimit = new RateLimiter({ limit: 5, windowMs: 60 * 60 * 1000 });
  const geoLimit = new RateLimiter({ limit: 30, windowMs: 10 * 60 * 1000 });
  const geo = geocoder ?? new Geocoder();

  /**
   * A bar signs itself up. It gets a place code and a private link at once;
   * the place stays switched off until the operator approves it in /admin, so
   * nobody can mint a "venue" in their living room.
   */
  router.post('/business/apply', async (req) => {
    if (!applyLimit.take(clientIp(req))) throw tooManyRequests('apply_rate_limited');
    const body = await readJsonBody(req, 20_000);
    // The honeypot: a field no person sees. Bots fill every field.
    if (str(body.website, 200)) throw badRequest('rejected');
    const name = str(body.name, 60);
    if (name.length < 2) throw badRequest('name_required');
    const kind = VENUE_KINDS.includes(body.kind) ? body.kind : 'other';
    const address = str(body.address, 160) || null;
    const lat = Number(body.lat);
    const lng = Number(body.lng);
    if (!Number.isFinite(lat) || !Number.isFinite(lng) || lat < 29 || lat > 33.6 || lng < 34 || lng > 36) {
      throw badRequest('invalid_location');
    }
    const contactName = str(body.contactName, 60);
    if (!contactName) throw badRequest('contact_name_required');
    const contactPhone = normalisePhone(body.contactPhone);
    if (!contactPhone) throw badRequest('invalid_phone');
    const contactEmail = str(body.contactEmail, 120) || null;
    if (contactEmail && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(contactEmail)) throw badRequest('invalid_email');
    if (body.terms !== true) throw badRequest('terms_required');

    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    let code;
    do {
      code = Array.from(randomBytes(6), (b) => alphabet[b % alphabet.length]).join('');
    } while (store.findVenue(code));
    const ownerToken = randomToken(24);
    store.createVenueApplication({
      code,
      name,
      lat,
      lng,
      radiusM: config.venues.defaultRadiusM,
      kind,
      address,
      contactName,
      contactPhone,
      contactEmail,
      ownerTokenHash: hashSecret(ownerToken),
    });
    console.log(`[business] new application ${code}`);
    return {
      status: 201,
      body: {
        code,
        status: 'pending',
        ownerToken,
        // A fragment, not a query: it never reaches a log or a Referer header.
        statusUrl: `${config.publicUrl}/business/status#k=${ownerToken}`,
      },
    };
  });

  /** The owner's own view: status, and the sticker once approved. */
  router.get('/business/me', async (req) => {
    const offered = req.headers['x-business-token'];
    if (typeof offered !== 'string' || !offered) throw unauthorized();
    const venue = store.findVenueByOwnerToken(hashSecret(offered));
    if (!venue) throw unauthorized();
    const json = venueJson(venue);
    return {
      status: 200,
      body: {
        code: json.code,
        name: json.name,
        kind: json.kind,
        address: json.address,
        status: json.status,
        active: json.active,
        joinUrl: json.joinUrl,
        live: json.active ? json.live : 0,
        sessionMinutes: config.venues.sessionSeconds / 60,
      },
    };
  });

  router.get('/geo/search', async (req, _params, url) => {
    if (!geoLimit.take(clientIp(req))) throw tooManyRequests('geo_rate_limited');
    const q = str(url.searchParams.get('q') ?? '', 160);
    if (q.length < 3) throw badRequest('query_too_short');
    try {
      return { status: 200, body: { results: await geo.search(q) } };
    } catch {
      throw new HttpError(503, 'geocoder_unavailable');
    }
  });

  // -- the public site ------------------------------------------------------------

  const pages = sitePages({ publicUrl: config.publicUrl });
  const page = (body, type = 'text/html; charset=utf-8', cache = 'public, max-age=600') => ({
    page: { body, type, cache },
  });

  /** The app's own entry point, wherever it is asked for. */
  const appIndex = () => {
    const file = web.exists ? web.read('/index.html') : null;
    if (!file) return null;
    // Flutter's template says "A new Flutter project." — not what a search
    // result should show, and the app itself is not what should rank: the
    // landing page is.
    let html = file.body.toString('utf8').replace(/<title>[^<]*<\/title>/, '<title>AppDate</title>');
    const robots = '<meta name="robots" content="noindex">';
    html = /<head[^>]*>/.test(html)
      ? html.replace(/<head[^>]*>/, (tag) => `${tag}\n  ${robots}`)
      : html.replace(/^(<!doctype html>)?/i, (d) => `${d}${robots}`);
    return { page: { body: html, type: 'text/html; charset=utf-8', cache: file.cacheControl } };
  };

  router.get('/', async (_req, _params, url) => {
    // Beer coasters carry /?qr=N (and a few were typed /?qr-N). The number is
    // looked up at scan time, so a batch can move to another bar any night.
    const qr = qrNumberFrom(url);
    if (qr !== null) {
      const target = qrTarget(qr);
      if (target) return { redirect: target };
      return page(pages.landing());
    }
    // Stickers already on walls point at /?venue=CODE, and notifications at
    // /?chat=ID. Those are the app, not the landing page.
    if (url.searchParams.has('venue') || url.searchParams.has('chat') || url.searchParams.has('card')) {
      const app = appIndex();
      if (app) return app;
    }
    return page(pages.landing());
  });
  router.get('/app', async () => appIndex() ?? page(pages.landing()));
  router.get('/business', async () => page(pages.business()));
  router.get('/business/status', async () => ({
    page: { body: pages.status(), type: 'text/html; charset=utf-8', cache: 'no-store', private: true },
  }));
  router.get('/robots.txt', async () => page(pages.robots(), 'text/plain; charset=utf-8'));
  router.get('/sitemap.xml', async () => page(pages.sitemap(), 'application/xml; charset=utf-8'));
  router.get('/manifest.json', async () =>
    page(pages.manifest(), 'application/manifest+json; charset=utf-8'),
  );
  // Flutter's template ships its own logo under these names; the installed
  // app should wear UP's.
  const FLUTTER_ICONS = {
    'Icon-192.png': 'icon-192.png',
    'Icon-512.png': 'icon-512.png',
    'Icon-maskable-192.png': 'icon-192.png',
    'Icon-maskable-512.png': 'icon-maskable-512.png',
  };
  router.get('/icons/:file', async (_req, params) => {
    const asset = siteAsset(FLUTTER_ICONS[params.file] ?? '');
    if (!asset) throw notFound('no_such_file');
    return { page: { body: asset.body, type: asset.type, cache: 'public, max-age=604800' } };
  });
  router.get('/favicon.png', async () => {
    const asset = siteAsset('icon-192.png');
    return { page: { body: asset.body, type: asset.type, cache: 'public, max-age=604800' } };
  });
  router.get('/site/:file', async (_req, params) => {
    const asset = siteAsset(params.file);
    if (!asset) throw notFound('no_such_file');
    return { page: { body: asset.body, type: asset.type, cache: 'public, max-age=2592000' } };
  });

  /**
   * The operator's page: places and their stickers, and the review queue.
   * The page itself is public HTML with nothing in it; every action it takes
   * goes through the routes above with the admin key.
   */
  router.get('/admin', async () => ({
    html: adminPage(),
  }));

  // -- notifications -------------------------------------------------------

  /**
   * The public half of the signing key, so a browser can subscribe.
   *
   * Unauthenticated on purpose: it is public by definition — it ends up baked
   * into every subscription — and the app needs it before it has decided
   * whether to ask for permission at all. An empty key means the deployment
   * has no notifications configured, which the app reads as "do not offer it"
   * rather than as an error.
   */
  router.get('/push/key', async () => ({
    status: 200,
    body: { publicKey: pushConfigured() ? config.vapid.publicKey : '' },
  }));

  router.post('/push/subscribe', async (req) => {
    const user = requireUser(req);
    if (!pushConfigured()) throw badRequest('push_unavailable');
    const body = await readJsonBody(req);
    const endpoint = str(body.endpoint, 1000);
    const p256dh = str(body.p256dh, 200);
    const auth = str(body.auth, 100);
    if (!endpoint || !p256dh || !auth) throw badRequest('invalid_subscription');
    // The endpoint is a URL this server will later POST to. Refusing anything
    // that is not an https push endpoint keeps it from being pointed at an
    // internal address.
    let parsed;
    try {
      parsed = new URL(endpoint);
    } catch {
      throw badRequest('invalid_subscription');
    }
    if (parsed.protocol !== 'https:') throw badRequest('invalid_subscription');

    store.savePushSubscription(user.id, { endpoint, p256dh, auth });
    return { status: 200, body: { subscribed: true } };
  });

  router.post('/push/unsubscribe', async (req) => {
    const user = requireUser(req);
    const body = await readJsonBody(req);
    const endpoint = str(body.endpoint, 1000);
    if (!endpoint) throw badRequest('invalid_subscription');
    // Scoped to this user's own rows: an endpoint is a bearer-ish string, and
    // knowing one must not let anyone silence somebody else's phone.
    const mine = store
      .listPushSubscriptions(user.id)
      .some((row) => row.endpoint === endpoint);
    if (mine) store.deletePushSubscription(endpoint);
    return { status: 200, body: { unsubscribed: true } };
  });

  router.get('/health', async () => ({
    status: 200,
    body: { ok: true, liveUsers: live.liveUserCount, env: config.env },
  }));

  /**
   * Prints every refusal, with its machine-readable code.
   *
   * The app deliberately collapses unknown codes into one sentence, because a
   * person cannot act on `gender_and_preference_required`. That is right for
   * the user and useless for whoever has to fix it: "something went wrong" on a
   * phone in another room is unfalsifiable. This is the other half — the code
   * the phone saw, on the machine running the server.
   *
   * Method, path and code only. No bodies, no tokens, no phone numbers: a log
   * that quietly accumulates people's credentials is a worse problem than the
   * one it solves.
   */
  const logRefusal = (req, url, status, code) => {
    console.log(`[refused] ${req.method} ${url.pathname} -> ${status} ${code ?? ''}`);
  };

  /** Node http handler. */
  const handle = async (req, res) => {
    const url = new URL(req.url, 'http://localhost');
    const route = router.match(req.method, url.pathname);
    if (!route) {
      // Not an API route. If a web build is present, this is the app itself
      // being asked for — every unknown GET is one of its screens.
      if (req.method === 'GET' && web.exists) {
        const file = web.read(url.pathname.startsWith('/app/') ? '/index.html' : url.pathname);
        if (file) {
          if (etagMatches(req.headers['if-none-match'], file.etag)) {
            sendBinary(res, 304, { ...file, body: Buffer.alloc(0) });
            return;
          }
          sendBinary(res, 200, file);
          return;
        }
      }
      sendJson(res, 404, { error: 'no_such_route' });
      return;
    }
    try {
      const result = await route.handler(req, route.params, url);
      if (result.redirect) {
        res.writeHead(302, {
          location: result.redirect,
          'cache-control': 'no-store',
          'referrer-policy': 'no-referrer',
        });
        res.end();
        return;
      }
      if (result.binary) {
        sendBinary(res, result.binary.status ?? 200, result.binary);
        return;
      }
      if (result.page) {
        const body = Buffer.isBuffer(result.page.body)
          ? result.page.body
          : Buffer.from(result.page.body, 'utf8');
        const headers = {
          'content-type': result.page.type,
          'content-length': body.length,
          'cache-control': result.page.cache,
          'x-content-type-options': 'nosniff',
          'referrer-policy': result.page.private ? 'no-referrer' : 'strict-origin-when-cross-origin',
        };
        if (result.page.type.startsWith('text/html')) headers['x-frame-options'] = 'DENY';
        if (result.page.private) headers['x-robots-tag'] = 'noindex';
        res.writeHead(result.page.status ?? 200, headers);
        res.end(req.method === 'HEAD' ? undefined : body);
        return;
      }
      if (result.html !== undefined) {
        const html = Buffer.from(result.html, 'utf8');
        res.writeHead(200, {
          'content-type': 'text/html; charset=utf-8',
          'content-length': html.length,
          'cache-control': 'no-store',
          'x-content-type-options': 'nosniff',
          'x-frame-options': 'DENY',
          'referrer-policy': 'no-referrer',
        });
        res.end(html);
        return;
      }
      if ((result.status ?? 200) >= 400) {
        logRefusal(req, url, result.status, result.body?.error);
      }
      sendJson(res, result.status ?? 200, result.body ?? {});
    } catch (error) {
      if (error instanceof HttpError) {
        logRefusal(req, url, error.status, error.code);
        sendJson(res, error.status, {
          error: error.code,
          message: error.message,
          ...(error.details ?? {}),
        });
        return;
      }
      console.error('unhandled', error);
      sendJson(res, 500, { error: 'internal_error' });
    }
  };

  /** Called by the sweeper: "your hour here is nearly up — scan again". */
  const remindVenueEndings = () => {
    for (const session of live.takeDueReminders(config.venues.remindBeforeSeconds * 1000)) {
      notifyVenueEnding(store, {
        recipientId: session.userId,
        venueName: session.venueName ?? session.venue,
      });
    }
    liveChallenges.sweep();
    cards.sweep();
  };

  return { handle, store, live, media, web, db, router, remindVenueEndings };
}
