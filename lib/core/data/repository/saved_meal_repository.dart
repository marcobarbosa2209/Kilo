import 'package:opennutritracker/core/data/data_source/saved_meal_data_source.dart';
import 'package:opennutritracker/core/data/dbo/saved_meal_dbo.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';
import 'package:opennutritracker/features/saved_meals/domain/entity/saved_meal_entity.dart';

/// Saved meals: several foods logged in one tap. Deleting keeps a tombstone
/// (`deletedAt`); every read here skips tombstones.
class SavedMealRepository {
  final SavedMealDataSource _dataSource;

  SavedMealRepository(this._dataSource);

  /// Saves [foods] as a new meal called [name].
  Future<SavedMealEntity> save(String name, List<FoodToLog> foods) async {
    final now = DateTime.now();
    final meal = SavedMealEntity(
      id: IdGenerator.getUniqueID(),
      name: name.trim(),
      items: [
        for (final f in foods)
          SavedMealItemEntity(meal: f.meal, unit: f.unit, amount: f.amount),
      ],
      createdAt: now,
      updatedAt: now,
    );
    await _dataSource.save(meal.toDBO());
    return meal;
  }

  /// Live saved meals, newest first.
  List<SavedMealEntity> getAll() {
    final list = _dataSource
        .getAll()
        .where((m) => m.deletedAt == null)
        .map(SavedMealEntity.fromDBO)
        .toList();
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  SavedMealEntity? getById(String id) {
    final dbo = _dataSource.getById(id);
    return dbo == null || dbo.deletedAt != null
        ? null
        : SavedMealEntity.fromDBO(dbo);
  }

  Future<void> rename(String id, String name) async {
    final meal = getById(id);
    if (meal == null) return;
    await _dataSource.save(
      meal.copyWith(name: name.trim(), updatedAt: DateTime.now()).toDBO(),
    );
  }

  Future<void> delete(String id) async {
    final meal = getById(id);
    if (meal == null) return;
    final now = DateTime.now();
    await _dataSource.save(
      meal.copyWith(deletedAt: now, updatedAt: now).toDBO(),
    );
  }

  /// Put a deleted meal back (Undo).
  Future<void> restore(String id) async {
    final dbo = _dataSource.getById(id);
    if (dbo == null) return;
    await _dataSource.save(
      SavedMealDBO(
        id: dbo.id,
        name: dbo.name,
        items: dbo.items,
        createdAt: dbo.createdAt,
        updatedAt: DateTime.now(),
      ),
    );
  }

  Stream<void> watch() => _dataSource.watch();

  // Used by export / import.
  List<SavedMealDBO> getAllDBO() =>
      _dataSource.getAll().where((m) => m.deletedAt == null).toList();

  Future<void> addAllDBOs(List<SavedMealDBO> meals) async {
    for (final m in meals) {
      await _dataSource.save(m);
    }
  }
}
