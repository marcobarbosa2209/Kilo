import 'package:hive_ce/hive.dart';

part 'train_dbo.g.dart';

// Kilo training records. Hive type ids 32-39 (30/31 are saved meals; 22 is
// retired). Every record carries id/updatedAt/deletedAt for sync.

/// One exercise in a routine.
@HiveType(typeId: 32)
class RoutineExerciseDBO {
  @HiveField(0)
  String exerciseId;
  @HiveField(1)
  String exerciseName;
  @HiveField(2)
  int sets;
  @HiveField(3)
  int warmupSets;

  /// Substitutes (ids and names in step). Null on records written before
  /// substitutes existed.
  @HiveField(4)
  List<String>? substituteIds;
  @HiveField(5)
  List<String>? substituteNames;

  RoutineExerciseDBO({
    required this.exerciseId,
    required this.exerciseName,
    required this.sets,
    required this.warmupSets,
    this.substituteIds,
    this.substituteNames,
  });
}

/// A routine: name and ordered exercises.
@HiveType(typeId: 33)
class RoutineDBO extends HiveObject {
  @HiveField(0)
  String id;
  @HiveField(1)
  String name;
  @HiveField(2)
  int order;
  @HiveField(3)
  List<RoutineExerciseDBO> exercises;
  @HiveField(4)
  DateTime createdAt;
  @HiveField(5)
  DateTime updatedAt;
  @HiveField(6)
  DateTime? deletedAt;

  RoutineDBO({
    required this.id,
    required this.name,
    required this.order,
    required this.exercises,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });
}

/// One set. Weight in kg (2.5 kg steps are a UI default, not a rule).
@HiveType(typeId: 34)
class SetDBO {
  @HiveField(0)
  String id;
  @HiveField(1)
  bool isWarmup;
  @HiveField(2)
  double? weightKg;
  @HiveField(3)
  int? reps;
  @HiveField(4)
  bool done;
  @HiveField(5)
  DateTime? completedAt;
  @HiveField(6)
  String? clipId;

  SetDBO({
    required this.id,
    required this.isWarmup,
    this.weightKg,
    this.reps,
    this.done = false,
    this.completedAt,
    this.clipId,
  });
}

/// One exercise inside a workout, with its sets in order.
@HiveType(typeId: 35)
class WorkoutExerciseDBO {
  @HiveField(0)
  String id;
  @HiveField(1)
  String exerciseId;
  @HiveField(2)
  String exerciseName;
  @HiveField(3)
  List<SetDBO> sets;

  WorkoutExerciseDBO({
    required this.id,
    required this.exerciseId,
    required this.exerciseName,
    required this.sets,
  });
}

/// One session. [finishedAt] null = in progress.
@HiveType(typeId: 36)
class WorkoutDBO extends HiveObject {
  @HiveField(0)
  String id;
  @HiveField(1)
  String? routineId;
  @HiveField(2)
  String name;
  @HiveField(3)
  DateTime startedAt;
  @HiveField(4)
  DateTime? finishedAt;
  @HiveField(5)
  List<WorkoutExerciseDBO> exercises;
  @HiveField(6)
  DateTime updatedAt;
  @HiveField(7)
  DateTime? deletedAt;

  WorkoutDBO({
    required this.id,
    this.routineId,
    required this.name,
    required this.startedAt,
    this.finishedAt,
    required this.exercises,
    required this.updatedAt,
    this.deletedAt,
  });
}

/// His own exercise (the dataset ones are read-only assets).
@HiveType(typeId: 37)
class CustomExerciseDBO extends HiveObject {
  @HiveField(0)
  String id;
  @HiveField(1)
  String name;
  @HiveField(2)
  String bodyPart;
  @HiveField(3)
  String equipment;
  @HiveField(4)
  String? mainMuscle;
  @HiveField(5)
  String? notes;
  @HiveField(6)
  String? localImagePath;
  @HiveField(7)
  DateTime updatedAt;
  @HiveField(8)
  DateTime? deletedAt;

  CustomExerciseDBO({
    required this.id,
    required this.name,
    required this.bodyPart,
    required this.equipment,
    this.mainMuscle,
    this.notes,
    this.localImagePath,
    required this.updatedAt,
    this.deletedAt,
  });
}

/// A clip of a set (Phase 6).
@HiveType(typeId: 38)
class ClipDBO extends HiveObject {
  @HiveField(0)
  String id;
  @HiveField(1)
  String setId;
  @HiveField(2)
  String workoutId;
  @HiveField(3)
  String exerciseId;
  @HiveField(4)
  String localPath;
  @HiveField(5)
  int durationMs;
  @HiveField(6)
  int bytes;
  @HiveField(7)
  int height;
  @HiveField(8)
  DateTime recordedAt;
  @HiveField(9)
  DateTime? backedUpAt;
  @HiveField(10)
  String? remotePath;

  ClipDBO({
    required this.id,
    required this.setId,
    required this.workoutId,
    required this.exerciseId,
    required this.localPath,
    required this.durationMs,
    required this.bytes,
    required this.height,
    required this.recordedAt,
    this.backedUpAt,
    this.remotePath,
  });
}
