import 'dart:async';

import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/progress/data/progress_photo_dbo.dart';

/// Kilo: progress photos of the active profile. Deleting is soft (so Undo
/// and sync work); the image file stays until the record is purged.
class ProgressPhotoRepository {
  final HiveDBProvider _hive;
  final _changes = StreamController<void>.broadcast();

  ProgressPhotoRepository(this._hive);

  /// Fires after any write, so screens can reload.
  Stream<void> get changes => _changes.stream;

  /// Photos not deleted, newest first.
  List<ProgressPhotoDBO> photos() =>
      [
        for (final p in _hive.progressPhotoBox.values)
          if (p.deletedAt == null) p,
      ]..sort((a, b) {
        final c = b.takenOn.compareTo(a.takenOn);
        return c != 0 ? c : b.updatedAt.compareTo(a.updatedAt);
      });

  ProgressPhotoDBO? latest() => photos().firstOrNull;

  Future<void> save(ProgressPhotoDBO photo) async {
    photo.updatedAt = DateTime.now();
    await _hive.progressPhotoBox.put(photo.id, photo);
    _changes.add(null);
  }

  Future<void> delete(String id) async {
    final p = _hive.progressPhotoBox.get(id);
    if (p == null) return;
    p.deletedAt = DateTime.now();
    p.updatedAt = p.deletedAt!;
    await _hive.progressPhotoBox.put(id, p);
    _changes.add(null);
  }

  Future<void> restore(String id) async {
    final p = _hive.progressPhotoBox.get(id);
    if (p == null) return;
    p.deletedAt = null;
    p.updatedAt = DateTime.now();
    await _hive.progressPhotoBox.put(id, p);
    _changes.add(null);
  }
}
