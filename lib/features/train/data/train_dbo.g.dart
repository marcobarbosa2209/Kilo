// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'train_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class RoutineExerciseDBOAdapter extends TypeAdapter<RoutineExerciseDBO> {
  @override
  final typeId = 32;

  @override
  RoutineExerciseDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return RoutineExerciseDBO(
      exerciseId: fields[0] as String,
      exerciseName: fields[1] as String,
      sets: (fields[2] as num).toInt(),
      warmupSets: (fields[3] as num).toInt(),
      substituteIds: (fields[4] as List?)?.cast<String>(),
      substituteNames: (fields[5] as List?)?.cast<String>(),
    );
  }

  @override
  void write(BinaryWriter writer, RoutineExerciseDBO obj) {
    writer
      ..writeByte(6)
      ..writeByte(0)
      ..write(obj.exerciseId)
      ..writeByte(1)
      ..write(obj.exerciseName)
      ..writeByte(2)
      ..write(obj.sets)
      ..writeByte(3)
      ..write(obj.warmupSets)
      ..writeByte(4)
      ..write(obj.substituteIds)
      ..writeByte(5)
      ..write(obj.substituteNames);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoutineExerciseDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class RoutineDBOAdapter extends TypeAdapter<RoutineDBO> {
  @override
  final typeId = 33;

  @override
  RoutineDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return RoutineDBO(
      id: fields[0] as String,
      name: fields[1] as String,
      order: (fields[2] as num).toInt(),
      exercises: (fields[3] as List).cast<RoutineExerciseDBO>(),
      createdAt: fields[4] as DateTime,
      updatedAt: fields[5] as DateTime,
      deletedAt: fields[6] as DateTime?,
    );
  }

  @override
  void write(BinaryWriter writer, RoutineDBO obj) {
    writer
      ..writeByte(7)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.order)
      ..writeByte(3)
      ..write(obj.exercises)
      ..writeByte(4)
      ..write(obj.createdAt)
      ..writeByte(5)
      ..write(obj.updatedAt)
      ..writeByte(6)
      ..write(obj.deletedAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RoutineDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class SetDBOAdapter extends TypeAdapter<SetDBO> {
  @override
  final typeId = 34;

  @override
  SetDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return SetDBO(
      id: fields[0] as String,
      isWarmup: fields[1] as bool,
      weightKg: (fields[2] as num?)?.toDouble(),
      reps: (fields[3] as num?)?.toInt(),
      done: fields[4] == null ? false : fields[4] as bool,
      completedAt: fields[5] as DateTime?,
      clipId: fields[6] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, SetDBO obj) {
    writer
      ..writeByte(7)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.isWarmup)
      ..writeByte(2)
      ..write(obj.weightKg)
      ..writeByte(3)
      ..write(obj.reps)
      ..writeByte(4)
      ..write(obj.done)
      ..writeByte(5)
      ..write(obj.completedAt)
      ..writeByte(6)
      ..write(obj.clipId);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SetDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class WorkoutExerciseDBOAdapter extends TypeAdapter<WorkoutExerciseDBO> {
  @override
  final typeId = 35;

  @override
  WorkoutExerciseDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return WorkoutExerciseDBO(
      id: fields[0] as String,
      exerciseId: fields[1] as String,
      exerciseName: fields[2] as String,
      sets: (fields[3] as List).cast<SetDBO>(),
    );
  }

  @override
  void write(BinaryWriter writer, WorkoutExerciseDBO obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.exerciseId)
      ..writeByte(2)
      ..write(obj.exerciseName)
      ..writeByte(3)
      ..write(obj.sets);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkoutExerciseDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class WorkoutDBOAdapter extends TypeAdapter<WorkoutDBO> {
  @override
  final typeId = 36;

  @override
  WorkoutDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return WorkoutDBO(
      id: fields[0] as String,
      routineId: fields[1] as String?,
      name: fields[2] as String,
      startedAt: fields[3] as DateTime,
      finishedAt: fields[4] as DateTime?,
      exercises: (fields[5] as List).cast<WorkoutExerciseDBO>(),
      updatedAt: fields[6] as DateTime,
      deletedAt: fields[7] as DateTime?,
    );
  }

  @override
  void write(BinaryWriter writer, WorkoutDBO obj) {
    writer
      ..writeByte(8)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.routineId)
      ..writeByte(2)
      ..write(obj.name)
      ..writeByte(3)
      ..write(obj.startedAt)
      ..writeByte(4)
      ..write(obj.finishedAt)
      ..writeByte(5)
      ..write(obj.exercises)
      ..writeByte(6)
      ..write(obj.updatedAt)
      ..writeByte(7)
      ..write(obj.deletedAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkoutDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class CustomExerciseDBOAdapter extends TypeAdapter<CustomExerciseDBO> {
  @override
  final typeId = 37;

  @override
  CustomExerciseDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return CustomExerciseDBO(
      id: fields[0] as String,
      name: fields[1] as String,
      bodyPart: fields[2] as String,
      equipment: fields[3] as String,
      mainMuscle: fields[4] as String?,
      notes: fields[5] as String?,
      localImagePath: fields[6] as String?,
      updatedAt: fields[7] as DateTime,
      deletedAt: fields[8] as DateTime?,
    );
  }

  @override
  void write(BinaryWriter writer, CustomExerciseDBO obj) {
    writer
      ..writeByte(9)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.bodyPart)
      ..writeByte(3)
      ..write(obj.equipment)
      ..writeByte(4)
      ..write(obj.mainMuscle)
      ..writeByte(5)
      ..write(obj.notes)
      ..writeByte(6)
      ..write(obj.localImagePath)
      ..writeByte(7)
      ..write(obj.updatedAt)
      ..writeByte(8)
      ..write(obj.deletedAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomExerciseDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class ClipDBOAdapter extends TypeAdapter<ClipDBO> {
  @override
  final typeId = 38;

  @override
  ClipDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ClipDBO(
      id: fields[0] as String,
      setId: fields[1] as String,
      workoutId: fields[2] as String,
      exerciseId: fields[3] as String,
      localPath: fields[4] as String,
      durationMs: (fields[5] as num).toInt(),
      bytes: (fields[6] as num).toInt(),
      height: (fields[7] as num).toInt(),
      recordedAt: fields[8] as DateTime,
      backedUpAt: fields[9] as DateTime?,
      remotePath: fields[10] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, ClipDBO obj) {
    writer
      ..writeByte(11)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.setId)
      ..writeByte(2)
      ..write(obj.workoutId)
      ..writeByte(3)
      ..write(obj.exerciseId)
      ..writeByte(4)
      ..write(obj.localPath)
      ..writeByte(5)
      ..write(obj.durationMs)
      ..writeByte(6)
      ..write(obj.bytes)
      ..writeByte(7)
      ..write(obj.height)
      ..writeByte(8)
      ..write(obj.recordedAt)
      ..writeByte(9)
      ..write(obj.backedUpAt)
      ..writeByte(10)
      ..write(obj.remotePath);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ClipDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
