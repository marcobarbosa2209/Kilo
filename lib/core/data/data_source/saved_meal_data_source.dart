import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:opennutritracker/core/data/dbo/saved_meal_dbo.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';

class SavedMealDataSource {
  final HiveDBProvider _db;

  SavedMealDataSource(this._db);

  Box<SavedMealDBO> get _box => _db.savedMealBox;

  /// Upsert by stable id.
  Future<void> save(SavedMealDBO meal) async {
    final existing = _box.values.cast<SavedMealDBO?>().firstWhere(
      (m) => m?.id == meal.id,
      orElse: () => null,
    );
    if (existing != null) {
      await _box.put(existing.key, meal);
    } else {
      await _box.add(meal);
    }
  }

  /// Every row, tombstones included (export, sync).
  List<SavedMealDBO> getAll() => _box.values.toList();

  SavedMealDBO? getById(String id) {
    for (final m in _box.values) {
      if (m.id == id) return m;
    }
    return null;
  }

  Stream<void> watch() => _box.watch().map((_) {});
}
