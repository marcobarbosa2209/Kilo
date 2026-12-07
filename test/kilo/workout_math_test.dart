import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/domain/workout_math.dart';

WorkoutSet _s(double kg, int reps, {bool warm = false, bool done = true}) =>
    WorkoutSet(
      id: '$kg-$reps-$warm-$done',
      isWarmup: warm,
      weightKg: kg,
      reps: reps,
      done: done,
    );

WorkoutExercise _e(List<WorkoutSet> sets, {String id = 'row'}) =>
    WorkoutExercise(id: 'we', exerciseId: id, exerciseName: id, sets: sets);

Workout _w(
  String id,
  DateTime at,
  List<WorkoutExercise> ex, {
  bool done = true,
}) => Workout(
  id: id,
  name: 'Pull',
  startedAt: at,
  finishedAt: done ? at.add(const Duration(minutes: 48)) : null,
  exercises: ex,
);

void main() {
  final row = _e([
    _s(40, 10, warm: true),
    _s(60, 8),
    _s(62.5, 8),
    _s(62.5, 7),
    _s(57.5, 8, done: false),
  ]);

  group('warm-up sets are never counted', () {
    test('working sets leave out warm-ups and sets not done', () {
      expect(WorkoutMath.workingSets(row), const [
        SetFigure(60, 8),
        SetFigure(62.5, 8),
        SetFigure(62.5, 7),
      ]);
      expect(WorkoutMath.setCount(row), 3);
      expect(WorkoutMath.warmupCount(row), 1);
    });

    test('volume is kg x reps over working sets only', () {
      expect(WorkoutMath.volume(row), 60 * 8 + 62.5 * 8 + 62.5 * 7);
    });

    test('a heavy warm-up never becomes the top set', () {
      final e = _e([_s(100, 1, warm: true), _s(60, 5)]);
      expect(WorkoutMath.topSet(e), const SetFigure(60, 5));
    });
  });

  group('top set', () {
    test('is the heaviest working set, ties go to most reps', () {
      expect(WorkoutMath.topSet(row), const SetFigure(62.5, 8));
    });

    test('is null with no working sets', () {
      expect(WorkoutMath.topSet(_e([_s(40, 10, warm: true)])), isNull);
    });
  });

  group('last time', () {
    final monday = _w('mon', DateTime(2026, 11, 23), [
      _e([_s(40, 10, warm: true), _s(60, 8), _s(60, 8), _s(60, 7)]),
    ]);
    final thursday = _w('thu', DateTime(2026, 11, 19), [
      _e([_s(57.5, 8), _s(57.5, 8)]),
    ]);
    final inProgress = _w('now', DateTime(2026, 11, 26), [
      _e([_s(62.5, 8)]),
    ], done: false);
    final all = [thursday, monday, inProgress];

    test('matches working sets by order in the latest finished workout', () {
      expect(
        WorkoutMath.lastTime('row', all, warmup: false, index: 2),
        const SetFigure(60, 7),
      );
    });

    test('matches warm-ups with warm-ups', () {
      expect(
        WorkoutMath.lastTime('row', all, warmup: true, index: 0),
        const SetFigure(40, 10),
      );
    });

    test('is null past the sets done last time, and for new exercises', () {
      expect(WorkoutMath.lastTime('row', all, warmup: false, index: 3), isNull);
      expect(
        WorkoutMath.lastTime('curl', all, warmup: false, index: 0),
        isNull,
      );
    });

    test('ignores the workout in progress', () {
      expect(WorkoutMath.sessionsOf('row', all).map((s) => s.workout.id), [
        'mon',
        'thu',
      ]);
    });
  });

  test('the chart has the last 7 workouts, oldest first', () {
    final workouts = [
      for (var i = 0; i < 9; i++)
        _w('w$i', DateTime(2026, 11, 1 + i), [
          _e([_s(50.0 + i, 8)]),
        ]),
    ];
    final chart = WorkoutMath.chartSessions('row', workouts);
    expect(chart.length, 7);
    expect(chart.first.workout.id, 'w2');
    expect(chart.last.workout.id, 'w8');
  });

  test('workout volume adds every exercise', () {
    final w = _w('x', DateTime(2026, 11, 26), [
      row,
      _e([_s(55, 10), _s(55, 10)], id: 'pulldown'),
    ]);
    expect(WorkoutMath.workoutVolume(w), WorkoutMath.volume(row) + 1100);
    expect(WorkoutMath.workoutSetCount(w), 5);
  });
}
