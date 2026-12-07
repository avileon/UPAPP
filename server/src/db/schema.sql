-- UP schema, Milestone 2.
--
-- SQLite for now; the SQL is kept plain so the move to Postgres is a driver
-- swap rather than a rewrite. Every constraint that protects a product rule is
-- expressed here rather than in application code, because the database is the
-- only layer that still holds under concurrency.

PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS users (
  id             TEXT PRIMARY KEY,
  phone          TEXT NOT NULL UNIQUE,
  birth_date     TEXT,                        -- ISO date; age is derived, never stored
  gender         TEXT,
  interested_in  TEXT,
  status         TEXT NOT NULL DEFAULT 'active',   -- active | deleted
  terms_accepted_at TEXT,                     -- server timestamp, not a device flag
  created_at     TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS profiles (
  user_id        TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  first_name     TEXT NOT NULL DEFAULT '',
  bio_short      TEXT NOT NULL DEFAULT '',
  photo_primary  TEXT,                        -- storage key, never a public URL
  photos         TEXT NOT NULL DEFAULT '[]',  -- JSON array of storage keys
  updated_at     TEXT NOT NULL
);

-- One-time codes. Stored hashed: a leaked table must not let anyone sign in.
CREATE TABLE IF NOT EXISTS otp_codes (
  phone        TEXT NOT NULL,
  code_hash    TEXT NOT NULL,
  expires_at   TEXT NOT NULL,
  attempts     INTEGER NOT NULL DEFAULT 0,
  created_at   TEXT NOT NULL,
  PRIMARY KEY (phone)
);

CREATE TABLE IF NOT EXISTS otp_requests (
  phone        TEXT NOT NULL,
  requested_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_otp_requests_phone ON otp_requests(phone, requested_at);

CREATE TABLE IF NOT EXISTS refresh_tokens (
  token_hash  TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  expires_at  TEXT NOT NULL,
  created_at  TEXT NOT NULL
);

-- A one-way UP. Nobody but the sender may learn this row exists until the
-- reverse row also exists.
CREATE TABLE IF NOT EXISTS likes (
  from_user   TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  to_user     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at  TEXT NOT NULL,
  PRIMARY KEY (from_user, to_user)
);
CREATE INDEX IF NOT EXISTS idx_likes_to ON likes(to_user);

-- user_a is always the lexicographically smaller id, which is what makes the
-- primary key a true one-match-per-pair guarantee under concurrent inserts.
CREATE TABLE IF NOT EXISTS matches (
  id          TEXT PRIMARY KEY,
  user_a      TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  user_b      TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  matched_at  TEXT NOT NULL,
  status      TEXT NOT NULL DEFAULT 'active',  -- active | unmatched
  CHECK (user_a < user_b)
);
CREATE UNIQUE INDEX IF NOT EXISTS idx_matches_pair ON matches(user_a, user_b);

-- After the chat: meet, phone, or not a match. One choice per person per match.
CREATE TABLE IF NOT EXISTS match_decisions (
  match_id    TEXT NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
  user_id     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  choice      TEXT NOT NULL,              -- meet | phone | no
  created_at  TEXT NOT NULL,
  PRIMARY KEY (match_id, user_id)
);

CREATE TABLE IF NOT EXISTS messages (
  id          TEXT PRIMARY KEY,
  match_id    TEXT NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
  sender_id   TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  body        TEXT NOT NULL,
  created_at  TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_messages_match ON messages(match_id, created_at);

-- One answer per reviewer per match, ever. The reviewer is never revealed.
CREATE TABLE IF NOT EXISTS reality_feedback (
  match_id     TEXT NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
  reviewer_id  TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reviewed_id  TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  answer       TEXT NOT NULL,                  -- yes | somewhat | no
  created_at   TEXT NOT NULL,
  PRIMARY KEY (match_id, reviewer_id)
);
CREATE INDEX IF NOT EXISTS idx_reality_reviewed ON reality_feedback(reviewed_id);

CREATE TABLE IF NOT EXISTS blocks (
  blocker_id  TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  blocked_id  TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  created_at  TEXT NOT NULL,
  PRIMARY KEY (blocker_id, blocked_id)
);
CREATE INDEX IF NOT EXISTS idx_blocks_blocked ON blocks(blocked_id);

CREATE TABLE IF NOT EXISTS reports (
  id           TEXT PRIMARY KEY,
  reporter_id  TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  reported_id  TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  category     TEXT NOT NULL,
  notes        TEXT NOT NULL DEFAULT '',
  created_at   TEXT NOT NULL
);

-- One row per browser or device that agreed to be interrupted.
--
-- The endpoint is the identity: the same person on a phone and a laptop is two
-- rows, and re-subscribing on the same browser replaces its row rather than
-- adding a second. The two keys are the browser's half of the end-to-end
-- encryption — the push service relays bytes it cannot read.
CREATE TABLE IF NOT EXISTS push_subscriptions (
  endpoint    TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  p256dh      TEXT NOT NULL,
  auth        TEXT NOT NULL,
  created_at  TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_push_user ON push_subscriptions(user_id);

-- Photo verification: a selfie in a pose the server named, and a human's verdict.
--
-- The selfie itself is deleted the moment somebody decides. Only the verdict
-- survives, because a stored library of face photographs taken on demand is a
-- liability that grows every day and protects nobody — and the badge is the
-- only part anyone ever needed.
CREATE TABLE IF NOT EXISTS verifications (
  id           TEXT PRIMARY KEY,
  user_id      TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  status       TEXT NOT NULL,            -- pending | approved | rejected
  pose         TEXT NOT NULL,
  storage_key  TEXT,                     -- NULL once decided and the file is gone
  created_at   TEXT NOT NULL,
  decided_at   TEXT
);
CREATE INDEX IF NOT EXISTS idx_verifications_user ON verifications(user_id, created_at);
CREATE INDEX IF NOT EXISTS idx_verifications_status ON verifications(status, created_at);

-- Temporary hides live in the presence store (memory): they die with the
-- session, which is exactly the product rule — next visit, you see them again.

-- Registered places. A QR on the wall carries only the code; the coordinates
-- here are what the phone's location is checked against.
CREATE TABLE IF NOT EXISTS venues (
  code        TEXT PRIMARY KEY,            -- normaliseVenue(): A-Z0-9, 3-12
  name        TEXT NOT NULL,
  lat         REAL NOT NULL,
  lng         REAL NOT NULL,
  radius_m    INTEGER NOT NULL DEFAULT 80,
  active      INTEGER NOT NULL DEFAULT 1,
  created_at  TEXT NOT NULL
);

-- UPs started at a place, one row per (sender, recipient, place, night).
-- Kept apart from `likes` on purpose: taking an UP back must not hand the
-- slot back, or the limit is a revolving door.
CREATE TABLE IF NOT EXISTS venue_ups (
  from_user   TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  to_user     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  venue       TEXT NOT NULL,
  night       TEXT NOT NULL,               -- YYYY-MM-DD, local, rolls at 06:00
  created_at  TEXT NOT NULL,
  PRIMARY KEY (from_user, to_user, venue, night)
);
CREATE INDEX IF NOT EXISTS idx_venue_ups_spend ON venue_ups(from_user, venue, night);

-- Face check of each profile photo against the owner's verified face.
-- No row = a photo uploaded before checks existed (treated as visible).
CREATE TABLE IF NOT EXISTS photo_checks (
  storage_key  TEXT PRIMARY KEY,
  user_id      TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  face_match   TEXT NOT NULL,              -- ok | review | unverified | rejected
  score        REAL,
  checked_at   TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_photo_checks_user ON photo_checks(user_id);

-- The verified face, as numbers. Encrypted at rest; never an image.
CREATE TABLE IF NOT EXISTS face_templates (
  user_id      TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
  embedding    BLOB NOT NULL,              -- iv(12) | tag(16) | AES-256-GCM(float32[128])
  model        TEXT NOT NULL,
  created_at   TEXT NOT NULL
);

-- Personal business cards (NFC tap, on-screen QR, Wallet pass, sticker).
-- The token is hashed like every other secret. A `share` card expires and
-- answers one person; `wallet` and `physical` last until revoked.
CREATE TABLE IF NOT EXISTS cards (
  token_hash  TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  kind        TEXT NOT NULL,               -- share | wallet | physical
  expires_at  TEXT,                        -- NULL = until revoked
  used_by     TEXT REFERENCES users(id) ON DELETE SET NULL,
  used_at     TEXT,
  revoked_at  TEXT,
  created_at  TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_cards_user ON cards(user_id);

-- People besides the owner who may open /admin, each with a key of their own.
-- The owner's key is ADMIN_TOKEN and is not a row here: it cannot be revoked
-- from the page it protects.
CREATE TABLE IF NOT EXISTS operators (
  id            TEXT PRIMARY KEY,
  name          TEXT NOT NULL,
  email         TEXT NOT NULL DEFAULT '',
  key_hash      TEXT NOT NULL UNIQUE,
  created_at    TEXT NOT NULL,
  last_used_at  TEXT,
  revoked_at    TEXT
);

-- Every change made through /admin, and by whom.
CREATE TABLE IF NOT EXISTS admin_log (
  id           TEXT PRIMARY KEY,
  operator_id  TEXT NOT NULL,              -- 'owner' or operators.id
  operator     TEXT NOT NULL,              -- the name, kept after a revoke
  method       TEXT NOT NULL,
  path         TEXT NOT NULL,
  at           TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_admin_log_at ON admin_log(at);

-- Things the operator decided that the person should hear about inside the
-- app, not only by push: push is opt-in and many never allow it.
CREATE TABLE IF NOT EXISTS user_notices (
  id          TEXT PRIMARY KEY,
  user_id     TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  kind        TEXT NOT NULL,              -- verification_approved | verification_rejected
  created_at  TEXT NOT NULL,
  seen_at     TEXT
);
CREATE INDEX IF NOT EXISTS idx_user_notices_user ON user_notices(user_id, seen_at);

-- Printed coasters: each carries appdate.co.il/?qr=N. N points at a place
-- (opens its room, like the sticker) or at any URL. Reassigning moves a
-- whole batch of coasters to another bar without reprinting anything.
CREATE TABLE IF NOT EXISTS qr_links (
  n            INTEGER PRIMARY KEY,         -- the number printed in the URL
  venue        TEXT,                        -- venues.code, or NULL
  url          TEXT,                        -- custom target, used when venue is NULL
  label        TEXT,
  scans        INTEGER NOT NULL DEFAULT 0,
  last_scan_at TEXT,
  updated_at   TEXT NOT NULL
);
