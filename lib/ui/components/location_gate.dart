import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/l10n/error_text.dart';
import '../../core/l10n/qa_strings.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../data/device/device_info.dart';
import '../../data/location/location_service.dart';
import '../../domain/entities/geo_fix.dart';
import '../../state/app_scope.dart';
import 'up_buttons.dart';

/// Every place that needs the phone's location goes through here.
///
/// QA, December 2026: someone who had once blocked location in the browser
/// got "location access is needed" and a retry that did nothing — a browser
/// never asks twice. Now:
///
/// 1. The first time, a short "why" before the browser's own prompt, so fewer
///    people press "Block" by reflex.
/// 2. Blocked or switched off: a sheet with the steps for *this* browser, and
///    "done — try again".
///
/// Returns null when there is no fix; the person has already been told why.
class LocationGate {
  const LocationGate._();

  static const String _explainedKey = 'up.location.explained';

  static Future<GeoFix?> fix(BuildContext context) async {
    final LocationService location = context.location;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final AppStrings s = context.strings;

    if (!await _explained()) {
      if (!context.mounted) {
        return null;
      }
      final bool? ok = await _explain(context);
      if (ok != true) {
        return null;
      }
      await _markExplained();
    }

    bool retried = false;
    while (true) {
      try {
        return await location.currentFix();
      } on LocationException catch (error) {
        final bool needsSettings =
            error.code == 'location_blocked' || error.code == 'location_off';
        if (!needsSettings || !context.mounted) {
          messenger.showSnackBar(
            SnackBar(content: Text(errorText(s, error.code))),
          );
          return null;
        }
        if (retried) {
          messenger.showSnackBar(SnackBar(content: Text(s.locStillBlocked)));
        }
        final bool? again = await _help(context, off: error.code == 'location_off');
        if (again != true || !context.mounted) {
          return null;
        }
        retried = true;
      }
    }
  }

  static Future<bool> _explained() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_explainedKey) ?? false;
    } catch (_) {
      return true;
    }
  }

  static Future<void> _markExplained() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_explainedKey, true);
    } catch (_) {}
  }

  static Future<bool?> _explain(BuildContext context) {
    final AppStrings s = context.strings;
    final UpPalette p = context.palette;
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheet) => _Sheet(
        icon: Icons.location_on_rounded,
        iconColor: p.cyan,
        title: s.locWhyTitle,
        body: Text(s.locWhyBody, style: Theme.of(sheet).textTheme.bodyLarge),
        primary: s.locWhyOk,
        secondary: s.locCancel,
      ),
    );
  }

  static Future<bool?> _help(BuildContext context, {required bool off}) {
    final AppStrings s = context.strings;
    final UpPalette p = context.palette;
    final List<String> steps = off ? s.locOffSteps : s.locSteps(browserKind());
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheet) {
        final TextTheme text = Theme.of(sheet).textTheme;
        return _Sheet(
          icon: Icons.location_off_rounded,
          iconColor: p.amber,
          title: off ? s.locOffTitle : s.locBlockedTitle,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(off ? s.locOffLead : s.locBlockedLead, style: text.bodyLarge),
              const SizedBox(height: Insets.md),
              for (int i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: Insets.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      CircleAvatar(
                        radius: 12,
                        backgroundColor: p.amber,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            color: p.onAmber,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: Insets.sm),
                      Expanded(child: Text(steps[i], style: text.bodyMedium)),
                    ],
                  ),
                ),
            ],
          ),
          primary: s.locRetry,
          secondary: s.locCancel,
        );
      },
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.body,
    required this.primary,
    required this.secondary,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final Widget body;
  final String primary;
  final String secondary;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          Insets.screen,
          Insets.lg,
          Insets.screen,
          Insets.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Icon(icon, color: iconColor, size: 40),
            const SizedBox(height: Insets.sm),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: Insets.md),
            body,
            const SizedBox(height: Insets.lg),
            UpButton(
              label: primary,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: Insets.sm),
            UpButton(
              label: secondary,
              style: UpButtonStyle.quiet,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}
