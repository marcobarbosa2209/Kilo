import 'package:opennutritracker/features/train/domain/train_entities.dart';

/// Turns a finished workout into the routine it starts from: "set as
/// default workout". Exercises keep the workout's order; each one takes the
/// number of working sets and warm-ups actually done. Substitutes of the
/// routine's own exercises are kept, and an exercise that was only a
/// substitute in the workout (swapped when the machine was taken) leaves its
/// planned exercise in place.
abstract final class DefaultWorkout {
  static List<RoutineExercise> exercisesOf(Workout w, Routine? existing) {
    final planned = existing?.exercises ?? const <RoutineExercise>[];
    final out = <RoutineExercise>[];
    final at = <String, int>{};
    for (final e in w.exercises) {
      final working = e.workingSlots.length;
      final warm = e.warmups.length;
      if (working == 0 && warm == 0) continue;
      RoutineExercise? base;
      for (final re in planned) {
        if (re.exerciseId == e.exerciseId) base = re;
      }
      base ??= planned.where((re) => re.covers(e.exerciseId)).firstOrNull;
      final key = base?.exerciseId ?? e.exerciseId;
      final i = at[key];
      if (i != null) {
        out[i] = out[i].copyWith(
          sets: out[i].sets + working,
          warmupSets: out[i].warmupSets + warm,
        );
        continue;
      }
      at[key] = out.length;
      out.add(
        base != null
            ? base.copyWith(sets: working, warmupSets: warm)
            : RoutineExercise(
                exerciseId: e.exerciseId,
                exerciseName: e.exerciseName,
                sets: working,
                warmupSets: warm,
              ),
      );
    }
    return [for (final re in out) re.sets == 0 ? re.copyWith(sets: 1) : re];
  }

  /// The routine [w] would make: [existing] updated, or a new one.
  static Routine routineFrom(
    Workout w, {
    Routine? existing,
    required String id,
    required int order,
  }) => Routine(
    id: existing?.id ?? id,
    name: existing?.name ?? w.name,
    order: existing?.order ?? order,
    exercises: exercisesOf(w, existing),
  );

  /// True when [r] already is what [w] would make it.
  static bool matches(Workout w, Routine r) =>
      routineFrom(w, existing: r, id: r.id, order: r.order) == r;
}
