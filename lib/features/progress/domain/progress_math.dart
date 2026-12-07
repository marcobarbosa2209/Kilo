import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/domain/workout_math.dart';

/// The range segmented control on Progress.
enum ProgressRange {
  week(7, '7 days'),
  month(30, '30 days'),
  quarter(90, '90 days'),
  all(null, 'All');

  final int? days;
  final String label;
  const ProgressRange(this.days, this.label);
}

/// One bar: a day, a week or a month starting at [start].
class ProgressBucket {
  final DateTime start;

  /// Null when the bucket lies in the future.
  final double? value;
  const ProgressBucket(this.start, this.value);
}

class CalorieSummary {
  /// Average kcal eaten per tracked day; null with no tracked day.
  final double? average;
  final double? goal;
  final int trackedDays;
  final int daysOnGoal;
  final List<ProgressBucket> buckets;

  /// Days covered by one bucket (1, 7 or 30).
  final int bucketDays;
  const CalorieSummary({
    required this.average,
    required this.goal,
    required this.trackedDays,
    required this.daysOnGoal,
    required this.buckets,
    required this.bucketDays,
  });
}

class MacroAverages {
  final double? carbs, protein, fat;
  final double? carbsGoal, proteinGoal, fatGoal;
  const MacroAverages({
    this.carbs,
    this.protein,
    this.fat,
    this.carbsGoal,
    this.proteinGoal,
    this.fatGoal,
  });

  bool get hasData => carbs != null || protein != null || fat != null;
}

class WeightSummary {
  /// The most recent reading ever logged.
  final WeightLogEntity? latest;

  /// Readings inside the range, oldest first.
  final List<WeightLogEntity> inRange;

  /// Last minus first reading inside the range; null with fewer than two.
  final double? change;
  const WeightSummary({
    required this.latest,
    required this.inRange,
    required this.change,
  });
}

class TrainingSummary {
  final int workouts;
  final double volume;

  /// Volume per week, Monday to Sunday, oldest first.
  final List<ProgressBucket> weeks;
  const TrainingSummary({
    required this.workouts,
    required this.volume,
    required this.weeks,
  });
}

/// Aggregation for the Progress tab, kept apart from widgets for testing.
abstract final class ProgressMath {
  static const maxWeeks = 26;

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime addDays(DateTime d, int n) =>
      DateTime(d.year, d.month, d.day + n);

  static DateTime mondayOf(DateTime d) =>
      addDays(dateOnly(d), -(d.weekday - DateTime.monday));

  /// First day of the window ending [today]. For All it is [earliest]
  /// (or 30 days back when there is no data at all).
  static DateTime rangeStart(
    ProgressRange range,
    DateTime today,
    DateTime? earliest,
  ) {
    final t = dateOnly(today);
    final days = range.days;
    if (days != null) return addDays(t, -(days - 1));
    if (earliest == null) return addDays(t, -29);
    final e = dateOnly(earliest);
    return e.isAfter(t) ? t : e;
  }

  static int bucketDaysFor(DateTime start, DateTime end) {
    final span = dateOnly(end).difference(dateOnly(start)).inDays + 1;
    if (span <= 31) return 1;
    if (span <= maxWeeks * 7) return 7;
    return 30;
  }

  static CalorieSummary calories(
    List<TrackedDayEntity> days,
    DateTime start,
    DateTime end,
  ) {
    final s = dateOnly(start);
    final e = dateOnly(end);
    final inRange = [
      for (final d in days)
        if (d.hasConsumed &&
            !dateOnly(d.day).isBefore(s) &&
            !dateOnly(d.day).isAfter(e))
          d,
    ]..sort((a, b) => a.day.compareTo(b.day));
    final n = inRange.length;
    final total = inRange.fold<double>(0, (a, d) => a + d.caloriesTracked);
    final goals = [
      for (final d in inRange)
        if (d.calorieGoal > 0) d.calorieGoal,
    ];
    final onGoal = inRange
        .where((d) => d.calorieGoal > 0 && d.caloriesTracked <= d.calorieGoal)
        .length;
    final step = bucketDaysFor(s, e);
    final buckets = <ProgressBucket>[];
    // Daily and monthly buckets start at [s]; weekly ones on a Monday.
    var cursor = step == 7 ? mondayOf(s) : s;
    final today = dateOnly(DateTime.now());
    while (!cursor.isAfter(e)) {
      final next = addDays(cursor, step);
      final inBucket = inRange.where((d) {
        final day = dateOnly(d.day);
        return !day.isBefore(cursor) && day.isBefore(next);
      }).toList();
      final double? value = cursor.isAfter(today)
          ? null
          : inBucket.isEmpty
          ? 0
          : inBucket.fold<double>(0, (a, d) => a + d.caloriesTracked) /
                inBucket.length;
      buckets.add(ProgressBucket(cursor, value));
      cursor = next;
    }
    return CalorieSummary(
      average: n == 0 ? null : total / n,
      goal: goals.isEmpty ? null : goals.reduce((a, b) => a + b) / goals.length,
      trackedDays: n,
      daysOnGoal: onGoal,
      buckets: buckets,
      bucketDays: step,
    );
  }

  static MacroAverages macros(
    List<TrackedDayEntity> days,
    DateTime start,
    DateTime end,
  ) {
    final s = dateOnly(start);
    final e = dateOnly(end);
    final d = [
      for (final t in days)
        if (t.hasConsumed &&
            !dateOnly(t.day).isBefore(s) &&
            !dateOnly(t.day).isAfter(e))
          t,
    ];
    double? avg(Iterable<double?> xs) {
      final v = [for (final x in xs) ?x];
      return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    }

    double? goalAvg(Iterable<double?> xs) {
      final v = [
        for (final x in xs)
          if (x != null && x > 0) x,
      ];
      return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    }

    return MacroAverages(
      carbs: avg(d.map((t) => t.carbsTracked)),
      protein: avg(d.map((t) => t.proteinTracked)),
      fat: avg(d.map((t) => t.fatTracked)),
      carbsGoal: goalAvg(d.map((t) => t.carbsGoal)),
      proteinGoal: goalAvg(d.map((t) => t.proteinGoal)),
      fatGoal: goalAvg(d.map((t) => t.fatGoal)),
    );
  }

  static WeightSummary weight(
    List<WeightLogEntity> all,
    DateTime start,
    DateTime end,
  ) {
    final sorted = [...all]..sort((a, b) => a.date.compareTo(b.date));
    final s = dateOnly(start);
    final e = dateOnly(end);
    final inRange = [
      for (final w in sorted)
        if (!dateOnly(w.date).isBefore(s) && !dateOnly(w.date).isAfter(e)) w,
    ];
    return WeightSummary(
      latest: sorted.isEmpty ? null : sorted.last,
      inRange: inRange,
      change: inRange.length < 2
          ? null
          : inRange.last.weightKg - inRange.first.weightKg,
    );
  }

  /// Weight lifted per week (warm-ups never count) over finished workouts
  /// that started inside the range. All shows at most [maxWeeks] weeks.
  static TrainingSummary training(
    List<Workout> workouts,
    DateTime start,
    DateTime end,
  ) {
    final s = dateOnly(start);
    final e = dateOnly(end);
    final inRange = [
      for (final w in workouts)
        if (w.finishedAt != null &&
            !dateOnly(w.startedAt).isBefore(s) &&
            !dateOnly(w.startedAt).isAfter(e))
          w,
    ];
    var first = mondayOf(s);
    final last = mondayOf(e);
    final weeksCount = last.difference(first).inDays ~/ 7 + 1;
    if (weeksCount > maxWeeks) first = addDays(last, -(maxWeeks - 1) * 7);
    final today = dateOnly(DateTime.now());
    final weeks = <ProgressBucket>[];
    for (var c = first; !c.isAfter(last); c = addDays(c, 7)) {
      final next = addDays(c, 7);
      final volume = inRange
          .where((w) {
            final d = dateOnly(w.startedAt);
            return !d.isBefore(c) && d.isBefore(next);
          })
          .fold<double>(0, (a, w) => a + WorkoutMath.workoutVolume(w));
      weeks.add(ProgressBucket(c, c.isAfter(today) ? null : volume));
    }
    return TrainingSummary(
      workouts: inRange.length,
      volume: inRange.fold<double>(
        0,
        (a, w) => a + WorkoutMath.workoutVolume(w),
      ),
      weeks: weeks,
    );
  }
}
