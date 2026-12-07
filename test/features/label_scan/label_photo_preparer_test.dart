import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:opennutritracker/core/utils/ai_credential_storage.dart';
import 'package:opennutritracker/features/add_meal/domain/meal_photo_interpreter.dart';
import 'package:opennutritracker/features/label_scan/domain/label_photo_preparer.dart';

/// A noisy 3000x4000 frame with a solid red block where the label is.
Uint8List _synthetic() {
  final image = img.Image(width: 3000, height: 4000);
  var seed = 7;
  for (final p in image) {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    p
      ..r = seed & 255
      ..g = (seed >> 8) & 255
      ..b = (seed >> 16) & 255;
  }
  img.fillRect(
    image,
    x1: 600,
    y1: 1000,
    x2: 2400,
    y2: 3000,
    color: img.ColorRgb8(255, 0, 0),
  );
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

/// Stand-in for the platform encoder (no plugin channel in unit tests):
/// shortest edge to 1024, JPEG q80, the same contract.
Future<MealPhoto?> _fakeEncoder(String path, format) async {
  final decoded = img.decodeImage(File(path).readAsBytesSync())!;
  final scale =
      1024 / (decoded.width < decoded.height ? decoded.width : decoded.height);
  final out = scale < 1
      ? img.copyResize(decoded, width: (decoded.width * scale).round())
      : decoded;
  File(path).deleteSync();
  return MealPhoto(
    bytes: Uint8List.fromList(img.encodeJpg(out, quality: 80)),
    mediaType: 'image/jpeg',
  );
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('label_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('cropToJpeg keeps only the framed region', () {
    final out = LabelPhotoPreparer.cropToJpeg(
      _synthetic(),
      const CropRect(0.2, 0.25, 0.6, 0.5),
    )!;
    final cropped = img.decodeJpg(out)!;
    expect(cropped.width, 1800);
    expect(cropped.height, 2000);
    final centre = cropped.getPixel(900, 1000);
    expect(centre.r, greaterThan(230));
    expect(centre.g, lessThan(40));
  });

  test('crop then compress ends small and is a smaller image', () async {
    final source = File('${dir.path}/raw.jpg')..writeAsBytesSync(_synthetic());
    final preparer = LabelPhotoPreparer(
      encoder: _fakeEncoder,
      tempDir: () async => dir,
    );
    final photo = await preparer.prepare(
      source.path,
      const CropRect(0.2, 0.25, 0.6, 0.5),
      provider: AiProvider.anthropic,
    );
    expect(
      photo.bytes.length,
      lessThanOrEqualTo(LabelPhotoPreparer.maxSendBytes),
    );
    expect(photo.bytes.length, lessThan(source.lengthSync() ~/ 4));
    final sent = img.decodeJpg(photo.bytes)!;
    expect(sent.width < sent.height ? sent.width : sent.height, 1024);
  });

  test('refuses to send an oversize photo', () async {
    final source = File('${dir.path}/raw.jpg')..writeAsBytesSync(_synthetic());
    final preparer = LabelPhotoPreparer(
      encoder: (path, format) async => MealPhoto(
        bytes: Uint8List(LabelPhotoPreparer.maxSendBytes + 1),
        mediaType: 'image/webp',
      ),
      tempDir: () async => dir,
    );
    expect(
      preparer.prepare(
        source.path,
        const CropRect(0, 0, 1, 1),
        provider: AiProvider.openai,
      ),
      throwsA(isA<LabelPhotoTooLarge>()),
    );
  });

  test('an unreadable file is not sent', () async {
    final source = File('${dir.path}/raw.jpg')
      ..writeAsStringSync('not an image');
    final preparer = LabelPhotoPreparer(
      encoder: _fakeEncoder,
      tempDir: () async => dir,
    );
    expect(
      preparer.prepare(
        source.path,
        const CropRect(0, 0, 1, 1),
        provider: AiProvider.openai,
      ),
      throwsA(isA<LabelPhotoUnreadable>()),
    );
  });
}
