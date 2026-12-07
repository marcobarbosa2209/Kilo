import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/features/add_meal/domain/meal_photo_interpreter.dart';
import 'package:opennutritracker/features/add_meal/util/meal_photo_encoder.dart';

/// A fractional rectangle of the photo, 0..1 on both axes.
class CropRect {
  final double left;
  final double top;
  final double width;
  final double height;

  const CropRect(this.left, this.top, this.width, this.height);
}

class LabelPhotoTooLarge implements Exception {
  final int bytes;

  const LabelPhotoTooLarge(this.bytes);

  @override
  String toString() => 'LabelPhotoTooLarge($bytes bytes)';
}

class LabelPhotoUnreadable implements Exception {
  const LabelPhotoUnreadable();
}

typedef LabelPhotoEncoder =
    Future<MealPhoto?> Function(String path, MealPhotoFormat format);

/// Crops a photo to the on-screen frame, then compresses it with ONT's
/// encoder. This is the only way a label photo reaches a provider, and it
/// refuses anything over [maxSendBytes].
class LabelPhotoPreparer {
  /// Hard ceiling on what is sent. A cropped WebP q80 at 1024 px lands near
  /// 80 to 200 KB; this is the "never send the raw photo" tripwire.
  static const maxSendBytes = 300 * 1024;

  final LabelPhotoEncoder _encode;
  final Future<Directory> Function() _tempDir;

  LabelPhotoPreparer({
    LabelPhotoEncoder? encoder,
    Future<Directory> Function()? tempDir,
  }) : _encode =
           encoder ??
           ((path, format) =>
               MealPhotoEncoder.encodeAndDiscardSource(path, format: format)),
       _tempDir = tempDir ?? (() async => Directory.systemTemp);

  Future<MealPhoto> prepare(
    String sourcePath,
    CropRect crop, {
    required AiProvider provider,
  }) async {
    final bytes = await File(sourcePath).readAsBytes();
    final cropped = await Isolate.run(() => cropToJpeg(bytes, crop));
    if (cropped == null) throw const LabelPhotoUnreadable();

    final dir = await _tempDir();
    final file = File(
      '${dir.path}/label_crop_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await file.writeAsBytes(cropped, flush: true);

    // encodeAndDiscardSource deletes the cropped temp file.
    final photo = await _encode(
      file.path,
      MealPhotoFormat.forProvider(provider),
    );
    if (file.existsSync()) {
      try {
        file.deleteSync();
      } catch (_) {}
    }
    if (photo == null) throw const LabelPhotoUnreadable();
    if (photo.bytes.length > maxSendBytes) {
      throw LabelPhotoTooLarge(photo.bytes.length);
    }
    return photo;
  }

  /// Applies EXIF orientation, crops to [crop] and re-encodes as JPEG.
  /// Null when [bytes] is not an image.
  static Uint8List? cropToJpeg(Uint8List bytes, CropRect crop) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    final image = img.bakeOrientation(decoded);
    final x = (crop.left * image.width).round().clamp(0, image.width - 1);
    final y = (crop.top * image.height).round().clamp(0, image.height - 1);
    final w = (crop.width * image.width).round().clamp(1, image.width - x);
    final h = (crop.height * image.height).round().clamp(1, image.height - y);
    final out = img.copyCrop(image, x: x, y: y, width: w, height: h);
    return Uint8List.fromList(img.encodeJpg(out, quality: 92));
  }
}
