import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/design/kilo.dart';

enum MediaKind { photo, video }

enum _Source { camera, library, file }

/// Kilo: the iOS-style source menu for a photo or a video. The camera and the
/// library are the system ones (tap to focus included); "Choose file" opens
/// the Files browser. Returns a local path, or null when dismissed.
abstract final class MediaSourceSheet {
  static final _log = Logger('MediaSourceSheet');
  static const _clips = MethodChannel('kilo/clips');

  /// Replaces the sheet and the pickers in widget tests, which have no
  /// platform channels.
  @visibleForTesting
  static Future<String?> Function(BuildContext context, MediaKind kind)?
  overridePick;

  static Future<String?> pick(BuildContext context, MediaKind kind) async {
    final override = overridePick;
    if (override != null) return override(context, kind);
    final video = kind == MediaKind.video;
    final source = await showKSheet<_Source>(
      context: context,
      title: video ? 'Add video' : 'Add photo',
      builder: (ctx) => KList(
        children: [
          KRow(
            lead: KLeadIcon(video ? KIcons.videoCamera : KIcons.camera),
            title: video ? 'Record video' : 'Take photo',
            chevron: true,
            semanticsId: 'media-source-camera',
            onTap: () => Navigator.of(ctx).pop(_Source.camera),
          ),
          KRow(
            lead: KLeadIcon(video ? KIcons.filmStrip : KIcons.images),
            title: video ? 'Video library' : 'Photo library',
            chevron: true,
            semanticsId: 'media-source-library',
            onTap: () => Navigator.of(ctx).pop(_Source.library),
          ),
          KRow(
            lead: const KLeadIcon(KIcons.folder),
            title: 'Choose file',
            chevron: true,
            semanticsId: 'media-source-file',
            onTap: () => Navigator.of(ctx).pop(_Source.file),
          ),
        ],
      ),
    );
    if (source == null || !context.mounted) return null;
    try {
      return await _open(source, video);
    } catch (e) {
      _log.info('Picker failed: ${e.runtimeType}');
      if (context.mounted && e is PlatformException && e.code == 'no_camera') {
        showKToast(context, 'This device has no camera.');
      } else if (context.mounted &&
          e is PlatformException &&
          e.code == 'denied') {
        showKToast(context, 'Camera access is off. Turn it on in Settings.');
      } else if (context.mounted) {
        showKToast(
          context,
          source == _Source.file
              ? 'Could not open that file.'
              : 'Could not open the ${source == _Source.camera ? 'camera' : 'library'}. '
                    'Check that Kilo may use it in Settings.',
        );
      }
      return null;
    }
  }

  static Future<String?> _open(_Source source, bool video) async {
    final picker = ImagePicker();
    switch (source) {
      case _Source.camera:
        // The clip camera is video only (no microphone), so music keeps
        // playing while he records; the system one always pauses it.
        if (video) return _clips.invokeMethod<String>('record');
        final f = await picker.pickImage(source: ImageSource.camera);
        return f?.path;
      case _Source.library:
        // Hands over the original file: no transcoding, a clone not a copy.
        if (video) return _clips.invokeMethod<String>('pickVideo');
        final f = await picker.pickImage(source: ImageSource.gallery);
        return f?.path;
      case _Source.file:
        final f = await FilePicker.pickFile(
          type: video ? FileType.video : FileType.image,
        );
        return f?.path;
    }
  }
}
