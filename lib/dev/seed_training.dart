import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';

/// Dev only (lib/dev): Push / Pull / Legs routines and eight weeks of
/// workouts with warm-ups and slowly rising weights, so the training screens
/// have history, "last time" and a full 7-workout chart to show.
Future<void> seedTrainingDemo() async {
  final repo = locator<TrainRepository>();
  if (repo.routines().isNotEmpty) return;

  const plans = {
    'Push': [
      ('0025', 'Barbell bench press', 4, 1, 60.0, 8),
      ('0314', 'Dumbbell incline bench press', 3, 0, 22.5, 10),
      ('0091', 'Barbell seated overhead press', 3, 1, 35.0, 8),
      ('0464', 'Front plank with twist', 3, 0, 0.0, 12),
    ],
    'Pull': [
      ('0027', 'Barbell bent over row', 4, 1, 55.0, 8),
      ('0198', 'Cable pulldown', 3, 0, 50.0, 10),
      ('0861', 'Cable seated row', 4, 0, 45.0, 10),
      ('0203', 'Cable rear delt row (with rope)', 3, 0, 17.5, 15),
      ('0294', 'Dumbbell biceps curl', 3, 0, 12.0, 10),
    ],
    'Legs': [
      ('0043', 'Barbell full squat', 4, 1, 80.0, 6),
      ('0032', 'Barbell deadlift', 3, 1, 100.0, 5),
      ('0585', 'Lever leg extension', 3, 0, 40.0, 12),
    ],
  };

  var order = 0;
  final routines = <String, Routine>{};
  for (final entry in plans.entries) {
    final r = Routine(
      id: IdGenerator.getUniqueID(),
      name: entry.key,
      order: order++,
      exercises: [
        for (final (id, name, sets, warm, _, _) in entry.value)
          RoutineExercise(
            exerciseId: id,
            exerciseName: name,
            sets: sets,
            warmupSets: warm,
          ),
      ],
    );
    await repo.saveRoutine(r);
    routines[entry.key] = r;
  }

  // Three sessions a week (Mon Push, Wed Pull, Sat Legs) for 8 weeks,
  // ending yesterday or earlier; +2.5 kg every two weeks.
  final today = DateTime.now();
  final start = DateTime(
    today.year,
    today.month,
    today.day,
  ).subtract(const Duration(days: 56));
  const pattern = {1: 'Push', 3: 'Pull', 6: 'Legs'};
  for (var d = 0; d < 56; d++) {
    final day = start.add(Duration(days: d));
    final name = pattern[day.weekday];
    if (name == null) continue;
    final step = (d ~/ 14) * 2.5;
    final startedAt = DateTime(day.year, day.month, day.day, 18, 5);
    final exercises = <WorkoutExercise>[];
    for (final (id, exName, sets, warm, kg, reps) in plans[name]!) {
      final weight = kg == 0 ? 0.0 : kg + step;
      exercises.add(
        WorkoutExercise(
          id: IdGenerator.getUniqueID(),
          exerciseId: id,
          exerciseName: exName,
          sets: [
            for (var i = 0; i < warm; i++)
              WorkoutSet(
                id: IdGenerator.getUniqueID(),
                isWarmup: true,
                weightKg: (weight * .6 / 2.5).round() * 2.5,
                reps: 10,
                done: true,
                completedAt: startedAt,
              ),
            for (var i = 0; i < sets; i++)
              WorkoutSet(
                id: IdGenerator.getUniqueID(),
                weightKg: weight,
                // The last set often loses a rep or two.
                reps: i == sets - 1 && d.isEven ? reps - 1 : reps,
                done: true,
                completedAt: startedAt,
              ),
          ],
        ),
      );
    }
    await repo.saveWorkout(
      Workout(
        id: IdGenerator.getUniqueID(),
        routineId: routines[name]!.id,
        name: name,
        startedAt: startedAt,
        finishedAt: startedAt.add(Duration(minutes: 45 + d % 12)),
        exercises: exercises,
      ),
    );
  }
}
