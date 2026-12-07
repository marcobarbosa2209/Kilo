import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/domain/workout_math.dart';

class ActiveWorkoutState extends Equatable {
  /// The workout in progress, or null.
  final Workout? workout;

  /// When the rest timer ends (set when a set is checked), or null.
  final DateTime? restEndsAt;

  /// Ticks once a second while a workout runs, so timers redraw.
  final int tick;

  const ActiveWorkoutState({this.workout, this.restEndsAt, this.tick = 0});

  Duration? get restLeft {
    final end = restEndsAt;
    if (end == null) return null;
    final left = end.difference(DateTime.now());
    return left.isNegative ? null : left;
  }

  @override
  List<Object?> get props => [workout, restEndsAt, tick];
}

/// Kilo: the workout in progress. Every change is saved at once (the phone
/// can sleep or the app be killed mid-workout); the workout is resumed on
/// the next launch.
class ActiveWorkoutCubit extends Cubit<ActiveWorkoutState> {
  static const defaultRest = Duration(seconds: 90);

  final TrainRepository _repo;
  Timer? _ticker;

  ActiveWorkoutCubit(this._repo) : super(const ActiveWorkoutState()) {
    final active = _repo.activeWorkout();
    if (active != null) _set(active);
  }

  Workout? get workout => state.workout;

  void _set(Workout? w, {DateTime? restEndsAt, bool clearRest = false}) {
    emit(
      ActiveWorkoutState(
        workout: w,
        restEndsAt: clearRest ? null : (restEndsAt ?? state.restEndsAt),
        tick: state.tick,
      ),
    );
    if (w == null) {
      _ticker?.cancel();
      _ticker = null;
    } else {
      _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (isClosed) return;
        emit(
          ActiveWorkoutState(
            workout: state.workout,
            restEndsAt: state.restLeft == null ? null : state.restEndsAt,
            tick: state.tick + 1,
          ),
        );
      });
    }
  }

  Future<void> _save(
    Workout w, {
    DateTime? restEndsAt,
    bool clearRest = false,
  }) async {
    _set(w, restEndsAt: restEndsAt, clearRest: clearRest);
    await _repo.saveWorkout(w);
  }

  /// "Last time" for a set of an exercise in the workout in progress.
  SetFigure? lastTimeFor(WorkoutExercise e, WorkoutSet s) {
    final group = s.isWarmup ? e.warmups : e.workingSlots;
    return WorkoutMath.lastTime(
      e.exerciseId,
      _repo.finishedWorkouts(),
      warmup: s.isWarmup,
      index: group.indexWhere((x) => x.id == s.id),
      except: state.workout?.id,
    );
  }

  /// Starts an empty workout, or one from [routine] with its sets and
  /// warm-ups prefilled from last time.
  Future<Workout> start({Routine? routine}) async {
    final existing = state.workout;
    if (existing != null) return existing;
    final history = _repo.finishedWorkouts();
    final exercises = <WorkoutExercise>[
      for (final re in routine?.exercises ?? const <RoutineExercise>[])
        _newExercise(
          re.exerciseId,
          re.exerciseName,
          re.sets,
          re.warmupSets,
          history,
        ),
    ];
    final w = Workout(
      id: IdGenerator.getUniqueID(),
      routineId: routine?.id,
      name: routine?.name ?? 'Workout',
      startedAt: DateTime.now(),
      exercises: exercises,
    );
    await _save(w, clearRest: true);
    return w;
  }

  WorkoutExercise _newExercise(
    String exerciseId,
    String name,
    int sets,
    int warmups,
    List<Workout> history,
  ) {
    // Empty fields show last time as a placeholder (looked up live by
    // [lastTimeFor]); nothing is prefilled into the values themselves.
    WorkoutSet make(bool warm) =>
        WorkoutSet(id: IdGenerator.getUniqueID(), isWarmup: warm);

    return WorkoutExercise(
      id: IdGenerator.getUniqueID(),
      exerciseId: exerciseId,
      exerciseName: name,
      sets: [
        for (var i = 0; i < warmups; i++) make(true),
        for (var i = 0; i < sets; i++) make(false),
      ],
    );
  }

  Future<void> addExercise(Exercise e, {int sets = 3}) async {
    final w = state.workout ?? await start();
    final we = _newExercise(
      e.id,
      e.displayName,
      sets,
      0,
      _repo.finishedWorkouts(),
    );
    await _save(w.copyWith(exercises: [...w.exercises, we]));
  }

  Future<void> removeExercise(String workoutExerciseId) async {
    final w = state.workout;
    if (w == null) return;
    await _save(
      w.copyWith(
        exercises: w.exercises.where((e) => e.id != workoutExerciseId).toList(),
      ),
    );
  }

  Future<void> moveExercise(int from, int to) async {
    final w = state.workout;
    if (w == null) return;
    final list = List.of(w.exercises);
    list.insert(to, list.removeAt(from));
    await _save(w.copyWith(exercises: list));
  }

  /// The routine exercise [e] was planned as (it, or one of its
  /// substitutes), when the workout came from a routine.
  RoutineExercise? plannedFor(WorkoutExercise e) {
    final routineId = state.workout?.routineId;
    if (routineId == null) return null;
    for (final r in _repo.routines()) {
      if (r.id != routineId) continue;
      for (final re in r.exercises) {
        if (re.covers(e.exerciseId)) return re;
      }
    }
    return null;
  }

  /// Swaps an exercise for [to] (the machine is taken). Sets already done
  /// (or with a clip) stay with the old exercise; the rest move to the new
  /// one, emptied, right below it. Returns the workout before the swap, for
  /// Undo ([restore]).
  Future<Workout?> swapExercise(
    String workoutExerciseId,
    ExerciseRef to,
  ) async {
    final w = state.workout;
    if (w == null) return null;
    final i = w.exercises.indexWhere((x) => x.id == workoutExerciseId);
    if (i < 0) return null;
    final e = w.exercises[i];
    if (e.exerciseId == to.exerciseId) return null;
    bool keep(WorkoutSet s) => s.done || s.clipId != null;
    final kept = e.sets.where(keep).toList();
    var moved = [
      for (final s in e.sets)
        if (!keep(s))
          WorkoutSet(id: IdGenerator.getUniqueID(), isWarmup: s.isWarmup),
    ];
    if (moved.isEmpty) {
      final n = e.workingSlots.isEmpty ? 1 : e.workingSlots.length;
      moved = [
        for (var j = 0; j < n; j++) WorkoutSet(id: IdGenerator.getUniqueID()),
      ];
    }
    final fresh = WorkoutExercise(
      id: IdGenerator.getUniqueID(),
      exerciseId: to.exerciseId,
      exerciseName: to.exerciseName,
      sets: moved,
    );
    final list = List.of(w.exercises);
    if (kept.isEmpty) {
      list[i] = fresh;
    } else {
      list[i] = e.copyWith(sets: kept);
      list.insert(i + 1, fresh);
    }
    await _save(w.copyWith(exercises: list));
    return w;
  }

  /// Puts back a workout returned by [swapExercise] (Undo).
  Future<void> restore(Workout previous) async {
    if (state.workout?.id != previous.id) return;
    await _save(previous);
  }

  /// Adds a working set (or a warm-up, which sits above the numbered sets).
  Future<void> addSet(String workoutExerciseId, {bool warmup = false}) async {
    await _updateExercise(workoutExerciseId, (e) {
      final s = WorkoutSet(id: IdGenerator.getUniqueID(), isWarmup: warmup);
      final sets = List.of(e.sets);
      if (warmup) {
        final lastWarm = sets.lastIndexWhere((x) => x.isWarmup);
        sets.insert(lastWarm + 1, s);
      } else {
        sets.add(s);
      }
      return e.copyWith(sets: sets);
    });
  }

  Future<void> removeSet(String workoutExerciseId, String setId) async {
    await _updateExercise(
      workoutExerciseId,
      (e) => e.copyWith(sets: e.sets.where((s) => s.id != setId).toList()),
    );
  }

  Future<void> updateSet(
    String workoutExerciseId,
    String setId, {
    double? weightKg,
    int? reps,
  }) async {
    await _updateExercise(
      workoutExerciseId,
      (e) => e.copyWith(
        sets: [
          for (final s in e.sets)
            s.id == setId ? s.copyWith(weightKg: weightKg, reps: reps) : s,
        ],
      ),
    );
  }

  /// Checks or unchecks a set. Checking an empty set takes last time's
  /// figures (repeating last time is one tap) and starts the rest timer.
  Future<void> toggleDone(String workoutExerciseId, String setId) async {
    final w = state.workout;
    if (w == null) return;
    final e = w.exercises.firstWhere((x) => x.id == workoutExerciseId);
    final s = e.sets.firstWhere((x) => x.id == setId);
    final nowDone = !s.done;
    final last = lastTimeFor(e, s);
    final updated = nowDone
        ? s.copyWith(
            done: true,
            completedAt: DateTime.now(),
            weightKg: s.weightKg ?? last?.weightKg,
            reps: s.reps ?? last?.reps,
          )
        : WorkoutSet(
            id: s.id,
            isWarmup: s.isWarmup,
            weightKg: s.weightKg,
            reps: s.reps,
            clipId: s.clipId,
          );
    if (nowDone && (updated.weightKg == null || updated.reps == null)) {
      // Nothing to log yet: needs a weight and reps first.
      return;
    }
    final next = w.copyWith(
      exercises: [
        for (final x in w.exercises)
          x.id == workoutExerciseId
              ? x.copyWith(
                  sets: [for (final y in x.sets) y.id == setId ? updated : y],
                )
              : x,
      ],
    );
    await _save(
      next,
      restEndsAt: nowDone ? DateTime.now().add(defaultRest) : null,
      clearRest: !nowDone,
    );
  }

  void skipRest() => _set(state.workout, clearRest: true);

  void addRest(Duration d) {
    final end = state.restEndsAt ?? DateTime.now();
    _set(state.workout, restEndsAt: end.add(d));
  }

  Future<void> attachClip(
    String workoutExerciseId,
    String setId,
    String? clipId,
  ) => _updateExercise(
    workoutExerciseId,
    (e) => e.copyWith(
      sets: [
        for (final s in e.sets)
          s.id == setId
              ? s.copyWith(clipId: clipId, clearClip: clipId == null)
              : s,
      ],
    ),
  );

  Future<void> rename(String name) async {
    final w = state.workout;
    if (w == null || name.trim().isEmpty) return;
    await _save(w.copyWith(name: name.trim()));
  }

  /// Finishes the workout. Unchecked empty sets are dropped; returns the
  /// finished workout for the summary.
  Future<Workout?> finish() async {
    final w = state.workout;
    if (w == null) return null;
    final finished = w.copyWith(
      finishedAt: DateTime.now(),
      exercises: [
        for (final e in w.exercises)
          // A set with a clip stays even when it was never checked: the
          // video must not vanish when the workout is finished.
          e.copyWith(
            sets: e.sets.where((s) => s.done || s.clipId != null).toList(),
          ),
      ].where((e) => e.sets.isNotEmpty).toList(),
    );
    await _repo.saveWorkout(finished);
    _set(null, clearRest: true);
    return finished;
  }

  /// Throws the workout in progress away.
  Future<void> discard() async {
    final w = state.workout;
    if (w == null) return;
    await _repo.deleteWorkout(w.id);
    _set(null, clearRest: true);
  }

  Future<void> _updateExercise(
    String id,
    WorkoutExercise Function(WorkoutExercise) change,
  ) async {
    final w = state.workout;
    if (w == null) return;
    await _save(
      w.copyWith(
        exercises: [for (final e in w.exercises) e.id == id ? change(e) : e],
      ),
    );
  }

  @override
  Future<void> close() {
    _ticker?.cancel();
    return super.close();
  }
}
