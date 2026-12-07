import 'package:opennutritracker/core/domain/entity/calories_profile_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/utils/calc/dri_reference.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';

/// The nutrients the Nutrients screen tracks, in display order.
///
/// Values are kept in the unit ONT stores them in ([storeUnit]): grams for
/// fibre, sugar and saturated fat; milligrams for sodium, potassium, calcium,
/// iron and magnesium; micrograms for vitamin D and B12. [displayScale]
/// converts that to the unit the screens show (sodium and potassium in g).
enum Nutrient {
  fibre(
    key: 'fiber',
    label: 'Fibre',
    storeUnit: 'g',
    displayUnit: 'g',
    displayScale: 1,
    isLimit: false,
    fallbackGoal: 30,
  ),
  sugar(
    key: 'sugar',
    label: 'Sugar',
    storeUnit: 'g',
    displayUnit: 'g',
    displayScale: 1,
    isLimit: true,
    fallbackGoal: 50,
  ),
  satFat(
    key: 'saturated_fat',
    label: 'Saturated fat',
    storeUnit: 'g',
    displayUnit: 'g',
    displayScale: 1,
    isLimit: true,
    fallbackGoal: 20,
  ),
  sodium(
    key: 'sodium',
    label: 'Sodium',
    storeUnit: 'mg',
    displayUnit: 'g',
    displayScale: 1000,
    isLimit: true,
    fallbackGoal: 2300,
  ),
  potassium(
    key: 'potassium',
    label: 'Potassium',
    storeUnit: 'mg',
    displayUnit: 'g',
    displayScale: 1000,
    isLimit: false,
    fallbackGoal: 3500,
  ),
  calcium(
    key: 'calcium',
    label: 'Calcium',
    storeUnit: 'mg',
    displayUnit: 'mg',
    displayScale: 1,
    isLimit: false,
    fallbackGoal: 1000,
  ),
  iron(
    key: 'iron',
    label: 'Iron',
    storeUnit: 'mg',
    displayUnit: 'mg',
    displayScale: 1,
    isLimit: false,
    fallbackGoal: 14,
  ),
  magnesium(
    key: 'magnesium',
    label: 'Magnesium',
    storeUnit: 'mg',
    displayUnit: 'mg',
    displayScale: 1,
    isLimit: false,
    fallbackGoal: 355,
  ),
  vitaminD(
    key: 'vitamin_d',
    label: 'Vitamin D',
    storeUnit: 'µg',
    displayUnit: 'µg',
    displayScale: 1,
    isLimit: false,
    fallbackGoal: 15,
  ),
  vitaminB12(
    key: 'vitamin_b12',
    label: 'Vitamin B12',
    storeUnit: 'µg',
    displayUnit: 'µg',
    displayScale: 1,
    isLimit: false,
    fallbackGoal: 2.4,
  );

  /// The key the DRI table uses.
  final String key;
  final String label;
  final String storeUnit;
  final String displayUnit;
  final double displayScale;

  /// A limit (sugar, saturated fat, sodium): the bar is a ceiling.
  final bool isLimit;

  /// The published reference when the DRI table has no row.
  final double fallbackGoal;

  const Nutrient({
    required this.key,
    required this.label,
    required this.storeUnit,
    required this.displayUnit,
    required this.displayScale,
    required this.isLimit,
    required this.fallbackGoal,
  });

  double toDisplay(double stored) => stored / displayScale;
  double fromDisplay(double shown) => shown * displayScale;

  /// This nutrient's per-100 value on a meal, in storage units, or null
  /// when the food has none.
  double? per100(MealNutrimentsEntity n) => switch (this) {
    Nutrient.fibre => n.fiber100,
    Nutrient.sugar => n.sugars100,
    Nutrient.satFat => n.saturatedFat100,
    Nutrient.sodium => n.sodium100,
    Nutrient.potassium => n.potassium100,
    Nutrient.calcium => n.calcium100,
    Nutrient.iron => n.iron100,
    Nutrient.magnesium => n.magnesium100,
    Nutrient.vitaminD => n.vitaminD100,
    Nutrient.vitaminB12 => n.vitaminB12100,
  };

  /// The goal the user set on a tracked day, in storage units.
  double? goalOn(TrackedDayEntity? d) => switch (this) {
    Nutrient.fibre => d?.fibreGoal,
    Nutrient.sugar => d?.sugarsGoal,
    Nutrient.satFat => d?.satFatGoal,
    Nutrient.sodium => d?.sodiumGoal,
    Nutrient.potassium => d?.potassiumGoal,
    Nutrient.calcium => d?.calciumGoal,
    Nutrient.iron => d?.ironGoal,
    Nutrient.magnesium => d?.magnesiumGoal,
    Nutrient.vitaminD => d?.vitaminDGoal,
    Nutrient.vitaminB12 => d?.vitaminB12Goal,
  };
}

/// What the logged foods add up to, for the nutrients that have a value.
///
/// A nutrient is present when at least one logged food carries a value for
/// it; a food without a value adds nothing and does not make it present.
/// `weekly: true` divides every total by 7 (a seven-day window as a daily
/// average).
class NutrientTotals {
  /// Totals in storage units, only for present nutrients.
  final Map<Nutrient, double> values;

  const NutrientTotals(this.values);

  bool has(Nutrient n) => values.containsKey(n);

  double? of(Nutrient n) => values[n];

  bool get isEmpty => values.isEmpty;

  factory NutrientTotals.fromIntakes(
    List<IntakeEntity> intakes, {
    bool weekly = false,
  }) {
    final divisor = weekly ? 7.0 : 1.0;
    final out = <Nutrient, double>{};
    for (final n in Nutrient.values) {
      var present = false;
      var sum = 0.0;
      for (final intake in intakes) {
        final per100 = n.per100(intake.meal.nutriments);
        if (per100 == null || !per100.isFinite) continue;
        present = true;
        sum += intake.amount * per100 / 100.0;
      }
      if (present) out[n] = sum / divisor;
    }
    return NutrientTotals(out);
  }
}

/// Resolves the daily goal of each nutrient, in storage units.
///
/// Order: the goal the user set on [goalDay] (see [pickGoalDay]), then the
/// IOM reference for the user's age and gender, then the published default.
abstract final class NutrientReferences {
  static Map<Nutrient, double> resolve({
    TrackedDayEntity? goalDay,
    UserEntity? user,
  }) => {
    for (final n in Nutrient.values)
      n: n.goalOn(goalDay) ?? defaultFor(n, user),
  };

  /// The reference used when the user set no goal of their own.
  static double defaultFor(Nutrient n, UserEntity? user) {
    if (user != null) {
      final dri = getReferenceFor(nutrient: n.key, user: user);
      if (dri != null) return dri.amount;
    }
    return switch (n) {
      Nutrient.iron => _byGender(user, female: 18, male: 8, averaged: 14),
      Nutrient.magnesium => _byGender(
        user,
        female: 310,
        male: 400,
        averaged: 355,
      ),
      _ => n.fallbackGoal,
    };
  }

  static double _byGender(
    UserEntity? user, {
    required double female,
    required double male,
    required double averaged,
  }) {
    if (user == null) return averaged;
    switch (user.gender) {
      case UserGenderEntity.female:
        return female;
      case UserGenderEntity.male:
        return male;
      case UserGenderEntity.nonBinary:
        switch (user.caloriesProfile ?? CaloriesProfileEntity.averaged) {
          case CaloriesProfileEntity.averaged:
            return averaged;
          case CaloriesProfileEntity.estrogenTypical:
            return female;
          case CaloriesProfileEntity.testosteroneTypical:
            return male;
        }
    }
  }

  /// Goals persist going forward: a day with no goals of its own uses the
  /// most recent earlier day that has any. Returns that day, or null.
  static TrackedDayEntity? pickGoalDay(
    Iterable<TrackedDayEntity> trackedDays,
    DateTime day,
  ) {
    final target = DateTime(day.year, day.month, day.day);
    TrackedDayEntity? best;
    for (final d in trackedDays) {
      final dd = DateTime(d.day.year, d.day.month, d.day.day);
      if (dd.isAfter(target)) continue;
      if (!hasAnyGoal(d)) continue;
      if (best == null || dd.isAfter(best.day)) {
        best = TrackedDayEntity(
          day: dd,
          calorieGoal: d.calorieGoal,
          caloriesTracked: d.caloriesTracked,
          fibreGoal: d.fibreGoal,
          satFatGoal: d.satFatGoal,
          sugarsGoal: d.sugarsGoal,
          sodiumGoal: d.sodiumGoal,
          calciumGoal: d.calciumGoal,
          ironGoal: d.ironGoal,
          potassiumGoal: d.potassiumGoal,
          vitaminDGoal: d.vitaminDGoal,
          vitaminB12Goal: d.vitaminB12Goal,
          magnesiumGoal: d.magnesiumGoal,
        );
      }
    }
    return best;
  }

  static bool hasAnyGoal(TrackedDayEntity d) =>
      Nutrient.values.any((n) => n.goalOn(d) != null);
}
