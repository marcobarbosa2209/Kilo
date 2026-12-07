import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_pattern_entity.dart';

void main() {
  group('MealPatternEntity', () {
    test('every preset sums to 100% across the four meal slots', () {
      // Sanity guard so a future preset addition that doesn't add up isn't
      // shipped silently. The dialog assumes a preset is already normalised
      // and writes the shares straight into the sliders without rebalancing.
      for (final pattern in MealPatternEntity.values) {
        final total =
            pattern.breakfastPct +
            pattern.lunchPct +
            pattern.dinnerPct +
            pattern.snackPct;
        expect(total, equals(100), reason: '${pattern.id} should sum to 100');
      }
    });

    test('standard is the existing 30/40/20/10 default', () {
      expect(MealPatternEntity.standard.breakfastPct, equals(30));
      expect(MealPatternEntity.standard.lunchPct, equals(40));
      expect(MealPatternEntity.standard.dinnerPct, equals(20));
      expect(MealPatternEntity.standard.snackPct, equals(10));
    });

    test('OMAD puts 100% on dinner and 0% everywhere else', () {
      expect(MealPatternEntity.omad.breakfastPct, equals(0));
      expect(MealPatternEntity.omad.lunchPct, equals(0));
      expect(MealPatternEntity.omad.dinnerPct, equals(100));
      expect(MealPatternEntity.omad.snackPct, equals(0));
    });

    test('two-meal pattern has 0% lunch (intermittent fasting frame)', () {
      expect(MealPatternEntity.twoMeal.lunchPct, equals(0));
    });

    test(
      'toSharesMap returns the percentages keyed by ConfigEntity meal keys',
      () {
        final shares = MealPatternEntity.mediterranean.toSharesMap();
        expect(shares[ConfigEntity.mealKeyBreakfast], equals(25));
        expect(shares[ConfigEntity.mealKeyLunch], equals(45));
        expect(shares[ConfigEntity.mealKeyDinner], equals(20));
        expect(shares[ConfigEntity.mealKeySnack], equals(10));
      },
    );

    test(
      'toSharesMap output is drop-in for ConfigEntity.targetKcalForMeal',
      () {
        // OMAD with a 2000 kcal daily goal should put the entire goal on dinner
        // and 0 on the other meals — this is the contract day_info_widget and
        // home_page rely on when deciding whether to hide a section.
        final config = ConfigEntity(
          true,
          true,
          false,
          AppThemeEntity.system,
          mealKcalSharesPct: MealPatternEntity.omad.toSharesMap(),
        );
        expect(
          config.targetKcalForMeal(ConfigEntity.mealKeyBreakfast, 2000),
          equals(0),
        );
        expect(
          config.targetKcalForMeal(ConfigEntity.mealKeyLunch, 2000),
          equals(0),
        );
        expect(
          config.targetKcalForMeal(ConfigEntity.mealKeyDinner, 2000),
          equals(2000),
        );
        expect(
          config.targetKcalForMeal(ConfigEntity.mealKeySnack, 2000),
          equals(0),
        );
      },
    );
  });
}
