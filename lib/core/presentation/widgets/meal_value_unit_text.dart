import 'package:flutter/material.dart';
import 'package:opennutritracker/core/utils/calc/unit_calc.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/generated/l10n.dart';

class MealValueUnitText extends StatelessWidget {
  final double value;
  final MealEntity meal;
  final String? displayUnit;
  final TextStyle? textStyle;
  final String? prefix;

  const MealValueUnitText({
    super.key,
    required this.value,
    required this.meal,
    this.displayUnit,
    this.textStyle,
    this.prefix = '',
  });

  @override
  Widget build(BuildContext context) {
    final mealUnit = meal.mealUnit ?? S.of(context).gramMilliliterUnit;
    final unitToDisplay = displayUnit ?? _convertUnit(context, mealUnit);
    final convertedValue = _convertValue(value, mealUnit, unitToDisplay);

    return Text(
      '$prefix${_formatValue(convertedValue)} $unitToDisplay',
      style: textStyle,
      overflow: TextOverflow.ellipsis,
      maxLines: 1,
    );
  }

  double _convertValue(double value, String fromUnit, String toUnit) {
    // If units are the same, no conversion needed
    if (fromUnit == toUnit) return value;

    // Convert to base unit first (g or ml)
    double baseValue = _convertToBaseUnit(value, fromUnit);

    // Metric only: the target is the base unit itself.
    return baseValue;
  }

  double _convertToBaseUnit(double value, String fromUnit) {
    switch (fromUnit) {
      case 'oz':
        return UnitCalc.ozToG(value);
      case 'fl oz' || 'fl.oz':
        return UnitCalc.flOzToMl(value);
      default:
        return value;
    }
  }

  String _convertUnit(BuildContext context, String unit) {
    switch (unit) {
      case 'g':
        return S.of(context).gramUnit;
      case 'ml':
        return S.of(context).milliliterUnit;
      case 'gml':
        // Generic "per 100 g/ml" base unit; show the friendly label rather
        // than the raw token (which read as "100 gml" on cards).
        return S.of(context).gramMilliliterUnit;
      default:
        return unit;
    }
  }

  String _formatValue(double value) {
    final formattedValue = value.toStringAsFixed(2);
    return formattedValue.endsWith('.00')
        ? formattedValue.substring(0, formattedValue.length - 3)
        : formattedValue.endsWith('0')
        ? formattedValue.substring(0, formattedValue.length - 1)
        : formattedValue;
  }
}
