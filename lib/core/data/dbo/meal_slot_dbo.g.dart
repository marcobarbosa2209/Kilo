// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'meal_slot_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class MealSlotDBOAdapter extends TypeAdapter<MealSlotDBO> {
  @override
  final typeId = 24;

  @override
  MealSlotDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return MealSlotDBO(
      id: fields[0] as String,
      name: fields[1] as String,
      order: (fields[2] as num).toInt(),
      shareOfDayPct: (fields[3] as num).toInt(),
      legacyType: fields[7] as IntakeTypeDBO,
      carbsGoalG: (fields[4] as num?)?.toDouble(),
      proteinGoalG: (fields[5] as num?)?.toDouble(),
      fatGoalG: (fields[6] as num?)?.toDouble(),
      updatedAt: fields[8] as DateTime?,
    );
  }

  @override
  void write(BinaryWriter writer, MealSlotDBO obj) {
    writer
      ..writeByte(9)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.order)
      ..writeByte(3)
      ..write(obj.shareOfDayPct)
      ..writeByte(4)
      ..write(obj.carbsGoalG)
      ..writeByte(5)
      ..write(obj.proteinGoalG)
      ..writeByte(6)
      ..write(obj.fatGoalG)
      ..writeByte(7)
      ..write(obj.legacyType)
      ..writeByte(8)
      ..write(obj.updatedAt);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MealSlotDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

MealSlotDBO _$MealSlotDBOFromJson(Map<String, dynamic> json) => MealSlotDBO(
  id: json['id'] as String,
  name: json['name'] as String,
  order: (json['order'] as num).toInt(),
  shareOfDayPct: (json['shareOfDayPct'] as num).toInt(),
  legacyType: $enumDecode(_$IntakeTypeDBOEnumMap, json['legacyType']),
  carbsGoalG: (json['carbsGoalG'] as num?)?.toDouble(),
  proteinGoalG: (json['proteinGoalG'] as num?)?.toDouble(),
  fatGoalG: (json['fatGoalG'] as num?)?.toDouble(),
  updatedAt: json['updatedAt'] == null
      ? null
      : DateTime.parse(json['updatedAt'] as String),
);

Map<String, dynamic> _$MealSlotDBOToJson(MealSlotDBO instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'order': instance.order,
      'shareOfDayPct': instance.shareOfDayPct,
      'carbsGoalG': instance.carbsGoalG,
      'proteinGoalG': instance.proteinGoalG,
      'fatGoalG': instance.fatGoalG,
      'legacyType': _$IntakeTypeDBOEnumMap[instance.legacyType]!,
      'updatedAt': instance.updatedAt?.toIso8601String(),
    };

const _$IntakeTypeDBOEnumMap = {
  IntakeTypeDBO.breakfast: 'breakfast',
  IntakeTypeDBO.lunch: 'lunch',
  IntakeTypeDBO.dinner: 'dinner',
  IntakeTypeDBO.snack: 'snack',
};
