import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/presentation/widgets/media_source_sheet.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/clips/data/clip_service.dart';
import 'package:opennutritracker/features/clips/presentation/trim_clip_screen.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';

/// Kilo: every way into the clip screens. Record and trim share the route
/// name [flow] so saving can pop back to the screen that started them.
abstract final class ClipRoutes {
  static const flow = 'clip-flow';

  static Route<void> _route(Widget child) => MaterialPageRoute<void>(
    settings: const RouteSettings(name: flow),
    fullscreenDialog: true,
    builder: (_) => child,
  );

  /// Asks where the video comes from, then opens the trim screen; saving
  /// returns here. Nothing happens when the sheet is dismissed.
  static Future<void> record(BuildContext context, ClipTarget target) async {
    final path = await MediaSourceSheet.pick(context, MediaKind.video);
    if (path == null || !context.mounted) return;
    await Navigator.of(
      context,
    ).push(_route(TrimClipScreen(target: target, path: path)));
  }

  /// "Record again": a new video replaces the current trim screen; dismissing
  /// keeps it.
  static Future<void> recordReplacing(
    BuildContext context,
    ClipTarget target,
  ) async {
    final path = await MediaSourceSheet.pick(context, MediaKind.video);
    if (path == null || !context.mounted) return;
    await Navigator.of(
      context,
    ).pushReplacement(_route(TrimClipScreen(target: target, path: path)));
  }

  static Future<void> trimReplacing(
    BuildContext context,
    ClipTarget target,
    String path,
  ) => Navigator.of(
    context,
  ).pushReplacement(_route(TrimClipScreen(target: target, path: path)));

  /// Pops every clip-flow screen.
  static void done(BuildContext context) =>
      Navigator.of(context).popUntil((r) => r.settings.name != flow);

  /// Plays a stored clip in the standard iOS player (scrubbing, skip,
  /// share), with Done and Delete. True when it was deleted.
  static Future<bool> play(
    BuildContext context,
    String clipId, {
    String? title,
  }) async {
    if (ClipService.isPending(clipId)) {
      showKToast(context, 'Still saving this clip. Try again in a moment.');
      return false;
    }
    final overlay = Navigator.of(context, rootNavigator: true).context;
    final service = ClipService.fromLocator();
    final clip = locator<TrainRepository>().clip(clipId);
    final file = clip == null ? null : await service.file(clip);
    if (file == null || !await file.exists()) {
      if (overlay.mounted) {
        showKToast(overlay, 'This clip could not be opened.');
      }
      return false;
    }
    try {
      final r = await const MethodChannel(
        'kilo/clips',
      ).invokeMethod<String>('play', {'path': file.path, 'title': title});
      if (r != 'deleted') return false;
      await service.delete(clipId);
      if (overlay.mounted) showKToast(overlay, 'Clip deleted');
      return true;
    } on PlatformException {
      if (overlay.mounted) {
        showKToast(overlay, 'This clip could not be opened.');
      }
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
