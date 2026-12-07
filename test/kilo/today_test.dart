import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/dbo/app_theme_dbo.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_slot_dbo.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';

final _meal = MealEntity(
  code: null,
  name: 'Toast',
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: 100,
  servingUnit: 'g',
  servingSize: null,
  nutriments: const MealNutrimentsEntity(
    energyKcal100: 200,
    carbohydrates100: 40,
    fat100: 2,
    proteins100: 6,
    sugars100: null,
    saturatedFat100: null,
    fiber100: null,
  ),
  source: MealSourceEntity.custom,
);

IntakeEntity _intake(IntakeTypeEntity type, {String? slot, double g = 100}) =>
    IntakeEntity(
      id: '$type-$slot-$g',
      unit: 'g',
      amount: g,
      type: type,
      meal: _meal,
      dateTime: DateTime(2026, 11, 26, 8),
      mealSlotId: slot,
    );

ConfigDBO _config() => ConfigDBO(false, true, false, AppThemeDBO.system);

void main() {
  group('meal slots', () {
    test('defaults are the five meals of the design, shares sum to 100', () {
      final names = MealSlotEntity.defaults.map((s) => s.name).toList();
      expect(names, ['Breakfast', 'Lunch', 'Pre-workout', 'Dinner', 'Snacks']);
      expect(
        MealSlotEntity.defaults.fold<int>(0, (s, m) => s + m.shareOfDayPct),
        100,
      );
    });

    test('a slot goal is its share of the day', () {
      final lunch = MealSlotEntity.defaults[1];
      expect(lunch.kcalGoal(2200), 660);
      expect(MealSlotEntity.defaults[2].kcalGoal(2200), 220);
    });

    test('an intake with no slot belongs to its type default slot', () {
      expect(_intake(IntakeTypeEntity.lunch).slotId, 'lunch');
      expect(_intake(IntakeTypeEntity.snack).slotId, 'snack');
      expect(
        _intake(IntakeTypeEntity.snack, slot: 'pre-workout').slotId,
        'pre-workout',
      );
    });

    test('the slot id survives a round trip through Hive objects', () {
      final i = _intake(IntakeTypeEntity.snack, slot: 'pre-workout');
      final back = IntakeEntity.fromIntakeDBO(IntakeDBO.fromIntakeEntity(i));
      expect(back.mealSlotId, 'pre-workout');
    });

    test('config without slots falls back to the defaults', () {
      final c = ConfigEntity.fromConfigDBO(_config());
      expect(c.mealSlots, MealSlotEntity.defaults);
    });

    test('stored slots are read in their order', () {
      final dbo = _config()
        ..mealSlots = [
          MealSlotDBO(
            id: 'b',
            name: 'Second',
            order: 1,
            shareOfDayPct: 50,
            legacyType: IntakeTypeDBO.lunch,
          ),
          MealSlotDBO(
            id: 'a',
            name: 'First',
            order: 0,
            shareOfDayPct: 50,
            legacyType: IntakeTypeDBO.breakfast,
          ),
        ];
      final c = ConfigEntity.fromConfigDBO(dbo);
      expect(c.mealSlots.map((s) => s.name), ['First', 'Second']);
    });
  });

  group('Today sections', () {
    test('progress photos are hidden by default, the rest shown', () {
      final c = ConfigEntity.fromConfigDBO(_config());
      expect(c.isTodaySectionVisible('photos'), isFalse);
      expect(c.isTodaySectionVisible('meals'), isTrue);
      expect(c.showFoodPhotos, isTrue);
    });

    test('a stored order keeps its order and gains new sections', () {
      final dbo = _config()..todaySectionOrder = ['note', 'meals', 'gone'];
      final order = ConfigEntity.fromConfigDBO(dbo).todaySectionOrder;
      expect(order.take(2), ['note', 'meals']);
      expect(order, isNot(contains('gone')));
      expect(order.toSet(), ConfigEntity.todaySectionIds.toSet());
    });
  });

  group('TodayMeal and TodayData', () {
    test('a meal sums its foods', () {
      final m = TodayMeal(
        slot: MealSlotEntity.defaults.first,
        kcalGoal: 550,
        intakes: [
          _intake(IntakeTypeEntity.breakfast),
          _intake(IntakeTypeEntity.breakfast, g: 50),
        ],
      );
      expect(m.kcal, 300);
      expect(m.carbs, 60);
    });

    TodayData data(String name) => TodayData(
      day: DateTime(2026, 11, 26),
      kcalGoal: 2200,
      carbsGoal: 220,
      proteinGoal: 165,
      fatGoal: 73,
      meals: [
        TodayMeal(
          slot: MealSlotEntity.defaults.first,
          kcalGoal: 550,
          intakes: [_intake(IntakeTypeEntity.breakfast, g: 1200)],
        ),
      ],
      waterMl: 0,
      waterGoalMl: 2500,
      waterEntries: const [],
      weightKg: null,
      weightChangeWeekKg: null,
      fibreG: 0,
      fibreGoalG: 30,
      sodiumG: 0,
      sodiumGoalG: 2.3,
      note: null,
      profileName: name,
      profileImagePath: null,
      weekFractions: const {},
      sectionOrder: ConfigEntity.todaySectionIds,
      sectionVisible: const {},
      showFoodPhotos: true,
    );

    test('calories left goes negative when over goal', () {
      expect(data('Alex').eaten, 2400);
      expect(data('Alex').left, -200);
    });

    test('initials come from the profile name', () {
      expect(data('Alex Demo').initials, 'AD');
      expect(data('marco').initials, 'M');
      expect(data('').initials, 'Me');
    });
  });
}
