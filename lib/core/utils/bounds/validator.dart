import 'package:opennutritracker/core/utils/bounds/ranges_const.dart';

class ValueValidator {
  static String? heightStringValidator(String? value, String wrongHeightLabel) {
    if (value == null) return wrongHeightLabel;
    if (value.isEmpty || !Ranges.cmRegExp.hasMatch(value)) {
      return wrongHeightLabel;
    }
    return null;
  }

  static String? weightStringValidator(String? value, String wrongWeightLabel) {
    if (value == null) return wrongWeightLabel;
    if (value.isEmpty || !Ranges.kgRegExp.hasMatch(value)) {
      return wrongWeightLabel;
    }
    return null;
  }

  static double? parseHeightInCm(double? height) {
    if (height == null) return null;
    if (height < Ranges.minHeight || height > Ranges.maxHeight) return null;
    return height;
  }

  static double? parseWeightInKg(double? weight) {
    if (weight == null) return null;
    if (weight < Ranges.minWeight || weight > Ranges.maxWeight) return null;
    return weight;
  }

  /// Whether a height that already passed the hard bounds is also ordinary
  /// enough to accept without asking. Out-of-band values are still allowed;
  /// the caller confirms them with the user first.
  static bool isPlausibleHeightCm(double heightCm) =>
      heightCm >= Ranges.plausibleMinHeight &&
      heightCm <= Ranges.plausibleMaxHeight;

  /// Weight counterpart of [isPlausibleHeightCm].
  static bool isPlausibleWeightKg(double weightKg) =>
      weightKg >= Ranges.plausibleMinWeight &&
      weightKg <= Ranges.plausibleMaxWeight;

  static DateTime getFirstDate({DateTime? now}) =>
      (now ?? DateTime.now()).subtract(Ranges.maxAge);

  /// The same calendar day [years] earlier, with Feb 29 pulled back to Feb 28
  /// when the target year isn't a leap year. Dart would otherwise roll that
  /// date forward to Mar 1, which on a leap day would push the boundary a day
  /// past the birthday [ageInYears] counts from.
  static DateTime _yearsBefore(DateTime date, int years) {
    final year = date.year - years;
    final lastDayOfMonth = DateTime(year, date.month + 1, 0).day;
    final day = date.day <= lastDayOfMonth ? date.day : lastDayOfMonth;
    return DateTime(year, date.month, day);
  }

  /// Latest birthday the app accepts, [Ranges.minAgeYears] before today.
  /// Walks the calendar so leap years can't drift the boundary.
  static DateTime getLastDate({DateTime? now}) =>
      _yearsBefore(now ?? DateTime.now(), Ranges.minAgeYears);

  /// Where the birthday picker opens when the user hasn't chosen yet.
  /// A birthday is picked year-first, and 30 years back sits near the middle
  /// of the plausible range, the shortest average travel to a real answer.
  static DateTime getInitialBirthdayDate({DateTime? now}) =>
      _yearsBefore(now ?? DateTime.now(), 30);

  /// Completed years between [birthday] and today, counted on the calendar
  /// (a birthday that hasn't come round yet this year doesn't count).
  static int ageInYears(DateTime birthday, {DateTime? now}) {
    final today = now ?? DateTime.now();
    var age = today.year - birthday.year;
    final hadBirthdayThisYear =
        today.month > birthday.month ||
        (today.month == birthday.month && today.day >= birthday.day);
    if (!hadBirthdayThisYear) age--;
    return age;
  }

  /// Whether the goal for this birthday should carry the adult-equation
  /// notice. Ages below [Ranges.minAgeYears] can't be picked, so in practice
  /// this covers 13 to 18.
  static bool isUnderAdultAge(DateTime birthday, {DateTime? now}) =>
      ageInYears(birthday, now: now) < Ranges.adultEquationAgeYears;

  /// Clamps a stored birthday into the accepted range so it can be handed to
  /// `showDatePicker` as `initialDate`. The picker asserts when that falls
  /// outside first/last, and older builds allowed dates today's bounds
  /// reject.
  static DateTime clampBirthday(DateTime birthday, {DateTime? now}) {
    final first = getFirstDate(now: now);
    final last = getLastDate(now: now);
    if (birthday.isBefore(first)) return first;
    if (birthday.isAfter(last)) return last;
    return birthday;
  }
}
