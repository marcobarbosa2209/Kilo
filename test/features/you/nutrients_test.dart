import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/you/domain/nutrients.dart';

/// Convenience builder for a `MealEntity` carrying a specific micronutrient
/// profile. All fields default to zero so each test only has to spell out
/// the nutrients it cares about.
MealEntity _meal({
  double? fiber,
  double? sodium,
  double? saturatedFat,
  double? sugars,
  double? calcium,
  double? iron,
  double? potassium,
  double? vitaminD,
  double? vitaminB12,
  double? magnesium,
}) {
  return MealEntity(
    code: 'test',
    name: 'test meal',
    url: null,
    mealQuantity: null,
    mealUnit: 'g',
    servingQuantity: null,
    servingUnit: 'g',
    servingSize: null,
    source: MealSourceEntity.custom,
    nutriments: MealNutrimentsEntity(
      energyKcal100: 100,
      carbohydrates100: 0,
      fat100: 0,
      proteins100: 0,
      sugars100: sugars,
      saturatedFat100: saturatedFat,
      fiber100: fiber,
      sodium100: sodium,
      potassium100: potassium,
      magnesium100: magnesium,
      calcium100: calcium,
      iron100: iron,
      vitaminD100: vitaminD,
      vitaminB12100: vitaminB12,
    ),
  );
}

IntakeEntity _intake({
  required double amountGrams,
  required MealEntity meal,
  DateTime? at,
}) {
  return IntakeEntity(
    id: 'i-${meal.code}-${amountGrams.toString()}',
    unit: 'g',
    amount: amountGrams,
    type: IntakeTypeEntity.breakfast,
    meal: meal,
    dateTime: at ?? DateTime(2026, 1, 1),
  );
}

TrackedDayEntity _day(DateTime d, {double? fibre, double? sodium}) =>
    TrackedDayEntity(
      day: d,
      calorieGoal: 2000,
      caloriesTracked: 0,
      fibreGoal: fibre,
      sodiumGoal: sodium,
    );

void main() {
  group('NutrientTotals', () {
    test('sums amount x per-100 over the foods that have a value', () {
      final t = NutrientTotals.fromIntakes([
        _intake(amountGrams: 200, meal: _meal(fiber: 5, sodium: 100)),
        _intake(amountGrams: 50, meal: _meal(fiber: 10)),
      ]);
      expect(t.of(Nutrient.fibre), closeTo(15, 1e-9));
      expect(t.of(Nutrient.sodium), closeTo(200, 1e-9));
    });

    test('a nutrient no food carries is absent', () {
      final t = NutrientTotals.fromIntakes([
        _intake(amountGrams: 100, meal: _meal(fiber: 3)),
      ]);
      expect(t.has(Nutrient.fibre), isTrue);
      expect(t.has(Nutrient.iron), isFalse);
      expect(NutrientTotals.fromIntakes(const []).isEmpty, isTrue);
    });

    test('weekly divides by seven', () {
      final t = NutrientTotals.fromIntakes([
        _intake(amountGrams: 100, meal: _meal(sugars: 14)),
      ], weekly: true);
      expect(t.of(Nutrient.sugar), closeTo(2, 1e-9));
    });

    test('sodium and potassium display in grams', () {
      expect(Nutrient.sodium.toDisplay(900), closeTo(0.9, 1e-9));
      expect(Nutrient.sodium.fromDisplay(2.3), closeTo(2300, 1e-9));
      expect(Nutrient.calcium.toDisplay(620), 620);
    });
  });

  group('NutrientReferences', () {
    test('uses the default when no goal is set', () {
      final r = NutrientReferences.resolve();
      expect(r[Nutrient.fibre], 30);
      expect(r[Nutrient.sugar], 50);
      expect(r[Nutrient.sodium], 2300);
      expect(r[Nutrient.iron], 14);
      expect(r[Nutrient.magnesium], 355);
    });

    test('prefers the goal set on the day, and gender-aware iron', () {
      final user = UserEntity(
        birthday: DateTime(1990),
        heightCM: 180,
        weightKG: 80,
        gender: UserGenderEntity.male,
        goal: UserWeightGoalEntity.maintainWeight,
        pal: UserPALEntity.active,
      );
      final r = NutrientReferences.resolve(
        goalDay: _day(DateTime(2026, 11, 20), fibre: 25),
        user: user,
      );
      expect(r[Nutrient.fibre], 25);
      expect(r[Nutrient.iron], 8);
    });

    test('a goal holds going forward, never backward', () {
      final days = [
        _day(DateTime(2026, 11, 10), fibre: 20),
        _day(DateTime(2026, 11, 20), fibre: 35),
        _day(DateTime(2026, 11, 22)),
      ];
      expect(
        NutrientReferences.pickGoalDay(days, DateTime(2026, 11, 25))?.fibreGoal,
        35,
      );
      expect(
        NutrientReferences.pickGoalDay(days, DateTime(2026, 11, 15))?.fibreGoal,
        20,
      );
      expect(
        NutrientReferences.pickGoalDay(days, DateTime(2026, 11, 1)),
        isNull,
      );
    });
  });
}
