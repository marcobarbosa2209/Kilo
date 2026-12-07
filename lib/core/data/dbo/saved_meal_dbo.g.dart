// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'saved_meal_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class SavedMealItemDBOAdapter extends TypeAdapter<SavedMealItemDBO> {
  @override
  final typeId = 31;

  @override
  SavedMealItemDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return SavedMealItemDBO(
      meal: fields[0] as MealDBO,
      unit: fields[1] as String,
      amount: (fields[2] as num).toDouble(),
    );
  }

  @override
  void write(BinaryWriter writer, SavedMealItemDBO obj) {
    writer
      ..writeByte(3)
      ..writeByte(0)
      ..write(obj.meal)
      ..writeByte(1)
      ..write(obj.unit)
      ..writeByte(2)
      ..write(obj.amount);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavedMealItemDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class SavedMealDBOAdapter extends TypeAdapter<SavedMealDBO> {
  @override
  final typeId = 30;

  @override
  SavedMealDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return SavedMealDBO(
      id: fields[0] as String,
      name: fields[1] as String,
      items: (fields[2] as List).cast<SavedMealItemDBO>(),
      createdAt: fields[3] as DateTime,
      updatedAt: fields[4] as DateTime,
      deletedAt: fields[5] as DateTime?,
    );
  }

  @override
  void write(BinaryWriter writer, SavedMealDBO obj) {
    writer
      ..writeByte(6)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.name)
      ..writeByte(2)
      ..write(obj.items)
      ..writeByte(3)
      ..write(obj.createdAt)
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
      other is SavedMealDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SavedMealItemDBO _$SavedMealItemDBOFromJson(Map<String, dynamic> json) =>
    SavedMealItemDBO(
      meal: MealDBO.fromJson(json['meal'] as Map<String, dynamic>),
      unit: json['unit'] as String,
      amount: (json['amount'] as num).toDouble(),
    );

Map<String, dynamic> _$SavedMealItemDBOToJson(SavedMealItemDBO instance) =>
    <String, dynamic>{
      'meal': instance.meal,
      'unit': instance.unit,
      'amount': instance.amount,
    };

SavedMealDBO _$SavedMealDBOFromJson(Map<String, dynamic> json) => SavedMealDBO(
  id: json['id'] as String,
  name: json['name'] as String,
  items: (json['items'] as List<dynamic>)
      .map((e) => SavedMealItemDBO.fromJson(e as Map<String, dynamic>))
      .toList(),
  createdAt: DateTime.parse(json['createdAt'] as String),
  updatedAt: DateTime.parse(json['updatedAt'] as String),
  deletedAt: json['deletedAt'] == null
      ? null
      : DateTime.parse(json['deletedAt'] as String),
);

Map<String, dynamic> _$SavedMealDBOToJson(SavedMealDBO instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'items': instance.items,
      'createdAt': instance.createdAt.toIso8601String(),
      'updatedAt': instance.updatedAt.toIso8601String(),
      'deletedAt': instance.deletedAt?.toIso8601String(),
    };
