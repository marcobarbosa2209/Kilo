import 'package:intl/intl.dart';

/// Number formatting for Kilo: units are fixed (kcal, g, ml, L, kg),
/// thousands take a comma, decimals a point, a space before the unit.
abstract final class KFormat {
  static final _int = NumberFormat('#,##0', 'en_US');
  static final _one = NumberFormat('#,##0.#', 'en_US');
  static final _two = NumberFormat('#,##0.##', 'en_US');

  /// 2200 -> "2,200"
  static String integer(num v) => _int.format(v.round());

  /// 62.5 -> "62.5", 60.0 -> "60"
  static String decimal(num v) => _one.format(v);

  /// 1.25 -> "1.25", 2.5 -> "2.5"
  static String decimal2(num v) => _two.format(v);

  static String kcal(num v) => '${integer(v)} kcal';

  static String grams(num v) => '${integer(v)} g';

  static String kg(num v) => '${decimal(v)} kg';

  /// A set: weight then reps, "62.5 x 8".
  static String set(num kg, int reps) => '${decimal(kg)} x $reps';

  /// Water in litres for the water bar: 1250 -> "1.25".
  static String litres(num ml) => decimal2(ml / 1000);
}
