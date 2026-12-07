// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'progress_photo_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class ProgressPhotoDBOAdapter extends TypeAdapter<ProgressPhotoDBO> {
  @override
  final typeId = 40;

  @override
  ProgressPhotoDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ProgressPhotoDBO(
      id: fields[0] as String,
      takenOn: fields[1] as DateTime,
      localPath: fields[2] as String,
      weightKg: (fields[3] as num?)?.toDouble(),
      updatedAt: fields[4] as DateTime,
      deletedAt: fields[5] as DateTime?,
    );
  }

  @override
  void write(BinaryWriter writer, ProgressPhotoDBO obj) {
    writer
      ..writeByte(6)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.takenOn)
      ..writeByte(2)
      ..write(obj.localPath)
      ..writeByte(3)
      ..write(obj.weightKg)
      ..writeByte(4)
      ..write(obj.updatedAt)
      ..writeByte(5)
      ..write(obj.deletedAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ProgressPhotoDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
