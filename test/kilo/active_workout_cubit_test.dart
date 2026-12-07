import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/domain/workout_math.dart';
import 'package:opennutritracker/features/train/presentation/bloc/active_workout_cubit.dart';

class _MemoryRepo extends TrainRepository {
  final Map<String, Workout> store = {};
  List<Routine> routineList = const [];

  _MemoryRepo() : super(HiveDBProvider());

  @override
  List<Workout> workouts() => store.values.toList();

  @override
  List<Workout> finishedWorkouts() =>
      store.values.where((w) => w.finishedAt != null).toList();

  @override
  Workout? activeWorkout() =>
      store.values.where((w) => w.finishedAt == null).firstOrNull;

  @override
  Future<void> saveWorkout(Workout w) async => store[w.id] = w;

  @override
  Future<void> deleteWorkout(String id) async => store.remove(id);

  @override
  List<Routine> routines() => routineList;
}

WorkoutSet _s(double kg, int reps, {bool warm = false}) => WorkoutSet(
  id: '$kg-$reps-$warm',
  isWarmup: warm,
  weightKg: kg,
  reps: reps,
  done: true,
);

void main() {
  late _MemoryRepo repo;
  late ActiveWorkoutCubit cubit;
  const routine = Routine(
    id: 'r1',
    name: 'Pull',
    order: 0,
    exercises: [
      RoutineExercise(
        exerciseId: '0027',
        exerciseName: 'Barbell row',
        sets: 2,
        warmupSets: 1,
      ),
    ],
  );

  setUp(() {
    repo = _MemoryRepo();
    repo.store['old'] = Workout(
      id: 'old',
      routineId: 'r1',
      name: 'Pull',
      startedAt: DateTime(2026, 11, 23),
      finishedAt: DateTime(2026, 11, 23, 1),
      exercises: [
        WorkoutExercise(
          id: 'oe',
          exerciseId: '0027',
          exerciseName: 'Barbell row',
          sets: [_s(40, 10, warm: true), _s(60, 8), _s(60, 7)],
        ),
      ],
    );
    cubit = ActiveWorkoutCubit(repo);
  });

  tearDown(() => cubit.close());

  test('starting from a routine creates its warm-ups and sets', () async {
    final w = await cubit.start(routine: routine);
    expect(w.name, 'Pull');
    final e = w.exercises.single;
    expect(e.warmups, hasLength(1));
    expect(e.workingSlots, hasLength(2));
    expect(e.sets.every((s) => !s.done && s.weightKg == null), isTrue);
  });

  test('checking an empty set fills it from last time', () async {
    final w = await cubit.start(routine: routine);
    final e = w.exercises.single;
    final first = e.workingSlots.first;
    await cubit.toggleDone(e.id, first.id);
    final done = cubit.state.workout!.exercises.single.workingSlots.first;
    expect(done.done, isTrue);
    expect(done.weightKg, 60);
    expect(done.reps, 8);
    expect(cubit.state.restEndsAt, isNotNull);
  });

  test('finish drops unchecked sets; warm-ups are not in the volume', () async {
    final w = await cubit.start(routine: routine);
    final e = w.exercises.single;
    await cubit.toggleDone(e.id, e.warmups.first.id); // warm-up, 40 x 10
    await cubit.toggleDone(e.id, e.workingSlots.first.id); // 60 x 8
    final finished = (await cubit.finish())!;
    expect(finished.exercises.single.sets, hasLength(2));
    expect(finished.finishedAt, isNotNull);
    expect(WorkoutMath.workoutVolume(finished), 60 * 8);
    expect(WorkoutMath.workoutSetCount(finished), 1);
    expect(cubit.state.workout, isNull);
  });

  group('substitutes', () {
    const legPress = ExerciseRef(exerciseId: '0739', exerciseName: 'Leg press');
    const withSub = Routine(
      id: 'r2',
      name: 'Legs',
      order: 1,
      exercises: [
        RoutineExercise(
          exerciseId: '0043',
          exerciseName: 'Squat',
          sets: 3,
          warmupSets: 1,
          substitutes: [legPress],
        ),
      ],
    );

    setUp(() => repo.routineList = [withSub]);

    test('a swapped exercise still finds its plan', () async {
      await cubit.start(routine: withSub);
      final e = cubit.workout!.exercises.single;
      expect(cubit.plannedFor(e)?.substitutes, [legPress]);
      await cubit.swapExercise(e.id, legPress);
      final swapped = cubit.workout!.exercises.single;
      expect(swapped.exerciseId, '0739');
      expect(cubit.plannedFor(swapped)?.exerciseId, '0043');
    });

    test('nothing done: replaced in place with the same sets', () async {
      await cubit.start(routine: withSub);
      final e = cubit.workout!.exercises.single;
      await cubit.swapExercise(e.id, legPress);
      final list = cubit.workout!.exercises;
      expect(list, hasLength(1));
      expect(list.single.exerciseName, 'Leg press');
      expect(list.single.warmups, hasLength(1));
      expect(list.single.workingSlots, hasLength(3));
    });

    test('done sets stay; the rest move to the substitute', () async {
      await cubit.start(routine: withSub);
      var e = cubit.workout!.exercises.single;
      final first = e.workingSlots.first;
      await cubit.updateSet(e.id, first.id, weightKg: 100, reps: 5);
      await cubit.toggleDone(e.id, first.id);
      e = cubit.workout!.exercises.single;
      final before = await cubit.swapExercise(e.id, legPress);
      final list = cubit.workout!.exercises;
      expect(list.map((x) => x.exerciseName), ['Squat', 'Leg press']);
      expect(list.first.sets.single.weightKg, 100);
      expect(list.last.warmups, hasLength(1));
      expect(list.last.workingSlots, hasLength(2));
      expect(list.last.sets.every((s) => !s.done && s.weightKg == null), true);

      await cubit.restore(before!);
      expect(cubit.workout!.exercises.single.exerciseName, 'Squat');
    });
  });
}
