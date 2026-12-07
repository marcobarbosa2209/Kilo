/// Kilo is kcal and metric only. These two conversions stay only so a food
/// or recipe ingredient that arrives in ounces (an imported backup, a
/// provider record) is normalised to grams and millilitres. They are never
/// used to display anything.
class UnitCalc {
  static double ozToG(double oz) {
    return oz * 28.3495;
  }

  static double flOzToMl(double flOz) {
    return flOz * 29.5735;
  }
}
