import 'package:opennutritracker/core/design/k_format.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/util/portion_unit.dart';

/// One way to state an amount of a food on the food screen: grams (or ml),
/// a serving, the package, or one of the food's portions ("1 medium").
class FoodAmountUnit {
  /// What is stored on the intake ('g', 'ml', 'serving', 'serving#2').
  final String storedUnit;

  /// The label on the segmented control ("g", "serving", "package",
  /// "medium").
  final String label;

  /// Grams (or ml) in one of this unit.
  final double gramsPerUnit;

  /// The stepper's step.
  final double step;

  /// The amount the screen starts at in this unit.
  final double defaultAmount;

  const FoodAmountUnit({
    required this.storedUnit,
    required this.label,
    required this.gramsPerUnit,
    required this.step,
    required this.defaultAmount,
  });

  bool get isBase => storedUnit == 'g' || storedUnit == 'ml';
}

/// Amounts of a food: which units it offers and how an intake reads.
/// Amounts are stored in grams (or ml), as ONT does; the unit records how
/// it was stated.
abstract final class FoodAmount {
  /// 'ml' for drinks, 'g' for everything else.
  static String baseUnit(MealEntity meal) =>
      meal.isLiquid && !meal.isSolid ? 'ml' : 'g';

  static double? _number(String? s) {
    if (s == null) return null;
    final m = RegExp(r'(\d+(?:[.,]\d+)?)').firstMatch(s);
    return m == null ? null : double.tryParse(m.group(1)!.replaceAll(',', '.'));
  }

  /// The units the food screen offers, grams always first.
  static List<FoodAmountUnit> unitsFor(MealEntity meal) {
    final base = baseUnit(meal);
    final serving = meal.scalableServingQuantity;
    final package = _number(meal.mealQuantity);
    final units = <FoodAmountUnit>[
      FoodAmountUnit(
        storedUnit: base,
        label: base,
        gramsPerUnit: 1,
        step: 10,
        defaultAmount: (serving ?? 100).roundToDouble(),
      ),
    ];
    if (meal.portions.isNotEmpty) {
      for (var i = 0; i < meal.portions.length && i < 3; i++) {
        final p = meal.portions[i];
        if (p.gramWeight <= 0) continue;
        units.add(
          FoodAmountUnit(
            storedUnit: portionUnit(i),
            label: _portionWord(p.label),
            gramsPerUnit: p.gramWeight,
            step: 1,
            defaultAmount: 1,
          ),
        );
      }
    } else if (serving != null && serving > 0) {
      units.add(
        FoodAmountUnit(
          storedUnit: 'serving',
          label: 'serving',
          gramsPerUnit: serving,
          step: .5,
          defaultAmount: 1,
        ),
      );
    }
    if (package != null && package > 0 && package != serving) {
      units.add(
        FoodAmountUnit(
          storedUnit: base,
          label: 'package',
          gramsPerUnit: package,
          step: .5,
          defaultAmount: 1,
        ),
      );
    }
    return units;
  }

  /// "1 cup, cooked" -> "cup, cooked"; "1 medium" -> "medium".
  static String _portionWord(String label) =>
      label.replaceFirst(RegExp(r'^\s*\d+(?:[.,]\d+)?\s*'), '').trim().isEmpty
      ? label
      : label.replaceFirst(RegExp(r'^\s*\d+(?:[.,]\d+)?\s*'), '').trim();

  /// The second line of a logged food: "200 g", "1 serving, 120 g",
  /// "2 medium, 240 g".
  static String label(IntakeEntity intake) {
    final meal = intake.meal;
    final base = baseUnit(meal);
    final grams = '${KFormat.decimal(intake.amount)} $base';
    if (!isPortionUnit(intake.unit)) return grams;
    final i = effectivePortionIndex(intake.unit);
    if (meal.portions.isNotEmpty && i < meal.portions.length) {
      final p = meal.portions[i];
      if (p.gramWeight > 0) {
        final n = intake.amount / p.gramWeight;
        return '${KFormat.decimal(n)} ${_portionWord(p.label)}, $grams';
      }
    }
    final s = meal.scalableServingQuantity;
    if (s != null && s > 0) {
      final n = intake.amount / s;
      return '${KFormat.decimal(n)} serving${n == 1 ? '' : 's'}, $grams';
    }
    return grams;
  }

  /// kcal, carbs, protein, fat for [grams] of [meal].
  static ({double kcal, double carbs, double protein, double fat}) totals(
    MealEntity meal,
    double grams,
  ) {
    final n = meal.nutriments;
    return (
      kcal: grams * (n.energyPerUnit ?? 0),
      carbs: grams * (n.carbohydratesPerUnit ?? 0),
      protein: grams * (n.proteinsPerUnit ?? 0),
      fat: grams * (n.fatPerUnit ?? 0),
    );
  }
}
