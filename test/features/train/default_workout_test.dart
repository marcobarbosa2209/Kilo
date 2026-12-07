import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/train/domain/default_workout.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';

WorkoutSet _s(String id, {bool warm = false}) =>
    WorkoutSet(id: id, isWarmup: warm, weightKg: 50, reps: 8, done: true);

WorkoutExercise _e(String exId, List<WorkoutSet> sets) => WorkoutExercise(
  id: 'we-$exId',
  exerciseId: exId,
  exerciseName: 'Name $exId',
  sets: sets,
);

Workout _w(List<WorkoutExercise> ex, {String? routineId}) => Workout(
  id: 'w1',
  routineId: routineId,
  name: 'Push',
  startedAt: DateTime(2026, 12, 1),
  finishedAt: DateTime(2026, 12, 1, 1),
  exercises: ex,
);

void main() {
  test('a new routine takes the exercises, sets and warm-ups done', () {
    final w = _w([
      _e('a', [_s('1', warm: true), _s('2'), _s('3'), _s('4')]),
      _e('b', [_s('5'), _s('6')]),
    ]);
    final r = DefaultWorkout.routineFrom(w, id: 'r1', order: 3);
    expect(r.id, 'r1');
    expect(r.name, 'Push');
    expect(r.order, 3);
    expect(r.exercises.map((e) => e.exerciseId), ['a', 'b']);
    expect(r.exercises[0].sets, 3);
    expect(r.exercises[0].warmupSets, 1);
    expect(r.exercises[1].sets, 2);
  });

  test('an existing routine keeps its name, order and substitutes', () {
    const sub = ExerciseRef(exerciseId: 'a2', exerciseName: 'Alt');
    const existing = Routine(
      id: 'r9',
      name: 'Push day',
      order: 1,
      exercises: [
        RoutineExercise(
          exerciseId: 'a',
          exerciseName: 'Name a',
          sets: 5,
          substitutes: [sub],
        ),
      ],
    );
    final w = _w([
      _e('a', [_s('1'), _s('2')]),
      _e('c', [_s('3')]),
    ], routineId: 'r9');
    final r = DefaultWorkout.routineFrom(
      w,
      existing: existing,
      id: 'ignored',
      order: 99,
    );
    expect(r.id, 'r9');
    expect(r.name, 'Push day');
    expect(r.order, 1);
    expect(r.exercises[0].sets, 2);
    expect(r.exercises[0].substitutes, [sub]);
    expect(r.exercises[1].exerciseId, 'c');
  });

  test('a swapped-in substitute leaves the planned exercise in place', () {
    const sub = ExerciseRef(exerciseId: 'a2', exerciseName: 'Alt');
    const existing = Routine(
      id: 'r9',
      name: 'Push',
      order: 0,
      exercises: [
        RoutineExercise(
          exerciseId: 'a',
          exerciseName: 'Name a',
          sets: 3,
          substitutes: [sub],
        ),
      ],
    );
    // One set done on the planned exercise, two on the substitute.
    final w = _w([
      _e('a', [_s('1')]),
      _e('a2', [_s('2'), _s('3')]),
    ]);
    final r = DefaultWorkout.routineFrom(
      w,
      existing: existing,
      id: 'x',
      order: 0,
    );
    expect(r.exercises.length, 1);
    expect(r.exercises.single.exerciseId, 'a');
    expect(r.exercises.single.sets, 3);
  });

  test('matches is true once the routine was updated from the workout', () {
    final w = _w([
      _e('a', [_s('1'), _s('2')]),
    ]);
    final r = DefaultWorkout.routineFrom(w, id: 'r1', order: 0);
    expect(DefaultWorkout.matches(w, r), isTrue);
    expect(
      DefaultWorkout.matches(
        _w([
          _e('a', [_s('1')]),
        ]),
        r,
      ),
      isFalse,
    );
  });
}
