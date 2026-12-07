import 'package:flutter/widgets.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Display-layer helpers for rendering energy values. Kilo is kcal only;
/// storage is kcal too, so nothing converts.
class EnergyDisplay {
  /// Returns the localised energy unit suffix ("kcal").
  static String unitLabel(BuildContext context) => S.of(context).kcalLabel;

  /// Same as [unitLabel]; kept for call sites that read it in handlers.
  static String unitLabelStatic(BuildContext context) =>
      S.of(context).kcalLabel;

  /// The stored kcal value, unchanged.
  static double convert(BuildContext context, double kcal) => kcal;

  /// The whole number a stored kcal value shows as. Rounded to nearest, not
  /// truncated, so the same value reads the same on every screen (#1469).
  static int displayValue(BuildContext context, double kcal) {
    return convert(context, kcal).round();
  }

  /// Format a stored kcal value as an integer string (without the unit).
  static String formatValue(BuildContext context, double kcal) {
    return displayValue(context, kcal).toString();
  }

  /// Convenience: format a stored kcal value as `"<value> <unit>"`.
  static String formatWithUnit(BuildContext context, double kcal) {
    return '${formatValue(context, kcal)} ${unitLabel(context)}';
  }

  /// The total under a list of rows that each show [kcals] through
  /// [formatWithUnit]: the sum of the rounded rows, so the figures on
  /// screen add up. Rounding the exact sum instead can drift from the
  /// rows by up to half a unit per row: 80.4 + 14.4 shows as "80" and
  /// "14", which this totals as "94" where the exact sum reads "95".
  static String formatSumWithUnit(
    BuildContext context,
    Iterable<double> kcals,
  ) {
    final sum = kcals.fold(0, (sum, kcal) => sum + displayValue(context, kcal));
    return '$sum ${unitLabel(context)}';
  }
}
