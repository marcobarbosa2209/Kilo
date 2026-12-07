import 'package:opennutritracker/features/train/domain/train_entities.dart';

/// One working set read for display: weight then reps.
class SetFigure {
  final double weightKg;
  final int reps;

  const SetFigure(this.weightKg, this.reps);

  double get volume => weightKg * reps;

  @override
  bool operator ==(Object other) =>
      other is SetFigure && other.weightKg == weightKg && other.reps == reps;

  @override
  int get hashCode => Object.hash(weightKg, reps);

  @override
  String toString() => '$weightKg x $reps';
}

/// One workout's sets of one exercise, for the per-set chart.
class ExerciseSession {
  final Workout workout;
  final WorkoutExercise exercise;

  const ExerciseSession(this.workout, this.exercise);

  List<SetFigure> get workingSets => WorkoutMath.workingSets(exercise);
  List<WorkoutSet> get warmups =>
      exercise.sets.where((s) => s.isWarmup).toList();
  SetFigure? get topSet => WorkoutMath.topSet(exercise);
}

/// Kilo's derived numbers. Warm-up sets are never counted: not in top set,
/// best set, volume, set counts or the chart.
abstract final class WorkoutMath {
  /// Done, non-warm-up sets with a weight and reps, in the order done.
  static List<SetFigure> workingSets(WorkoutExercise e) => [
    for (final s in e.sets)
      if (s.isWorking) SetFigure(s.weightKg!, s.reps!),
  ];

  /// Heaviest working set; ties go to most reps, then the earliest.
  static SetFigure? topSet(WorkoutExercise e) {
    SetFigure? best;
    for (final s in workingSets(e)) {
      if (best == null ||
          s.weightKg > best.weightKg ||
          (s.weightKg == best.weightKg && s.reps > best.reps)) {
        best = s;
      }
    }
    return best;
  }

  /// Sum of kg x reps over working sets.
  static double volume(WorkoutExercise e) =>
      workingSets(e).fold(0, (sum, s) => sum + s.volume);

  static double workoutVolume(Workout w) =>
      w.exercises.fold(0, (sum, e) => sum + volume(e));

  static int setCount(WorkoutExercise e) => workingSets(e).length;

  static int workoutSetCount(Workout w) =>
      w.exercises.fold(0, (sum, e) => sum + setCount(e));

  static int warmupCount(WorkoutExercise e) =>
      e.sets.where((s) => s.isWarmup).length;

  /// Finished workouts containing [exerciseId], newest first, excluding
  /// [except] (the workout in progress).
  static List<ExerciseSession> sessionsOf(
    String exerciseId,
    Iterable<Workout> workouts, {
    String? except,
  }) {
    final list = <ExerciseSession>[];
    for (final w in workouts) {
      if (w.finishedAt == null || w.id == except) continue;
      for (final e in w.exercises) {
        if (e.exerciseId == exerciseId) {
          list.add(ExerciseSession(w, e));
          break;
        }
      }
    }
    list.sort((a, b) => b.workout.startedAt.compareTo(a.workout.startedAt));
    return list;
  }

  /// "Last time" for the [index]-th set of its kind (working or warm-up)
  /// of [exerciseId]: the same set of the most recent finished workout that
  /// has that exercise. Working sets match working sets by order,
  /// warm-ups match warm-ups.
  static SetFigure? lastTime(
    String exerciseId,
    Iterable<Workout> workouts, {
    required bool warmup,
    required int index,
    String? except,
  }) {
    final sessions = sessionsOf(exerciseId, workouts, except: except);
    if (sessions.isEmpty) return null;
    final sets = [
      for (final s in sessions.first.exercise.sets)
        if (s.isWarmup == warmup &&
            s.done &&
            s.weightKg != null &&
            s.reps != null)
          SetFigure(s.weightKg!, s.reps!),
    ];
    return index < sets.length ? sets[index] : null;
  }

  /// The last [count] finished workouts with the exercise, oldest first,
  /// for the per-set chart (one column per workout, one dot per working
  /// set).
  static List<ExerciseSession> chartSessions(
    String exerciseId,
    Iterable<Workout> workouts, {
    int count = 7,
  }) => sessionsOf(exerciseId, workouts).take(count).toList().reversed.toList();

  /// Best set ever (by weight, then reps) across finished workouts.
  static SetFigure? bestEver(String exerciseId, Iterable<Workout> workouts) {
    SetFigure? best;
    for (final s in sessionsOf(exerciseId, workouts)) {
      final t = s.topSet;
      if (t == null) continue;
      if (best == null ||
          t.weightKg > best.weightKg ||
          (t.weightKg == best.weightKg && t.reps > best.reps)) {
        best = t;
      }
    }
    return best;
  }
}
