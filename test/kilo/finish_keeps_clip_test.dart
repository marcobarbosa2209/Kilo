import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/presentation/bloc/active_workout_cubit.dart';

class _MemoryRepo extends TrainRepository {
  final Map<String, Workout> store = {};

  _MemoryRepo() : super(HiveDBProvider());

  @override
  List<Workout> finishedWorkouts() =>
      store.values.where((w) => w.finishedAt != null).toList();

  @override
  Workout? activeWorkout() =>
      store.values.where((w) => w.finishedAt == null).firstOrNull;

  @override
  Future<void> saveWorkout(Workout w) async => store[w.id] = w;
}

void main() {
  test('finishing keeps an unchecked set that has a clip', () async {
    final repo = _MemoryRepo();
    final cubit = ActiveWorkoutCubit(repo);
    const sets = [
      WorkoutSet(id: 'done', weightKg: 60, reps: 8, done: true),
      WorkoutSet(id: 'clipped', clipId: 'clip-1'),
      WorkoutSet(id: 'empty'),
    ];
    await repo.saveWorkout(
      Workout(
        id: 'w',
        name: 'Legs',
        startedAt: DateTime(2026, 12, 4, 10),
        exercises: const [
          WorkoutExercise(
            id: 'we',
            exerciseId: 'ex',
            exerciseName: 'Squat',
            sets: sets,
          ),
        ],
      ),
    );
    final restored = ActiveWorkoutCubit(repo);
    final finished = await restored.finish();

    expect(finished, isNotNull);
    final kept = finished!.exercises.single.sets.map((s) => s.id);
    expect(kept, ['done', 'clipped']);
    await cubit.close();
    await restored.close();
  });

  test('an exercise with only clipped sets is not dropped', () async {
    final repo = _MemoryRepo();
    await repo.saveWorkout(
      Workout(
        id: 'w',
        name: 'Legs',
        startedAt: DateTime(2026, 12, 4, 10),
        exercises: const [
          WorkoutExercise(
            id: 'we',
            exerciseId: 'ex',
            exerciseName: 'Squat',
            sets: [WorkoutSet(id: 'clipped', clipId: 'clip-1')],
          ),
        ],
      ),
    );
    final cubit = ActiveWorkoutCubit(repo);
    final finished = await cubit.finish();
    expect(finished!.exercises.length, 1);
    await cubit.close();
  });
}
