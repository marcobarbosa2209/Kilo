import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/features/train/data/train_dbo.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';

/// Kilo: the exercise library (1,324 bundled dataset exercises, read-only,
/// plus his own) and every training record (routines, workouts, clips,
/// favourites), scoped to the active profile.
class TrainRepository {
  final HiveDBProvider _hive;
  final AssetBundle _assets;
  final _changes = StreamController<void>.broadcast();

  List<Exercise>? _dataset;

  TrainRepository(this._hive, {AssetBundle? assets})
    : _assets = assets ?? rootBundle;

  /// Fires after any write, so screens can reload.
  Stream<void> get changes => _changes.stream;

  void _changed() => _changes.add(null);

  // ---- Exercises ---------------------------------------------------------

  /// The bundled dataset, parsed once.
  Future<List<Exercise>> dataset() async {
    if (_dataset != null) return _dataset!;
    final raw = await _assets.loadString('assets/exercises/exercises.en.json');
    final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    _dataset = [
      for (final e in list)
        Exercise(
          id: e['id'] as String,
          name: e['name'] as String,
          bodyPart: e['body_part'] as String,
          equipment: e['equipment'] as String,
          target: e['target'] as String?,
          secondaryMuscles: (e['secondary_muscles'] as List).cast<String>(),
          steps: (e['steps'] as List).cast<String>(),
          image: e['image'] as String?,
          gif: e['gif'] as String?,
        ),
    ];
    return _dataset!;
  }

  List<Exercise> ownExercises() => [
    for (final d in _hive.customExerciseBox.values)
      if (d.deletedAt == null)
        Exercise(
          id: d.id,
          name: d.name,
          bodyPart: d.bodyPart,
          equipment: d.equipment,
          target: d.mainMuscle,
          localImagePath: d.localImagePath,
          notes: d.notes,
        ),
  ];

  /// Dataset plus own exercises; own ones first.
  Future<List<Exercise>> allExercises() async => [
    ...ownExercises(),
    ...await dataset(),
  ];

  Future<Exercise?> exerciseById(String id) async {
    if (id.startsWith('own-')) {
      return ownExercises().where((e) => e.id == id).firstOrNull;
    }
    return (await dataset()).where((e) => e.id == id).firstOrNull;
  }

  Future<Exercise> saveOwnExercise({
    String? id,
    required String name,
    required String bodyPart,
    required String equipment,
    String? mainMuscle,
    String? notes,
    String? localImagePath,
  }) async {
    final key = id ?? 'own-${IdGenerator.getUniqueID()}';
    await _hive.customExerciseBox.put(
      key,
      CustomExerciseDBO(
        id: key,
        name: name,
        bodyPart: bodyPart,
        equipment: equipment,
        mainMuscle: mainMuscle,
        notes: notes,
        localImagePath: localImagePath,
        updatedAt: DateTime.now(),
      ),
    );
    _changed();
    return (await exerciseById(key))!;
  }

  bool isFavourite(String exerciseId) =>
      _hive.favouriteExerciseBox.get(exerciseId) ?? false;

  Set<String> favourites() => {
    for (final k in _hive.favouriteExerciseBox.keys)
      if (_hive.favouriteExerciseBox.get(k) == true) k as String,
  };

  Future<bool> toggleFavourite(String exerciseId) async {
    final now = !isFavourite(exerciseId);
    if (now) {
      await _hive.favouriteExerciseBox.put(exerciseId, true);
    } else {
      await _hive.favouriteExerciseBox.delete(exerciseId);
    }
    _changed();
    return now;
  }

  // ---- Routines ----------------------------------------------------------

  List<Routine> routines() {
    final list = [
      for (final d in _hive.routineBox.values)
        if (d.deletedAt == null)
          Routine(
            id: d.id,
            name: d.name,
            order: d.order,
            exercises: [
              for (final e in d.exercises)
                RoutineExercise(
                  exerciseId: e.exerciseId,
                  exerciseName: e.exerciseName,
                  sets: e.sets,
                  warmupSets: e.warmupSets,
                  substitutes: [
                    for (var i = 0; i < (e.substituteIds?.length ?? 0); i++)
                      ExerciseRef(
                        exerciseId: e.substituteIds![i],
                        exerciseName: i < (e.substituteNames?.length ?? 0)
                            ? e.substituteNames![i]
                            : e.substituteIds![i],
                      ),
                  ],
                ),
            ],
          ),
    ]..sort((a, b) => a.order.compareTo(b.order));
    return list;
  }

  Future<Routine> saveRoutine(Routine r) async {
    final existing = _hive.routineBox.get(r.id);
    final now = DateTime.now();
    await _hive.routineBox.put(
      r.id,
      RoutineDBO(
        id: r.id,
        name: r.name,
        order: r.order,
        exercises: [
          for (final e in r.exercises)
            RoutineExerciseDBO(
              exerciseId: e.exerciseId,
              exerciseName: e.exerciseName,
              sets: e.sets,
              warmupSets: e.warmupSets,
              substituteIds: [for (final s in e.substitutes) s.exerciseId],
              substituteNames: [for (final s in e.substitutes) s.exerciseName],
            ),
        ],
        createdAt: existing?.createdAt ?? now,
        updatedAt: now,
      ),
    );
    _changed();
    return r;
  }

  /// Soft delete (sync); [restoreRoutine] undoes it.
  Future<void> deleteRoutine(String id) async {
    final d = _hive.routineBox.get(id);
    if (d == null) return;
    d
      ..deletedAt = DateTime.now()
      ..updatedAt = DateTime.now();
    await d.save();
    _changed();
  }

  Future<void> restoreRoutine(String id) async {
    final d = _hive.routineBox.get(id);
    if (d == null) return;
    d
      ..deletedAt = null
      ..updatedAt = DateTime.now();
    await d.save();
    _changed();
  }

  // ---- Workouts ----------------------------------------------------------

  static Workout _fromDBO(WorkoutDBO d) => Workout(
    id: d.id,
    routineId: d.routineId,
    name: d.name,
    startedAt: d.startedAt,
    finishedAt: d.finishedAt,
    exercises: [
      for (final e in d.exercises)
        WorkoutExercise(
          id: e.id,
          exerciseId: e.exerciseId,
          exerciseName: e.exerciseName,
          sets: [
            for (final s in e.sets)
              WorkoutSet(
                id: s.id,
                isWarmup: s.isWarmup,
                weightKg: s.weightKg,
                reps: s.reps,
                done: s.done,
                completedAt: s.completedAt,
                clipId: s.clipId,
              ),
          ],
        ),
    ],
  );

  static WorkoutDBO _toDBO(Workout w) => WorkoutDBO(
    id: w.id,
    routineId: w.routineId,
    name: w.name,
    startedAt: w.startedAt,
    finishedAt: w.finishedAt,
    updatedAt: DateTime.now(),
    exercises: [
      for (final e in w.exercises)
        WorkoutExerciseDBO(
          id: e.id,
          exerciseId: e.exerciseId,
          exerciseName: e.exerciseName,
          sets: [
            for (final s in e.sets)
              SetDBO(
                id: s.id,
                isWarmup: s.isWarmup,
                weightKg: s.weightKg,
                reps: s.reps,
                done: s.done,
                completedAt: s.completedAt,
                clipId: s.clipId,
              ),
          ],
        ),
    ],
  );

  /// All workouts not deleted, newest first.
  List<Workout> workouts() => [
    for (final d in _hive.workoutBox.values)
      if (d.deletedAt == null) _fromDBO(d),
  ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  List<Workout> finishedWorkouts() =>
      workouts().where((w) => w.finishedAt != null).toList();

  /// The workout in progress, if any (there is at most one).
  Workout? activeWorkout() =>
      workouts().where((w) => w.finishedAt == null).firstOrNull;

  Workout? workoutById(String id) {
    final d = _hive.workoutBox.get(id);
    return d == null || d.deletedAt != null ? null : _fromDBO(d);
  }

  Future<void> saveWorkout(Workout w) async {
    await _hive.workoutBox.put(w.id, _toDBO(w));
    _changed();
  }

  Future<void> deleteWorkout(String id) async {
    final d = _hive.workoutBox.get(id);
    if (d == null) return;
    d
      ..deletedAt = DateTime.now()
      ..updatedAt = DateTime.now();
    await d.save();
    _changed();
  }

  /// Undoes [deleteWorkout].
  Future<void> restoreWorkout(String id) async {
    final d = _hive.workoutBox.get(id);
    if (d == null) return;
    d
      ..deletedAt = null
      ..updatedAt = DateTime.now();
    await d.save();
    _changed();
  }

  // ---- Clips (Phase 6) ---------------------------------------------------

  ClipDBO? clip(String id) => _hive.clipBox.get(id);

  List<ClipDBO> clips() => _hive.clipBox.values.toList();

  Future<void> saveClip(ClipDBO c) async {
    await _hive.clipBox.put(c.id, c);
    _changed();
  }

  Future<void> deleteClip(String id) async {
    await _hive.clipBox.delete(id);
    _changed();
  }
}
