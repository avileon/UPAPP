import 'package:flutter/foundation.dart';

/// Someone the radio picked up and the server agreed to reveal.
///
/// There is deliberately no distance, no coordinates and no RSSI on this
/// object. The only spatial claim UP ever makes is "near you right now", and
/// modelling anything finer would invite a UI that leaks it.
@immutable
class NearbyPerson {
  const NearbyPerson({
    required this.id,
    required this.firstNameHe,
    required this.firstNameEn,
    required this.age,
    required this.bioHe,
    required this.bioEn,
    required this.isPhotoVerified,
    required this.auraSeed,
    this.photoKeys = const <String>[],
    this.sentYouUp = false,
    this.youSentUp = false,
    this.note = '',
    this.isSelfieVerified = false,
    this.isPendingVerification = false,
    this.inChat = false,
  });

  final String id;
  final String firstNameHe;
  final String firstNameEn;
  final int age;
  final String bioHe;
  final String bioEn;
  final bool isPhotoVerified;

  /// Storage keys for this person's photos, in order. Empty until they have
  /// uploaded one — the aura placeholder covers that case.
  final List<String> photoKeys;

  String? get mainPhotoKey => photoKeys.isEmpty ? null : photoKeys.first;

  /// Deterministic seed for the placeholder portrait. Milestone 2 replaces this
  /// with a signed photo URL.
  final int auraSeed;

  /// This person has sent *you* an UP.
  ///
  /// The server decides it, per request, for people you are already allowed to
  /// see. Without it an UP is a button whose effect nobody can observe.
  final bool sentYouUp;

  /// You have sent *them* one.
  ///
  /// Also from the server, which is what makes the "UP sent" state survive a
  /// reload — on the web that is every refresh.
  final bool youSentUp;

  /// What this person said they are doing, right now, in their own words.
  ///
  /// Not a bio: it belongs to their live session and disappears with it, which
  /// is exactly why it can be specific enough to be useful — "בפינה עם ספר",
  /// "מחפש רביעי למשחק". A permanent profile line can never say that.
  final String note;

  /// Somebody looked at a selfie of this person in a pose the server named,
  /// and agreed it is them.
  ///
  /// A different claim from [isPhotoVerified], which is other people's opinion
  /// after actually meeting them. Neither substitutes for the other, and a
  /// card can carry both.
  final bool isSelfieVerified;

  /// A new account inside its first 24 hours, using the app before its
  /// verification has been approved. Shown so nobody mistakes it for checked.
  final bool isPendingVerification;

  /// In a chat with someone else right now: on screen, tagged, and not
  /// available for an UP until it ends (December 2026 — they used to vanish).
  final bool inChat;

  String nameFor(String localeCode) =>
      localeCode == 'he' ? firstNameHe : firstNameEn;

  String bioFor(String localeCode) => localeCode == 'he' ? bioHe : bioEn;

  String initialFor(String localeCode) {
    final String name = nameFor(localeCode);
    return name.isEmpty ? '?' : name.substring(0, 1);
  }

  @override
  bool operator ==(Object other) => other is NearbyPerson && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
