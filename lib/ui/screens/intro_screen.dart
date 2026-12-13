import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../state/app_scope.dart';
import '../../state/session_controller.dart';
import '../components/up_buttons.dart';
import '../components/up_scaffold.dart';
import '../navigation/routes.dart';

/// Why UP is different, then the age gate.
///
/// The gate blocks. It is not a checkbox somewhere in settings, because both
/// stores treat an unenforced 18+ claim on a dating app as a rejection.
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen>
    with SingleTickerProviderStateMixin {
  // Test nights showed people tapping the dimmed "Continue" without seeing
  // that the box above it has to be ticked. A tap there now shakes the gate.
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _nudge() => _shake.forward(from: 0);

  @override
  Widget build(BuildContext context) {
    final AppStrings s = context.strings;
    final SessionController session = context.session;

    return UpScaffold(
      child: ListenableBuilder(
        listenable: session,
        builder: (BuildContext context, Widget? _) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const SizedBox(height: Insets.xl),
              Text(s.introTitle,
                  style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: Insets.sm),
              Text(s.introBody,
                  style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: Insets.xxl),
              _Point(
                icon: Icons.visibility_outlined,
                title: s.introPoint1Title,
                body: s.introPoint1Body,
              ),
              const SizedBox(height: Insets.lg),
              _Point(
                icon: Icons.lock_outline_rounded,
                title: s.introPoint2Title,
                body: s.introPoint2Body,
              ),
              const SizedBox(height: Insets.lg),
              _Point(
                icon: Icons.place_outlined,
                title: s.introPoint3Title,
                body: s.introPoint3Body,
              ),
              const Spacer(),
              AnimatedBuilder(
                animation: _shake,
                builder: (BuildContext context, Widget? child) {
                  final double t = _shake.value;
                  final double dx = math.sin(t * math.pi * 6) * 10 * (1 - t);
                  return Transform.translate(
                      offset: Offset(dx, 0), child: child);
                },
                child: _AgeGate(
                  accepted: session.acceptedTerms,
                  label: s.ageGate,
                  hint: s.ageGateHint,
                  onChanged: session.setAcceptedTerms,
                ),
              ),
              const SizedBox(height: Insets.md),
              // A disabled InkWell lets the tap through to this detector.
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: session.acceptedTerms ? null : _nudge,
                child: UpButton(
                  label: s.cont,
                  onPressed: session.acceptedTerms
                      ? () => Navigator.of(context).pushNamed(Routes.phone)
                      : null,
                ),
              ),
              const SizedBox(height: Insets.lg),
            ],
          );
        },
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final UpPalette p = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: p.surfaceHigh,
            borderRadius: BorderRadius.circular(Radii.sm),
          ),
          child: Icon(icon, size: 17, color: p.amber),
        ),
        const SizedBox(width: Insets.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(title,
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 2),
              Text(body, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _AgeGate extends StatelessWidget {
  const _AgeGate({
    required this.accepted,
    required this.label,
    required this.hint,
    required this.onChanged,
  });

  final bool accepted;
  final String label;
  final String hint;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final UpPalette p = context.palette;
    // Unticked it is the loudest thing on the screen: pink frame, pink box,
    // a line saying what to do. Ticked it calms down to mint.
    final Color accent = accepted ? p.ok : p.amber;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        AnimatedSize(
          duration: Motion.fast,
          child: accepted
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: Insets.sm),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.arrow_downward_rounded,
                          size: 18, color: p.amber),
                      const SizedBox(width: Insets.xs),
                      Flexible(
                        child: Text(
                          hint,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: p.amber,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        Material(
          color: accent.withValues(alpha: accepted ? 0.08 : 0.12),
          borderRadius: BorderRadius.circular(Radii.md),
          child: InkWell(
            onTap: () => onChanged(!accepted),
            borderRadius: BorderRadius.circular(Radii.md),
            child: AnimatedContainer(
              duration: Motion.fast,
              padding: const EdgeInsets.symmetric(
                horizontal: Insets.md,
                vertical: Insets.md,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Radii.md),
                border: Border.all(color: accent, width: 2),
              ),
              child: Row(
                children: <Widget>[
                  Transform.scale(
                    scale: 1.4,
                    child: Checkbox(
                      value: accepted,
                      onChanged: (bool? value) => onChanged(value ?? false),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      side: BorderSide(color: accent, width: 2),
                      activeColor: p.ok,
                      checkColor: p.background,
                    ),
                  ),
                  const SizedBox(width: Insets.md),
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
