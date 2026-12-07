import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/saved_meal_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/saved_meal_dbo.dart';
import 'package:opennutritracker/core/data/repository/saved_meal_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';

import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_test_setup.dart';

FoodToLog _food(String name, double kcal100, double grams) => FoodToLog(
  meal: MealEntity.fromMealDBO(
    MealDBO(
      code: name,
      name: name,
      brands: null,
      thumbnailImageUrl: null,
      mainImageUrl: null,
      url: null,
      mealQuantity: '100',
      mealUnit: 'g',
      servingQuantity: null,
      servingUnit: 'g',
      servingSize: null,
      nutriments: MealNutrimentsDBO(
        energyKcal100: kcal100,
        carbohydrates100: null,
        fat100: null,
        proteins100: null,
        sugars100: null,
        saturatedFat100: null,
        fiber100: null,
      ),
      source: MealSourceDBO.custom,
    ),
  ),
  unit: 'g',
  amount: grams,
);

void main() {
  group('SavedMealRepository', () {
    late Box<SavedMealDBO> box;
    late SavedMealRepository repo;

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      Hive.init('.');
      registerHiveAdaptersOnce();
    });

    setUp(() async {
      box = await Hive.openBox<SavedMealDBO>(
        'saved_meal_test_${DateTime.now().microsecondsSinceEpoch}',
      );
      repo = SavedMealRepository(
        SavedMealDataSource(FakeHiveDBProvider(savedMealBox: box)),
      );
    });

    tearDown(() async => box.deleteFromDisk());

    test('saves and lists a meal with its foods and total kcal', () async {
      await repo.save('Usual breakfast', [
        _food('Oats', 380, 60),
        _food('Milk', 50, 200),
      ]);
      final all = repo.getAll();
      expect(all, hasLength(1));
      expect(all.single.name, 'Usual breakfast');
      expect(all.single.items, hasLength(2));
      expect(all.single.totalKcal, closeTo(228 + 100, 0.01));
      expect(all.single.toFoodsToLog().first.amount, 60);
    });

    test('rename keeps the foods', () async {
      final m = await repo.save('A', [_food('Oats', 380, 60)]);
      await repo.rename(m.id, ' B ');
      expect(repo.getById(m.id)!.name, 'B');
      expect(repo.getById(m.id)!.items, hasLength(1));
    });

    test('delete hides the meal; restore brings it back', () async {
      final m = await repo.save('A', [_food('Oats', 380, 60)]);
      await repo.delete(m.id);
      expect(repo.getAll(), isEmpty);
      expect(box.length, 1, reason: 'tombstone kept');
      await repo.restore(m.id);
      expect(repo.getAll(), hasLength(1));
    });
  });
}
