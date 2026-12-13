import 'package:flutter/material.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/l10n/guide_strings.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../state/app_scope.dart';
import '../components/radar_view.dart';
import '../components/up_buttons.dart';
import '../components/up_scaffold.dart';
import '../navigation/routes.dart';

/// Three pages between sign-up and the app (Avi, 7.12.2026): you are in a
/// real place with real people; spot them and send an UP; a match is a
/// 10-minute chat and then you decide.
///
/// The first page says "you scanned." when the person arrived through a
/// place's QR (sticker or coaster) — the moment they are actually in.
class HowItWorksScreen extends StatefulWidget {
  const HowItWorksScreen({super.key});

  @override
  State<HowItWorksScreen> createState() => _HowItWorksScreenState();
}

class _HowItWorksScreenState extends State<HowItWorksScreen> {
  final PageController _pages = PageController();
  int _index = 0;

  static const int _count = 3;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _finish() {
    Navigator.of(context)
        .pushNamedAndRemoveUntil(Routes.main, (Route<dynamic> r) => false);
  }

  void _next() {
    if (_index >= _count - 1) {
      _finish();
      return;
    }
    _pages.nextPage(duration: Motion.normal, curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings s = context.strings;
    final UpPalette p = context.palette;
    final bool scanned = context.backend.venueCode.isNotEmpty;

    final List<Widget> pages = <Widget>[
      _GuidePage(
        art: RadarView(
          isLive: true,
          blipCount: 6,
          diameter: 210,
          child: Icon(Icons.qr_code_scanner_rounded, size: 54, color: p.amber),
        ),
        title: scanned ? s.guideScannedTitle : s.guideWelcomeTitle,
        body: s.guidePage1Body,
        bigTitle: true,
      ),
      _GuidePage(
        art: _GlowOrb(
          child: Text(
            'Wink',
            style: TextStyle(
              color: p.onAmber,
              fontSize: 40,
              fontWeight: FontWeight.w900,
              letterSpacing: 1,
            ),
          ),
        ),
        title: s.guidePage2Title,
        body: s.guidePage2Body,
      ),
      _GuidePage(
        art: _GlowOrb(
          cyan: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.chat_bubble_rounded, size: 40, color: p.onCyan),
              const SizedBox(height: 4),
              Text(
                '10:00',
                style: TextStyle(
                  color: p.onCyan,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        title: s.guidePage3Title,
        body: s.guidePage3Body,
      ),
    ];

    return UpScaffold(
      child: Column(
        children: <Widget>[
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: _finish,
              child: Text(s.guideSkip, style: TextStyle(color: p.muted)),
            ),
          ),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (int i) => setState(() => _index = i),
              children: pages,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              for (int i = 0; i < _count; i++)
                AnimatedContainer(
                  duration: Motion.fast,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: i == _index ? 22 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == _index ? p.amber : p.line,
                    borderRadius: BorderRadius.circular(Radii.pill),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Insets.lg),
          UpButton(
            label: _index >= _count - 1 ? s.guideStart : s.guideNext,
            onPressed: _next,
          ),
          const SizedBox(height: Insets.lg),
        ],
      ),
    );
  }
}

class _GuidePage extends StatelessWidget {
  const _GuidePage({
    required this.art,
    required this.title,
    required this.body,
    this.bigTitle = false,
  });

  final Widget art;
  final String title;
  final String body;
  final bool bigTitle;

  @override
  Widget build(BuildContext context) {
    final UpPalette p = context.palette;
    final List<Shadow> glow = <Shadow>[
      Shadow(color: p.amber.withValues(alpha: 0.75), blurRadius: 14),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: Insets.lg),
      child: Column(
        children: <Widget>[
          SizedBox(height: 230, child: Center(child: art)),
          const SizedBox(height: Insets.xl),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.foreground,
              fontSize: bigTitle ? 44 : 26,
              fontWeight: FontWeight.w900,
              height: 1.15,
              shadows: glow,
            ),
          ),
          const SizedBox(height: Insets.md),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.amber,
                fontSize: 19,
                fontWeight: FontWeight.w700,
                height: 1.45,
                shadows: glow,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.child, this.cyan = false});

  final Widget child;
  final bool cyan;

  @override
  Widget build(BuildContext context) {
    final UpPalette p = context.palette;
    final Color c = cyan ? p.cyan : p.amber;
    return Container(
      width: 150,
      height: 150,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c,
        boxShadow: <BoxShadow>[
          BoxShadow(color: c.withValues(alpha: 0.55), blurRadius: 50, spreadRadius: 6),
        ],
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}
