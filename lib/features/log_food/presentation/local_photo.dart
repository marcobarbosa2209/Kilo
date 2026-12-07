import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:path_provider/path_provider.dart';

/// Kilo: a food's own photo. ONT stores a relative slug
/// (`meal_images/<id>.webp`); the file lives under the documents directory,
/// which only an async call can find. [warmUp] caches it once so screens
/// can build a [FileImage] synchronously.
abstract final class LocalPhoto {
  static String? _docs;

  static Future<void> warmUp() async {
    _docs ??= (await getApplicationDocumentsDirectory()).path;
  }

  /// The image for [slug] (relative slug or absolute path); null when none,
  /// or when [warmUp] has not finished yet.
  static ImageProvider? of(String? slug) {
    if (slug == null || slug.isEmpty) return null;
    if (slug.startsWith('/')) return FileImage(File(slug));
    final docs = _docs;
    return docs == null ? null : FileImage(File('$docs/$slug'));
  }

  /// Forget a decoded photo after its file was replaced or removed.
  static Future<void> evict(String slug) async {
    await warmUp();
    await FileImage(File('${_docs!}/$slug')).evict();
  }

  /// Bytes the stored photo should stay under (about 60 KB, with slack).
  static const targetBytes = 70 * 1024;

  /// Imports [sourcePath] as the photo of [ownerId] and shrinks it to about
  /// [targetBytes]. [UserImageStorage.importFrom] alone keeps 1024 px at
  /// quality 80, which is several hundred KB for a camera photo.
  static Future<String> import(String ownerId, String sourcePath) async {
    final slug = await UserImageStorage.importFrom(
      kind: UserImageKind.meal,
      ownerId: ownerId,
      sourcePath: sourcePath,
    );
    final path = await UserImageStorage.absolutePath(slug);
    final file = File(path);
    const steps = [(800, 70), (640, 60), (512, 50), (400, 45), (320, 40)];
    for (final (edge, quality) in steps) {
      if (await file.length() <= targetBytes) break;
      try {
        final bytes = await FlutterImageCompress.compressWithFile(
          path,
          format: CompressFormat.webp,
          quality: quality,
          minWidth: edge,
          minHeight: edge,
        );
        if (bytes == null) break;
        await file.writeAsBytes(bytes, flush: true);
      } catch (_) {
        break;
      }
    }
    await evict(slug);
    return slug;
  }
}
