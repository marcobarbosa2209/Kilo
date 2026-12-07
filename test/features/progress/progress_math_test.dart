import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/features/progress/domain/progress_math.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';

TrackedDayEntity day(DateTime d, double kcal, {double goal = 2000}) =>
    TrackedDayEntity(
      day: d,
      calorieGoal: goal,
      caloriesTracked: kcal,
      carbsTracked: kcal / 10,
      proteinTracked: kcal / 20,
      fatTracked: kcal / 40,
      carbsGoal: 200,
      proteinGoal: 100,
      fatGoal: 50,
    );

Workout workout(DateTime d, List<WorkoutSet> sets) => Workout(
  id: d.toIso8601String(),
  name: 'W',
  startedAt: d,
  finishedAt: d.add(const Duration(hours: 1)),
  exercises: [
    WorkoutExercise(id: 'e', exerciseId: 'x', exerciseName: 'X', sets: sets),
  ],
);

WorkoutSet set(double kg, int reps, {bool warm = false}) => WorkoutSet(
  id: '$kg$reps$warm',
  weightKg: kg,
  reps: reps,
  done: true,
  isWarmup: warm,
);

void main() {
  final today = DateTime.now();
  final t = ProgressMath.dateOnly(today);

  test('range start', () {
    expect(
      ProgressMath.rangeStart(ProgressRange.week, today, null),
      ProgressMath.addDays(t, -6),
    );
    expect(
      ProgressMath.rangeStart(ProgressRange.all, today, DateTime(2020, 1, 5)),
      DateTime(2020, 1, 5),
    );
    expect(
      ProgressMath.rangeStart(ProgressRange.all, today, null),
      ProgressMath.addDays(t, -29),
    );
  });

  test('calorie average counts only tracked days; goal and on-goal', () {
    final start = ProgressMath.addDays(t, -6);
    final s = ProgressMath.calories(
      [
        day(t, 2200),
        day(ProgressMath.addDays(t, -1), 1800),
        day(ProgressMath.addDays(t, -2), 0),
        day(ProgressMath.addDays(t, -40), 5000),
      ],
      start,
      t,
    );
    expect(s.trackedDays, 2);
    expect(s.average, 2000);
    expect(s.goal, 2000);
    expect(s.daysOnGoal, 1);
    expect(s.bucketDays, 1);
    expect(s.buckets.length, 7);
    expect(s.buckets.last.value, 2200);
    expect(s.buckets.first.value, 0);
  });

  test('no tracked days gives a null average', () {
    final s = ProgressMath.calories([], ProgressMath.addDays(t, -6), t);
    expect(s.average, isNull);
    expect(s.goal, isNull);
  });

  test('90 days buckets weekly from a Monday', () {
    final s = ProgressMath.calories([], ProgressMath.addDays(t, -89), t);
    expect(s.bucketDays, 7);
    expect(s.buckets.first.start.weekday, DateTime.monday);
    expect(s.buckets.length, inInclusiveRange(13, 14));
  });

  test('macro averages', () {
    final m = ProgressMath.macros(
      [day(t, 2000), day(ProgressMath.addDays(t, -1), 1000)],
      ProgressMath.addDays(t, -6),
      t,
    );
    expect(m.carbs, 150);
    expect(m.protein, 75);
    expect(m.fat, closeTo(37.5, 1e-9));
    expect(m.carbsGoal, 200);
  });

  test('weight latest, in range and change', () {
    final w = ProgressMath.weight(
      [
        WeightLogEntity(date: ProgressMath.addDays(t, -50), weightKg: 85),
        WeightLogEntity(date: ProgressMath.addDays(t, -5), weightKg: 80),
        WeightLogEntity(date: t, weightKg: 78.5),
      ],
      ProgressMath.addDays(t, -29),
      t,
    );
    expect(w.latest!.weightKg, 78.5);
    expect(w.inRange.length, 2);
    expect(w.change, closeTo(-1.5, 1e-9));
  });

  test('weekly volume excludes warm-ups and puts weeks on Mondays', () {
    final monday = ProgressMath.mondayOf(t);
    final lastWeek = ProgressMath.addDays(monday, -7);
    final s = ProgressMath.training(
      [
        workout(monday, [set(20, 10, warm: true), set(100, 5)]),
        workout(ProgressMath.addDays(monday, 0), [set(50, 10)]),
        workout(lastWeek, [set(60, 10)]),
      ],
      ProgressMath.addDays(t, -29),
      t,
    );
    expect(s.workouts, 3);
    expect(s.volume, 500 + 500 + 600);
    expect(s.weeks.last.start, monday);
    expect(s.weeks.last.value, 1000);
    expect(s.weeks[s.weeks.length - 2].value, 600);
    expect(s.weeks.first.start.weekday, DateTime.monday);
  });

  test('unfinished workouts and out of range ones are ignored', () {
    final s = ProgressMath.training(
      [
        Workout(
          id: 'a',
          name: 'A',
          startedAt: t,
          exercises: [
            WorkoutExercise(
              id: 'e',
              exerciseId: 'x',
              exerciseName: 'X',
              sets: [set(100, 5)],
            ),
          ],
        ),
        workout(ProgressMath.addDays(t, -100), [set(100, 5)]),
      ],
      ProgressMath.addDays(t, -29),
      t,
    );
    expect(s.workouts, 0);
    expect(s.volume, 0);
  });

  test('all range caps weekly bars', () {
    final s = ProgressMath.training([], DateTime(2020, 1, 1), t);
    expect(s.weeks.length, ProgressMath.maxWeeks);
  });
}
