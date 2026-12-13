import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/l10n/app_localizations.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/l10n/dating_strings.dart';
import '../../core/l10n/qa_strings.dart';
import '../../core/theme/palette.dart';
import '../../core/theme/tokens.dart';
import '../../domain/entities/user_profile.dart';
import '../../state/app_scope.dart';
import '../../state/photo_cache.dart';
import '../../state/session_controller.dart';
import '../components/common.dart';
import '../components/up_buttons.dart';
import '../components/up_chip.dart';
import '../components/up_photo.dart';
import '../components/up_scaffold.dart';
import '../navigation/routes.dart';

class PhotosSetupScreen extends StatefulWidget {
  const PhotosSetupScreen({super.key});

  @override
  State<PhotosSetupScreen> createState() => _PhotosSetupScreenState();
}

class _PhotosSetupScreenState extends State<PhotosSetupScreen> {
  final ImagePicker _picker = ImagePicker();
  bool _busy = false;

  bool get _onboarding =>
      ModalRoute.of(context)?.settings.arguments == Routes.onboarding;

  /// "Continue". Editing from "Me": back. Signing up: at least one photo,
  /// then the face check — offered, not forced (Avi, 13.12.2026: "with the
  /// face check, but if it does not work, let them through"). Whatever
  /// happens there, sign-up ends on the short guide and then the app. The
  /// server gives a new account 48 hours to pass.
  Future<void> _continue(int photoCount) async {
    final NavigatorState navigator = Navigator.of(context);
    if (!_onboarding) {
      navigator.pop();
      return;
    }
    final AppStrings s = context.strings;
    if (photoCount == 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.quickPhotoNeeded)));
      return;
    }
    final bool? verifyNow = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheet) => SafeArea(
        child: Padding(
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
              Icon(Icons.face_retouching_natural_rounded,
                  size: 40, color: sheet.palette.cyan),
              const SizedBox(height: Insets.sm),
              Text(
                s.quickVerifyTitle,
                textAlign: TextAlign.center,
                style: Theme.of(sheet)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: Insets.md),
              Text(s.quickVerifyBody,
                  style: Theme.of(sheet).textTheme.bodyLarge),
              const SizedBox(height: Insets.lg),
              UpButton(
                label: s.quickVerifyNow,
                icon: Icons.photo_camera_front_rounded,
                onPressed: () => Navigator.of(sheet).pop(true),
              ),
              const SizedBox(height: Insets.sm),
              UpButton(
                label: s.quickVerifyLater,
                style: UpButtonStyle.quiet,
                onPressed: () => Navigator.of(sheet).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
    if (verifyNow == null || !mounted) {
      return;
    }
    if (verifyNow) {
      // Pass, review or fail — all three continue into the app.
      await navigator.pushNamed(Routes.verify);
    }
    if (!mounted) {
      return;
    }
    await navigator.pushNamedAndRemoveUntil(
      Routes.howItWorks,
      (Route<dynamic> r) => false,
    );
  }

  /// Picks a photo and uploads it.
  ///
  /// The downscale happens in the picker rather than after: 1440px on the long
  /// edge at quality 85 is more than any screen in the app can show, and it
  /// turns a 6 MB camera JPEG into a few hundred kilobytes before it ever
  /// touches the uplink. On a phone tethered to a laptop over a tunnel, that
  /// is the difference between instant and a spinner.
  /// Camera or gallery — asked each time, because both are normal: a photo
  /// taken right now, or a good one from last summer. Either way, the server
  /// checks it is the verified face before anyone else can see it.
  Future<void> _chooseSource() async {
    final AppStrings s = context.strings;
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: Text(s.takePhoto),
              onTap: () => Navigator.of(context).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: Text(s.chooseFromGallery),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null) {
      await _pick(source);
    }
  }

  /// A filled slot: make it the main photo, or delete it.
  Future<void> _photoOptions(String key, bool isMain) async {
    final AppStrings s = context.strings;
    final SessionController session = context.session;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final String? action = await showModalBottomSheet<String>(
      context: context,
      builder: (BuildContext context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (!isMain && !session.draftProfile.isPhotoHidden(key))
              ListTile(
                leading: const Icon(Icons.star_rounded),
                title: Text(s.makeMain),
                onTap: () => Navigator.of(context).pop('main'),
              ),
            if (session.draftProfile.photoChecks[key] == 'rejected')
              ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: Text(s.photoRejectedHint),
              ),
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: context.palette.danger),
              title: Text(s.deletePhoto),
              onTap: () => Navigator.of(context).pop('delete'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) {
      return;
    }
    if (action == 'delete') {
      await _remove(key);
    } else if (action == 'main') {
      setState(() => _busy = true);
      final bool ok = await session.setPrimaryPhoto(key);
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      if (!ok) {
        messenger.showSnackBar(SnackBar(content: Text(session.errorMessage(s))));
      }
    }
  }

  Future<void> _pick(ImageSource source) async {
    final SessionController session = context.session;
    final PhotoCache cache = context.photos;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final AppStrings s = context.strings;
    final int room =
        UserProfile.maxPhotos - session.draftProfile.photoKeys.length;
    if (room <= 0) {
      return;
    }

    List<XFile> files = const <XFile>[];
    try {
      if (source == ImageSource.gallery && room > 1) {
        // Several at once: choosing four photos used to upload only the last
        // one ticked (test night, November 2026).
        files = await _picker.pickMultiImage(
          maxWidth: 1440,
          maxHeight: 1440,
          imageQuality: 85,
          limit: room,
        );
      } else {
        final XFile? one = await _picker.pickImage(
          source: source,
          preferredCameraDevice: CameraDevice.front,
          maxWidth: 1440,
          maxHeight: 1440,
          imageQuality: 85,
        );
        files = one == null ? const <XFile>[] : <XFile>[one];
      }
    } on Exception {
      // A picker that will not open (no gallery app, permission withdrawn) is
      // not a crash — it is a photo that did not get added.
      files = const <XFile>[];
    }
    if (files.isEmpty || !mounted) {
      return;
    }

    setState(() => _busy = true);
    String? failure;
    // One after another, in the order chosen: the server keeps the order and
    // the first becomes the main photo on an empty profile.
    for (final XFile file in files.take(room)) {
      final Uint8List bytes = await file.readAsBytes();
      final String? key = await session.addPhoto(bytes);
      if (!mounted) {
        return;
      }
      if (key == null) {
        failure = session.errorMessage(s);
        continue;
      }
      // Show it from the bytes already in hand rather than downloading back
      // the picture the person just chose.
      cache.remember(key, bytes);
    }
    setState(() => _busy = false);
    if (failure != null) {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    }
  }

  Future<void> _makeMain(String key) async {
    final SessionController session = context.session;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final AppStrings s = context.strings;
    setState(() => _busy = true);
    final bool ok = await session.setPrimaryPhoto(key);
    if (!mounted) {
      return;
    }
    setState(() => _busy = false);
    if (!ok) {
      messenger.showSnackBar(SnackBar(content: Text(session.errorMessage(s))));
    }
  }

  Future<void> _remove(String key) async {
    final SessionController session = context.session;
    final PhotoCache cache = context.photos;
    setState(() => _busy = true);
    await session.removePhoto(key);
    cache.forget(key);
    if (mounted) {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings s = context.strings;
    final SessionController session = context.session;

    return UpScaffold(
      child: ListenableBuilder(
        listenable: session,
        builder: (BuildContext context, Widget? _) {
          final UserProfile profile = session.draftProfile;
          final String initial = profile.firstName.isEmpty
              ? 'U'
              : profile.firstName.substring(0, 1);
          final List<String> keys = profile.photoKeys;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              UpTopBar(onBack: () => Navigator.of(context).pop()),
              Text(s.photosTitle,
                  style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: Insets.sm),
              Text(_onboarding ? s.quickPhotoHint : s.photosFourBody,
                  style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: Insets.xl),
              Expanded(
                child: GridView.builder(
                  itemCount: UserProfile.maxPhotos,
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: Insets.md,
                    mainAxisSpacing: Insets.md,
                    childAspectRatio: 3 / 4,
                  ),
                  itemBuilder: (BuildContext context, int index) {
                    if (index < keys.length) {
                      final String? check = profile.photoChecks[keys[index]];
                      return _FilledSlot(
                        photoKey: keys[index],
                        seed: index,
                        initial: initial,
                        isMain: index == 0,
                        mainLabel: s.mainPhoto,
                        removeLabel: s.removePhoto,
                        status: check == 'review'
                            ? s.photoInReview
                            : check == 'rejected'
                                ? s.photoRejected
                                : null,
                        onTap: _busy
                            ? null
                            : () => _photoOptions(keys[index], index == 0),
                        onRemove: _busy ? null : () => _remove(keys[index]),
                        onMakeMain: _busy ||
                                index == 0 ||
                                profile.isPhotoHidden(keys[index])
                            ? null
                            : () => _makeMain(keys[index]),
                      );
                    }
                    if (index > keys.length) {
                      // Only one empty slot is offered at a time. A grid of six
                      // identical dashed boxes reads as six things to do.
                      return const SizedBox.shrink();
                    }
                    return _EmptySlot(
                      label: _busy ? s.uploading : s.addPhoto,
                      onTap: _busy ? null : _chooseSource,
                    );
                  },
                ),
              ),
              if (keys.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: Insets.sm),
                  child: Text(
                    s.addPhotosHint,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              const SizedBox(height: Insets.lg),
              if (keys.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: Insets.sm),
                  child: Text(
                    s.photosNoneYet,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              UpButton(
                label: s.cont,
                onPressed: _busy ? null : () => _continue(keys.length),
              ),
              const SizedBox(height: Insets.lg),
            ],
          );
        },
      ),
    );
  }
}

class _FilledSlot extends StatelessWidget {
  const _FilledSlot({
    required this.photoKey,
    required this.seed,
    required this.initial,
    required this.isMain,
    required this.mainLabel,
    required this.removeLabel,
    required this.onRemove,
    this.status,
    this.onTap,
    this.onMakeMain,
  });

  /// The star on a photo that is not the main one. Null hides it.
  final VoidCallback? onMakeMain;

  /// "In review" / "No match · hidden", when the face check said so.
  final String? status;
  final VoidCallback? onTap;

  final String photoKey;
  final int seed;
  final String initial;
  final bool isMain;
  final String mainLabel;
  final String removeLabel;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: GestureDetector(
            onTap: onTap,
            child: Opacity(
              opacity: status == null ? 1 : 0.55,
              child: UpPhoto(photoKey: photoKey, seed: seed, initial: initial),
            ),
          ),
        ),
        if (status != null)
          PositionedDirectional(
            start: Insets.sm,
            end: Insets.sm,
            bottom: Insets.sm,
            child: UpTag(label: status!),
          ),
        if (isMain)
          PositionedDirectional(
            top: Insets.sm,
            start: Insets.sm,
            child: UpTag(label: '⭐ $mainLabel', emphasized: true),
          )
        else if (onMakeMain != null)
          PositionedDirectional(
            top: Insets.xs,
            start: Insets.xs,
            child: IconButton(
              onPressed: onMakeMain,
              tooltip: mainLabel,
              iconSize: 20,
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                backgroundColor: const Color(0x99000000),
                foregroundColor: const Color(0xFFFFD54F),
              ),
              icon: const Icon(Icons.star_border_rounded),
            ),
          ),
        PositionedDirectional(
          top: Insets.xs,
          end: Insets.xs,
          child: Semantics(
            label: removeLabel,
            button: true,
            child: IconButton(
              onPressed: onRemove,
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              style: IconButton.styleFrom(
                backgroundColor: const Color(0x99000000),
                foregroundColor: const Color(0xFFFFFFFF),
              ),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ),
      ],
    );
  }
}

class _EmptySlot extends StatelessWidget {
  const _EmptySlot({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final UpPalette p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.md),
      child: DottedBorderBox(
        color: p.line,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.add_rounded, color: p.dim, size: 22),
              const SizedBox(height: Insets.xs),
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: p.dim, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dashed outline without pulling in a package for it.
class DottedBorderBox extends StatelessWidget {
  const DottedBorderBox({
    required this.color,
    required this.child,
    super.key,
  });

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(color: color),
      child: child,
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final RRect rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(Radii.md),
    );
    final Path path = Path()..addRRect(rect);

    const double dash = 6;
    const double gap = 5;
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final double end = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance = end + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color;
}
