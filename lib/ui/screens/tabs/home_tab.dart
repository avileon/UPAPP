import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/l10n/app_localizations.dart';
import '../../../core/l10n/app_strings.dart';
import '../../../core/l10n/guide_strings.dart';
import '../../../core/l10n/dating_strings.dart';
import '../../../core/l10n/qa_strings.dart';
import '../../../core/l10n/error_text.dart';
import '../../../core/theme/palette.dart';
import '../../../core/theme/tokens.dart';
import '../../../domain/entities/geo_fix.dart';
import '../../../domain/entities/live_session.dart';
import '../../../domain/entities/match_thread.dart';
import '../../../domain/entities/nearby_person.dart';
import '../../../state/app_scope.dart';
import '../../../state/interaction_controller.dart';
import '../../../state/live_controller.dart';
import '../../../state/session_controller.dart';
import '../../components/first_time_hint.dart';
import '../../components/location_gate.dart';
import '../../components/common.dart';
import '../../components/note_field.dart';
import '../../components/radar_view.dart';
import '../../components/up_buttons.dart';
import '../../components/up_chip.dart';
import '../../components/up_nav_bar.dart';
import '../../navigation/routes.dart';
import '../demo_sheet.dart';
import '../people_viewer_screen.dart';
import '../main_shell.dart';
import 'quiet_reason.dart';
import '../../components/up_photo.dart';

/// The one screen the product lives or dies on.
///
/// Three questions, top to bottom: why are you out (meet people / date),
/// where (around me / at a place with a QR), and the button. While Live it
/// becomes the room: who is here, tap to see them, and how long is left.
class HomeTab extends StatelessWidget {
  const HomeTab({super.key});

  @override
  Widget build(BuildContext context) {
    final AppStrings s = context.strings;
    final SessionController session = context.session;
    final LiveController live = context.live;
    final InteractionController interactions = context.interactions;

    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[session, live, interactions]),
      builder: (BuildContext context, Widget? _) {
        final List<NearbyPerson> visible = live.visibleNearby(
          passedIds: interactions.passedIds,
          blockedIds: interactions.blockedIds,
        );
        final int incoming = <String>{
          ...interactions.incomingUpIds,
          for (final NearbyPerson person in visible)
            if (person.sentYouUp) person.id,
        }.length;
        final LiveSession? running = live.session;
        final bool atVenue = running?.isVenue ?? false;
        final String venueName = running == null
            ? ''
            : (running.venueName.isEmpty ? running.venueCode : running.venueName);

        if (live.isLive) {
          return _LiveRoom(
            visible: visible,
            incoming: incoming,
            placeName: venueName,
            atVenue: atVenue,
          );
        }

        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: Insets.screen),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _StatusRow(isLive: live.isLive),
                      const SizedBox(height: Insets.md),
                      FirstTimeHint(id: 'home', text: s.hintHome),
                      if (!live.isLive && live.endedVenue != null) ...<Widget>[
                        _EndedVenueBanner(
                          name: live.endedVenue!.venueName.isEmpty
                              ? live.endedVenue!.venueCode
                              : live.endedVenue!.venueName,
                          onScan: () => _scanAndJoin(context),
                          onDismiss: live.dismissEndedVenue,
                        ),
                        const SizedBox(height: Insets.md),
                      ],
                      // Dating only, and "where" is asked when GO LIVE is
                      // pressed (Avi, 19.11.2026) — no pickers above the
                      // button.
                      if (incoming > 0) ...<Widget>[
                        const SizedBox(height: Insets.md),
                        _IncomingBanner(
                          label: s.incomingUps(incoming),
                          onTap: () => _openViewer(
                            context,
                            _upFirst(visible, interactions),
                            firstUp: true,
                          ),
                        ),
                      ],
                      SizedBox(height: live.isLive ? Insets.md : Insets.lg),
                      Center(
                        child: RadarView(
                          isLive: live.isLive,
                          blipCount: visible.length,
                          diameter: live.isLive
                              ? _liveRadarDiameter
                              : Sizes.radarDiameter,
                          child: _GoLiveButton(
                            isLive: live.isLive,
                            diameter: live.isLive
                                ? _liveOrbDiameter
                                : Sizes.goLiveDiameter,
                            label: live.isLive
                                ? s.stopLive
                                : s.goLive,
                            onPressed: () => _toggleLive(context),
                          ),
                        ),
                      ),
                      SizedBox(height: live.isLive ? Insets.md : Insets.xl),
                      Text(
                        live.isLive
                            ? (atVenue ? s.venueLiveTitle(venueName) : s.areaLiveTitle)
                            : s.invisibleTitle,
                        textAlign: TextAlign.center,
                        style: live.isLive
                            ? Theme.of(context).textTheme.headlineSmall
                            : Theme.of(context).textTheme.headlineMedium,
                      ),
                      const SizedBox(height: Insets.sm),
                      if (!live.isLive)
                        Text(
                          s.invisibleBody,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ...<Widget>[
                        const SizedBox(height: Insets.md),
                        NoteField(
                          value: session.liveNote,
                          onChanged: session.setLiveNote,
                          strings: s,
                          enabled: true,
                        ),
                        const Spacer(),
                        _DurationPicker(
                            selected: session.liveDuration,
                            minutesShort: s.minutesShort,
                            caption: s.durationLabel,
                            onSelect: session.setLiveDuration,
                          ),
                      ],
                      const SizedBox(height: Insets.lg),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  static const double _liveRadarDiameter = 168;
  static const double _liveOrbDiameter = 100;

  /// Whole minutes (rounded up) — the controller only rebuilds once a
  /// minute — and seconds only in the last one.
  static String _formatRemaining(Duration d, String localeCode) {
    if (d.inMinutes < 1) {
      final int seconds = d.inSeconds.clamp(0, 59);
      return localeCode == 'he' ? '$seconds שנ\'' : '${seconds}s';
    }
    final int minutes = d.inMinutes + (d.inSeconds % 60 > 0 ? 1 : 0);
    return localeCode == 'he' ? '$minutes דק\'' : '$minutes min';
  }
}

/// The room, once Live: a small orb up top and everyone here as photo tiles
/// right under it — the faces are the screen, the button is not.
class _LiveRoom extends StatelessWidget {
  const _LiveRoom({
    required this.visible,
    required this.incoming,
    required this.placeName,
    required this.atVenue,
  });

  final List<NearbyPerson> visible;
  final int incoming;
  final String placeName;
  final bool atVenue;

  static const double _radar = 150;
  static const double _orb = 74;

  @override
  Widget build(BuildContext context) {
    final AppStrings s = context.strings;
    final UpPalette p = context.palette;
    final LiveController live = context.live;
    final InteractionController interactions = context.interactions;
    final SessionController session = context.session;
    final List<NearbyPerson> ordered = _upFirst(visible, interactions);
    final TextStyle? small = Theme.of(context).textTheme.labelMedium;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: Insets.screen),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const _StatusRow(isLive: true),
          const SizedBox(height: Insets.sm),
          FirstTimeHint(id: 'room', text: s.hintRoom, icon: Icons.people_alt_outlined),
          Text.rich(
            TextSpan(
              children: <InlineSpan>[
                if (atVenue) ...<InlineSpan>[
                  TextSpan(text: s.youAreAtPrefix),
                  TextSpan(text: placeName, style: TextStyle(color: p.cyan)),
                ] else
                  TextSpan(text: s.areaLiveTitle),
                TextSpan(text: s.hereCount(visible.length)),
              ],
            ),
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          if (incoming > 0) ...<Widget>[
            const SizedBox(height: Insets.md),
            _IncomingBanner(
              label: s.incomingUps(incoming),
              onTap: () => _openViewer(context, ordered, firstUp: true),
            ),
          ],
          const SizedBox(height: Insets.sm),
          Center(
            child: RadarView(
              isLive: true,
              blipCount: visible.length,
              diameter: _radar,
              child: _GoLiveButton(
                isLive: true,
                diameter: _orb,
                label: s.stopLive,
                onPressed: () => _toggleLive(context),
              ),
            ),
          ),
          Text(
            <String>[
              '${s.visibleFor} ${HomeTab._formatRemaining(live.remaining, Localizations.localeOf(context).languageCode)}',
              if (live.upQuota != null)
                live.upQuota!.isSpent
                    ? s.upsSpentHere
                    : s.upsLeftHere(live.upQuota!.remaining, live.upQuota!.limit),
            ].join('  ·  '),
            textAlign: TextAlign.center,
            style: small?.copyWith(
              color: p.muted,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          if (atVenue && live.remaining.inMinutes < 10) ...<Widget>[
            const SizedBox(height: Insets.sm),
            UpButton(
              label: s.stillHere,
              icon: Icons.qr_code_scanner_rounded,
              style: UpButtonStyle.ghost,
              onPressed: () => _scanAndJoin(context),
            ),
          ],
          const SizedBox(height: Insets.md),
          // In a chat: the chat on top, and the room stays on screen under it
          // (Avi, 13.12.2026 — it used to empty).
          if (_roomHold(interactions) case final MatchThread held) ...<Widget>[
            _InDateCard(
              match: held,
              name: context.people.byId(held.personId)?.nameFor(session.localeCode) ?? '',
              onOpen: () => Navigator.of(context)
                  .pushNamed(Routes.chat, arguments: held.id),
            ),
            const SizedBox(height: Insets.md),
          ],
          if (ordered.isNotEmpty)
            _PhotoGrid(
              people: ordered,
              localeCode: session.localeCode,
              isSentYou: (NearbyPerson person) =>
                  person.sentYouUp ||
                  interactions.incomingUpIds.contains(person.id),
              isSentByYou: (NearbyPerson person) =>
                  (person.youSentUp && !interactions.isWithdrawn(person.id)) ||
                  interactions.hasSentUpTo(person.id),
              onTap: (int index) => _openViewer(context, ordered, index: index),
            )
          else
            _NearbySummary(
              people: visible,
              localeCode: session.localeCode,
              label: s.nobodyHereYet,
              hint: quietReason(
                strings: s,
                live: live,
                hasServer: context.backend.isConfigured,
                anyoneVisible: visible.isNotEmpty,
              ),
              onTap: () => MainShell.of(context)?.select(UpTab.nearby),
            ),
          const SizedBox(height: Insets.lg),
        ],
      ),
    );
  }
}

/// Three portrait tiles a row: photo, then "name, age" over a dark fade.
class _PhotoGrid extends StatelessWidget {
  const _PhotoGrid({
    required this.people,
    required this.localeCode,
    required this.isSentYou,
    required this.isSentByYou,
    required this.onTap,
  });

  final List<NearbyPerson> people;
  final String localeCode;
  final bool Function(NearbyPerson) isSentYou;
  final bool Function(NearbyPerson) isSentByYou;
  final ValueChanged<int> onTap;

  static const int _columns = 3;
  static const double _gap = Insets.sm + 2;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width =
            (constraints.maxWidth - _gap * (_columns - 1)) / _columns;
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: <Widget>[
            for (int i = 0; i < people.length; i++)
              SizedBox(
                width: width,
                child: _PhotoTile(
                  person: people[i],
                  localeCode: localeCode,
                  sentYou: isSentYou(people[i]),
                  sentByYou: isSentByYou(people[i]),
                  onTap: () => onTap(i),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.person,
    required this.localeCode,
    required this.sentYou,
    required this.sentByYou,
    required this.onTap,
  });

  final NearbyPerson person;
  final String localeCode;
  final bool sentYou;
  final bool sentByYou;
  final VoidCallback onTap;

  static const double _aspect = 0.78;

  @override
  Widget build(BuildContext context) {
    final UpPalette p = context.palette;
    final BorderRadius radius = BorderRadius.circular(Radii.md);
    final Color? ring = sentYou ? p.amber : (sentByYou ? p.cyan : null);
    final String label = person.age > 0
        ? '${person.nameFor(localeCode)}, ${person.age}'
        : person.nameFor(localeCode);

    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.md + 2),
            border: ring == null ? null : Border.all(color: ring, width: 2.2),
            boxShadow: ring == null
                ? null
                : <BoxShadow>[
                    BoxShadow(color: ring.withValues(alpha: 0.45), blurRadius: 16),
                  ],
          ),
          padding: EdgeInsets.all(ring == null ? 0 : 2),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              children: <Widget>[
                UpPhoto(
                  photoKey: person.mainPhotoKey,
                  seed: person.auraSeed,
                  initial: person.initialFor(localeCode),
                  aspectRatio: _aspect,
                  borderRadius: radius,
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: <double>[0.5, 1],
                        colors: <Color>[Color(0x00000000), Color(0xB3000000)],
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  start: Insets.sm,
                  end: Insets.sm,
                  bottom: Insets.sm,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
                if (person.inChat)
                  PositionedDirectional(
                    top: Insets.xs + 2,
                    start: Insets.xs + 2,
                    child: _InChatTag(label: context.strings.inChatTag),
                  ),
                if (sentYou)
                  PositionedDirectional(
                    top: Insets.xs + 2,
                    end: Insets.xs + 2,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: p.amber),
                      child: Icon(Icons.favorite_rounded, size: 13, color: p.onAmber),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "In a chat" over a face: busy with someone else right now.
class _InChatTag extends StatelessWidget {
  const _InChatTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xCC000000),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.chat_bubble_rounded, size: 11, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Whoever sent you an UP comes first — they are the ones worth a look.
List<NearbyPerson> _upFirst(
  List<NearbyPerson> people,
  InteractionController interactions,
) {
  bool sentYou(NearbyPerson p) =>
      p.sentYouUp || interactions.incomingUpIds.contains(p.id);
  return <NearbyPerson>[
    ...people.where(sentYou),
    ...people.where((NearbyPerson p) => !sentYou(p)),
  ];
}

/// The match keeping this person's room closed, if any. The server already
/// shows nobody else; this is what explains the empty room.
MatchThread? _roomHold(InteractionController interactions) {
  for (final MatchThread m in interactions.matches) {
    if (m.date?.holdsRoom ?? false) {
      return m;
    }
  }
  return null;
}

/// "You matched with Dana — the room is paused until you decide."
class _InDateCard extends StatelessWidget {
  const _InDateCard({
    required this.match,
    required this.name,
    required this.onOpen,
  });

  final MatchThread match;
  final String name;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final AppStrings s = context.strings;
    final UpPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.all(Insets.lg),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: p.amber, width: 1.6),
        color: p.amber.withValues(alpha: 0.10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.favorite_rounded, color: p.amber, size: 30),
          const SizedBox(height: Insets.sm),
          Text(
            s.inDateBanner(name),
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: Insets.md),
          UpButton(
            label: s.inDateOpenChat,
            icon: Icons.chat_bubble_rounded,
            onPressed: onOpen,
          ),
        ],
      ),
    );
  }
}

/// Opens the full-screen people viewer on [people], starting with the first
/// person who sent an UP when [firstUp] is set.
void _openViewer(
  BuildContext context,
  List<NearbyPerson> people, {
  bool firstUp = false,
  int index = 0,
}) {
  if (people.isEmpty) {
    return;
  }
  int start = index;
  if (firstUp) {
    final int found = people.indexWhere((NearbyPerson p) => p.sentYouUp);
    start = found < 0 ? 0 : found;
  }
  Navigator.of(context).pushNamed(
    Routes.people,
    arguments: PeopleViewerArgs(
      ids: people.map((NearbyPerson p) => p.id).toList(growable: false),
      initialIndex: start,
    ),
  );
}

/// Scans a place's QR and joins it. Shared by the button, "still here?" and
/// the banner after the hour ran out.
Future<void> _scanAndJoin(BuildContext context) async {
  final NavigatorState navigator = Navigator.of(context);
  final Object? code = await navigator.pushNamed(Routes.scan);
  if (code is String && code.isNotEmpty) {
    await navigator.pushNamed(Routes.venueJoin, arguments: code);
  }
}

/// Goes Live (around me, or by scanning a place), or stops.
Future<void> _toggleLive(BuildContext context) async {
  final LiveController live = context.live;
  final SessionController session = context.session;
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final NavigatorState navigator = Navigator.of(context);
  final AppStrings s = context.strings;

  if (live.isLive) {
    await live.stop();
    return;
  }
  // Where: asked now, every time.
  final bool? atPlace = await _askWhere(context);
  if (atPlace == null || !context.mounted) {
    return;
  }
  session.setVenueMode(atPlace);
  if (atPlace) {
    await _scanAndJoin(context);
    return;
  }

  GeoFix? fix;
  if (context.backend.isConfigured) {
    fix = await LocationGate.fix(context);
    if (fix == null) {
      return;
    }
  }
  if (!context.mounted) {
    return;
  }
  // A new visit: whoever was hidden last time is back.
  context.interactions.forgetHidden();
  await live.start(
    session.liveDuration,
    intent: session.liveIntent,
    note: session.liveNote,
    fix: fix,
  );
  final String? code = live.lastErrorCode;
  if (code == 'verification_required') {
    messenger.showSnackBar(SnackBar(content: Text(errorText(s, code))));
    final Object? carryOn = await navigator.pushNamed(Routes.verify);
    // Back home, not Live: the person decides when to start (test night,
    // November 2026 — going Live on its own after the face check surprised
    // everyone). The button is right there.
    if (carryOn == true) {
      messenger.showSnackBar(SnackBar(content: Text(s.readyWhenYouAre)));
    }
  } else if (code != null) {
    messenger.showSnackBar(SnackBar(content: Text(errorText(s, code))));
  }
}

/// GO LIVE was pressed: around me, or at a place (scan its QR)?
/// `null` when the sheet was dismissed.
Future<bool?> _askWhere(BuildContext context) {
  final AppStrings s = context.strings;
  final UpPalette p = context.palette;

  Widget option(
    BuildContext sheet, {
    required bool value,
    required IconData icon,
    required String label,
  }) {
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(Radii.md),
      child: InkWell(
        onTap: () => Navigator.of(sheet).pop(value),
        borderRadius: BorderRadius.circular(Radii.md),
        child: Container(
          padding: const EdgeInsets.symmetric(
            vertical: Insets.md + 2,
            horizontal: Insets.md,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Radii.md),
            border: Border.all(color: p.cyan.withValues(alpha: 0.6)),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, color: p.cyan),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<bool>(
    context: context,
    backgroundColor: p.background,
    showDragHandle: true,
    builder: (BuildContext sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Insets.lg, 0, Insets.lg, Insets.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              s.whereQuestion,
              textAlign: TextAlign.center,
              style: Theme.of(sheet).textTheme.titleLarge,
            ),
            const SizedBox(height: Insets.lg),
            option(
              sheet,
              value: false,
              icon: Icons.near_me_rounded,
              label: s.modeArea,
            ),
            const SizedBox(height: Insets.sm),
            option(
              sheet,
              value: true,
              icon: Icons.qr_code_scanner_rounded,
              label: s.modeVenue,
            ),
          ],
        ),
      ),
    ),
  );
}

/// "Your hour at X is over" — with the way back in.
class _EndedVenueBanner extends StatelessWidget {
  const _EndedVenueBanner({
    required this.name,
    required this.onScan,
    required this.onDismiss,
  });

  final String name;
  final VoidCallback onScan;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final AppStrings s = context.strings;
    final UpPalette p = context.palette;
    return UpCard(
      borderColor: p.amber,
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.lg,
        vertical: Insets.md,
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.timer_off_rounded, color: p.amber),
          const SizedBox(width: Insets.md),
          Expanded(
            child: Text(
              s.venueEnded(name),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          TextButton(onPressed: onScan, child: Text(s.scanAgain)),
          IconButton(
            onPressed: onDismiss,
            icon: Icon(Icons.close_rounded, size: 18, color: p.dim),
          ),
        ],
      ),
    );
  }
}

/// Red when nobody can see you, mint when you are Live — the first thing on
/// the screen, so the state is never a guess.
class _LiveStatusChip extends StatelessWidget {
  const _LiveStatusChip({required this.isLive});

  final bool isLive;

  static const Color _red = Color(0xFFFF3B3B);

  @override
  Widget build(BuildContext context) {
    final AppStrings s = context.strings;
    final Color colour = isLive ? context.palette.cyan : _red;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Insets.md, vertical: 6),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: colour.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: colour,
              shape: BoxShape.circle,
              boxShadow: <BoxShadow>[
                BoxShadow(color: colour.withValues(alpha: 0.7), blurRadius: 8),
              ],
            ),
          ),
          const SizedBox(width: Insets.sm),
          Text(
            isLive ? s.liveOnStatus : s.liveOffStatus,
            style: TextStyle(
              color: colour,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.isLive});

  final bool isLive;

  @override
  Widget build(BuildContext context) {
    final AppStrings s = context.strings;
    return Padding(
      padding: const EdgeInsets.only(top: Insets.md),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          _LiveStatusChip(isLive: isLive),
          Row(
            children: <Widget>[
              if (kDemoControlsEnabled)
                TextButton(
                  onPressed: () => DemoSheet.show(context),
                  child: SectionLabel(s.demoTitle),
                ),
              const SizedBox(width: Insets.xs),
              TextButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed(Routes.settings),
                child: SectionLabel(s.settingsTitle),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The orb. Off: a lit pink sphere that breathes, asking to be pressed. On: it
/// turns to a mint ring — the signal colour — so "I am visible" is never
/// confused with "press me".
class _GoLiveButton extends StatefulWidget {
  const _GoLiveButton({
    required this.isLive,
    required this.label,
    required this.onPressed,
    this.diameter = Sizes.goLiveDiameter,
  });

  final double diameter;
  final bool isLive;
  final String label;
  final VoidCallback onPressed;

  @override
  State<_GoLiveButton> createState() => _GoLiveButtonState();
}

class _GoLiveButtonState extends State<_GoLiveButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  // A handful of breaths, then still. An animation that never ends keeps the
  // whole screen repainting at the display's refresh rate (120 Hz on recent
  // phones) for as long as the app is open — the single biggest battery cost
  // the app had.
  void _breathe() {
    if (widget.isLive) {
      _breath
        ..stop()
        ..value = 0;
      return;
    }
    _breath.repeat(reverse: true, count: 4);
  }

  @override
  void initState() {
    super.initState();
    _breathe();
  }

  @override
  void didUpdateWidget(_GoLiveButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isLive != widget.isLive) {
      _breathe();
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final UpPalette p = context.palette;
    final bool isLive = widget.isLive;
    final Color glow = isLive ? p.cyan : p.amber;
    final bool reduceMotion = MediaQuery.of(context).disableAnimations;

    final Widget orb = Semantics(
      button: true,
      label: widget.label.replaceAll('\n', ' '),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: glow.withValues(alpha: isLive ? 0.35 : 0.55),
              blurRadius: 28,
            ),
          ],
        ),
        child: Material(
          type: MaterialType.circle,
          color: Colors.transparent,
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isLive ? p.background : null,
              border: isLive ? Border.all(color: p.cyan, width: 2) : null,
              gradient: isLive
                  ? null
                  : RadialGradient(
                      center: const Alignment(-0.3, -0.4),
                      radius: 0.95,
                      colors: <Color>[
                        Color.lerp(p.amber, Colors.white, 0.4)!,
                        p.amber,
                        Color.lerp(p.amber, Colors.black, 0.18)!,
                      ],
                      stops: const <double>[0, 0.55, 1],
                    ),
            ),
            child: InkWell(
              onTap: widget.onPressed,
              customBorder: const CircleBorder(),
              child: AnimatedContainer(
                duration: Motion.normal,
                curve: Curves.easeOutCubic,
                width: widget.diameter,
                height: widget.diameter,
                child: Center(
                  child: Text(
                    widget.label,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: isLive ? p.cyan : p.onAmber,
                          height: 1.1,
                          fontSize: widget.diameter < 90
                              ? 13
                              : (widget.diameter < Sizes.goLiveDiameter ? 17 : 21),
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (isLive || reduceMotion) {
      return orb;
    }
    return ScaleTransition(
      scale: Tween<double>(begin: 1, end: 1.045).animate(
        CurvedAnimation(parent: _breath, curve: Curves.easeInOut),
      ),
      child: orb,
    );
  }
}

class _IncomingBanner extends StatelessWidget {
  const _IncomingBanner({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final UpPalette p = context.palette;
    return UpCard(
      onTap: onTap,
      borderColor: p.amber,
      padding: const EdgeInsets.symmetric(
        horizontal: Insets.lg,
        vertical: Insets.md,
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.favorite_rounded, color: p.amber, size: 22),
          const SizedBox(width: Insets.md),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _NearbySummary extends StatelessWidget {
  const _NearbySummary({
    required this.people,
    required this.localeCode,
    required this.label,
    required this.hint,
    required this.onTap,
  });

  final List<NearbyPerson> people;
  final String localeCode;
  final String label;

  /// Why nobody is showing, when nobody is. Null when people are.
  final String? hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final UpPalette p = context.palette;
    const double overlapStep = 34;
    final int count = math.min(people.length, 5);

    return Column(
      children: <Widget>[
        if (count > 0)
          GestureDetector(
            onTap: onTap,
            behavior: HitTestBehavior.opaque,
            child: Center(
            child: SizedBox(
              height: Sizes.avatarSm,
              width: Sizes.avatarSm + (count - 1) * overlapStep,
              child: Stack(
                children: <Widget>[
                  for (int i = 0; i < count; i++)
                    PositionedDirectional(
                      start: i * overlapStep,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: p.background, width: 2),
                        ),
                        child: UpPhoto.circle(
                          photoKey: people[i].mainPhotoKey,
                          seed: people[i].auraSeed,
                          initial: people[i].initialFor(localeCode),
                          diameter: Sizes.avatarSm,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          ),
        if (hint != null) ...<Widget>[
          const SizedBox(height: Insets.sm),
          Text(
            hint!,
            textAlign: TextAlign.center,
            // The home column is fixed-height with a Spacer above; three lines
            // is what fits on the shortest phone this runs on. The full text is
            // one tap away on the nearby screen, which scrolls.
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        const SizedBox(height: Insets.md),
        UpButton(
          label: label,
          style: UpButtonStyle.ghost,
          onPressed: onTap,
        ),
      ],
    );
  }
}

class _DurationPicker extends StatelessWidget {
  const _DurationPicker({
    required this.selected,
    required this.minutesShort,
    required this.caption,
    required this.onSelect,
  });

  final Duration selected;
  final String minutesShort;
  final String caption;
  final ValueChanged<Duration> onSelect;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Wrap(
          spacing: Insets.sm,
          alignment: WrapAlignment.center,
          children: LiveSession.selectableDurations.map((Duration d) {
            return UpChip(
              label: '${d.inMinutes} $minutesShort',
              selected: d == selected,
              onSelected: () => onSelect(d),
            );
          }).toList(growable: false),
        ),
        const SizedBox(height: Insets.sm),
        Text(caption, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
