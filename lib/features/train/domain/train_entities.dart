import 'package:equatable/equatable.dart';

/// An exercise: from the bundled dataset (id "0027") or his own ("own-…").
class Exercise extends Equatable {
  final String id;
  final String name;
  final String bodyPart;
  final String equipment;

  /// Main muscle (dataset `target`); null when unknown (own exercises).
  final String? target;
  final List<String> secondaryMuscles;
  final List<String> steps;

  /// Still file name in assets/exercises/images (dataset only).
  final String? image;

  /// GIF file name in the dataset repository (dataset only).
  final String? gif;

  /// Own exercises: photo path (relative, see LocalPhoto) and notes.
  final String? localImagePath;
  final String? notes;

  const Exercise({
    required this.id,
    required this.name,
    required this.bodyPart,
    required this.equipment,
    this.target,
    this.secondaryMuscles = const [],
    this.steps = const [],
    this.image,
    this.gif,
    this.localImagePath,
    this.notes,
  });

  bool get isOwn => id.startsWith('own-');

  /// Dataset names are lower case ("cable rear delt row (with rope)");
  /// the design capitalises the first letter only.
  String get displayName =>
      name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);

  static String capitalise(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  @override
  List<Object?> get props => [id, name, bodyPart, equipment, target];
}

/// An exercise referred to by id and display name (a routine substitute).
class ExerciseRef extends Equatable {
  final String exerciseId;
  final String exerciseName;

  const ExerciseRef({required this.exerciseId, required this.exerciseName});

  @override
  List<Object?> get props => [exerciseId, exerciseName];
}

class RoutineExercise extends Equatable {
  final String exerciseId;
  final String exerciseName;
  final int sets;
  final int warmupSets;

  /// Exercises he can do instead when the machine is taken, in order.
  final List<ExerciseRef> substitutes;

  const RoutineExercise({
    required this.exerciseId,
    required this.exerciseName,
    required this.sets,
    this.warmupSets = 0,
    this.substitutes = const [],
  });

  /// The planned exercise first, then its substitutes.
  List<ExerciseRef> get options => [
    ExerciseRef(exerciseId: exerciseId, exerciseName: exerciseName),
    ...substitutes,
  ];

  /// True when [id] is this exercise or one of its substitutes.
  bool covers(String id) =>
      id == exerciseId || substitutes.any((s) => s.exerciseId == id);

  RoutineExercise copyWith({
    int? sets,
    int? warmupSets,
    List<ExerciseRef>? substitutes,
  }) => RoutineExercise(
    exerciseId: exerciseId,
    exerciseName: exerciseName,
    sets: sets ?? this.sets,
    warmupSets: warmupSets ?? this.warmupSets,
    substitutes: substitutes ?? this.substitutes,
  );

  @override
  List<Object?> get props => [
    exerciseId,
    exerciseName,
    sets,
    warmupSets,
    substitutes,
  ];
}

class Routine extends Equatable {
  final String id;
  final String name;
  final int order;
  final List<RoutineExercise> exercises;

  const Routine({
    required this.id,
    required this.name,
    required this.order,
    required this.exercises,
  });

  Routine copyWith({
    String? name,
    int? order,
    List<RoutineExercise>? exercises,
  }) => Routine(
    id: id,
    name: name ?? this.name,
    order: order ?? this.order,
    exercises: exercises ?? this.exercises,
  );

  @override
  List<Object?> get props => [id, name, order, exercises];
}

class WorkoutSet extends Equatable {
  final String id;
  final bool isWarmup;
  final double? weightKg;
  final int? reps;
  final bool done;
  final DateTime? completedAt;
  final String? clipId;

  const WorkoutSet({
    required this.id,
    this.isWarmup = false,
    this.weightKg,
    this.reps,
    this.done = false,
    this.completedAt,
    this.clipId,
  });

  /// Done and not a warm-up: the only sets that count.
  bool get isWorking => done && !isWarmup && weightKg != null && reps != null;

  WorkoutSet copyWith({
    double? weightKg,
    int? reps,
    bool? done,
    DateTime? completedAt,
    String? clipId,
    bool clearClip = false,
  }) => WorkoutSet(
    id: id,
    isWarmup: isWarmup,
    weightKg: weightKg ?? this.weightKg,
    reps: reps ?? this.reps,
    done: done ?? this.done,
    completedAt: completedAt ?? this.completedAt,
    clipId: clearClip ? null : (clipId ?? this.clipId),
  );

  @override
  List<Object?> get props => [
    id,
    isWarmup,
    weightKg,
    reps,
    done,
    completedAt,
    clipId,
  ];
}

class WorkoutExercise extends Equatable {
  final String id;
  final String exerciseId;
  final String exerciseName;
  final List<WorkoutSet> sets;

  const WorkoutExercise({
    required this.id,
    required this.exerciseId,
    required this.exerciseName,
    required this.sets,
  });

  /// Warm-ups first, then working sets, each group in the order done.
  List<WorkoutSet> get warmups => sets.where((s) => s.isWarmup).toList();
  List<WorkoutSet> get workingSlots => sets.where((s) => !s.isWarmup).toList();

  WorkoutExercise copyWith({List<WorkoutSet>? sets}) => WorkoutExercise(
    id: id,
    exerciseId: exerciseId,
    exerciseName: exerciseName,
    sets: sets ?? this.sets,
  );

  @override
  List<Object?> get props => [id, exerciseId, exerciseName, sets];
}

class Workout extends Equatable {
  final String id;
  final String? routineId;
  final String name;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final List<WorkoutExercise> exercises;

  const Workout({
    required this.id,
    this.routineId,
    required this.name,
    required this.startedAt,
    this.finishedAt,
    required this.exercises,
  });

  bool get isActive => finishedAt == null;

  Duration get duration => (finishedAt ?? DateTime.now()).difference(startedAt);

  Workout copyWith({
    String? name,
    DateTime? finishedAt,
    List<WorkoutExercise>? exercises,
  }) => Workout(
    id: id,
    routineId: routineId,
    name: name ?? this.name,
    startedAt: startedAt,
    finishedAt: finishedAt ?? this.finishedAt,
    exercises: exercises ?? this.exercises,
  );

  @override
  List<Object?> get props => [
    id,
    routineId,
    name,
    startedAt,
    finishedAt,
    exercises,
  ];
}
