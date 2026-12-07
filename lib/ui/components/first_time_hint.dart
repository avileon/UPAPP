import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/l10n/guide_strings.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';

/// A short "what is this screen" line, shown until the person taps "got it".
///
/// Remembered per device under `up.hint.<id>`. Until the store answers it
/// shows nothing, so a returning person never sees it flash.
class FirstTimeHint extends StatefulWidget {
  const FirstTimeHint({
    required this.id,
    required this.text,
    this.icon = Icons.lightbulb_outline_rounded,
    this.margin = const EdgeInsets.only(bottom: Insets.md),
    super.key,
  });

  final String id;
  final String text;
  final IconData icon;
  final EdgeInsetsGeometry margin;

  /// Clears every hint, so they show again (settings / testing).
  static Future<void> resetAll() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      for (final String key in prefs.getKeys().toList()) {
        if (key.startsWith(_prefix)) {
          await prefs.remove(key);
        }
      }
    } catch (_) {}
  }

  static const String _prefix = 'up.hint.';

  @override
  State<FirstTimeHint> createState() => _FirstTimeHintState();
}

class _FirstTimeHintState extends State<FirstTimeHint> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool seen =
          prefs.getBool('${FirstTimeHint._prefix}${widget.id}') ?? false;
      if (mounted && !seen) {
        setState(() => _show = true);
      }
    } catch (_) {
      // No store, no hint — never block the screen over it.
    }
  }

  Future<void> _dismiss() async {
    setState(() => _show = false);
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool('${FirstTimeHint._prefix}${widget.id}', true);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final UpPalette p = context.palette;
    return AnimatedSize(
      duration: Motion.normal,
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: !_show
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: widget.margin,
              child: Container(
                padding: const EdgeInsetsDirectional.fromSTEB(
                    Insets.md, Insets.md, Insets.sm, Insets.sm),
                decoration: BoxDecoration(
                  color: p.surfaceHigh,
                  borderRadius: BorderRadius.circular(Radii.md),
                  border: Border.all(color: p.amber.withValues(alpha: 0.45)),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: p.amber.withValues(alpha: 0.18),
                      blurRadius: 18,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Icon(widget.icon, size: 20, color: p.amber),
                        const SizedBox(width: Insets.sm),
                        Expanded(
                          child: Text(
                            widget.text,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(height: 1.4, color: p.foreground),
                          ),
                        ),
                      ],
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        onPressed: _dismiss,
                        child: Text(
                          context.strings.hintGotIt,
                          style: TextStyle(
                            color: p.amber,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
