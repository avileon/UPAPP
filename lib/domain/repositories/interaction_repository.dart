import '../entities/match_thread.dart';
import '../entities/reality_answer.dart';
import '../entities/room_status.dart';

/// The result of pressing UP.
enum UpOutcome {
  /// One-way like recorded. The other side is not told.
  recorded,

  /// They had already sent one — a match exists now.
  matched,

  /// Already sent earlier; nothing changed.
  duplicate,

  /// Blocked by the rate limiter.
  rateLimited,

  /// Tonight's UPs at this place are spent.
  quotaExhausted,

  /// The server could not be reached, or refused. Nothing was recorded, and
  /// saying so is the point: an UP that silently did not happen is worse than
  /// an error, because the sender spends the evening believing they sent it.
  failed,
}

class UpResult {
  const UpResult(this.outcome, [this.match, this.quota, this.hasQuota = false]);

  final UpOutcome outcome;
  final MatchThread? match;

  /// The allowance after this UP. Only meaningful when [hasQuota] — the
  /// server answered, and null then means "no limit here".
  final UpQuota? quota;
  final bool hasQuota;
}

abstract interface class InteractionRepository {
  /// Maps to `POST /likes/:userId`.
  Future<UpResult> sendUp(String personId);

  /// Maps to `DELETE /likes/:userId` — takes back an UP that has not become
  /// a match. The place's nightly allowance is not given back.
  Future<void> withdrawUp(String personId);

  /// Local-only. A pass hides someone for the rest of this live session and is
  /// never reported to them.
  void pass(String personId);

  Set<String> get passedIds;

  /// Maps to `GET /matches`.
  List<MatchThread> get matches;

  Stream<List<MatchThread>> watchMatches();

  /// Maps to `POST /matches/:id/messages`.
  Future<void> sendMessage(String matchId, String body);

  /// Maps to `POST /matches/:id/reality-feedback`.
  Future<void> submitRealityAnswer(String matchId, RealityAnswer answer);

  /// Maps to `POST /matches/:id/decision` — 'meet', 'phone' or 'no'.
  Future<void> decide(String matchId, String choice);

  /// Maps to `POST /matches/:id/unmatch`.
  Future<void> unmatch(String matchId);

  /// Maps to `POST /users/:id/block`.
  Future<void> block(String personId);

  /// Maps to `POST /users/:id/report`.
  Future<void> report(String personId);

  Set<String> get blockedIds;

  /// People who sent us an UP that we have not answered. Never surfaced as a
  /// notification before we have also sent one — see [InteractionRepository]
  /// docs in NEXT_MILESTONE.md for why.
  Set<String> get incomingUpIds;

  /// Records that this device has seen everything in [matchId].
  ///
  /// Unread is the client's own bookkeeping — the server has no read receipts
  /// and should not grow any. Without this on the interface every caller has
  /// to know which implementation it is holding, which is exactly the thing
  /// the interface exists to prevent.
  void markRead(String matchId);

  /// Test and demo hook.
  void simulateIncomingUp(String personId);

  void reset();

  void dispose();
}
