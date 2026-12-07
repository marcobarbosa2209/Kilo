import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';

part 'saved_meal_dbo.g.dart';

/// One food inside a [SavedMealDBO]: the food snapshot, the unit it is
/// stored in (as on IntakeDBO) and the amount in that unit.
@HiveType(typeId: 31)
@JsonSerializable()
class SavedMealItemDBO extends HiveObject {
  @HiveField(0)
  final MealDBO meal;

  @HiveField(1)
  final String unit;

  @HiveField(2)
  final double amount;

  SavedMealItemDBO({
    required this.meal,
    required this.unit,
    required this.amount,
  });

  factory SavedMealItemDBO.fromJson(Map<String, dynamic> json) =>
      _$SavedMealItemDBOFromJson(json);

  Map<String, dynamic> toJson() => _$SavedMealItemDBOToJson(this);
}

/// Kilo: several foods logged in one tap. Global (shared content), like the
/// custom meal and recipe libraries. Deleting sets [deletedAt] (tombstone, so
/// sync can propagate it); readers skip deleted rows.
@HiveType(typeId: 30)
@JsonSerializable()
class SavedMealDBO extends HiveObject {
  @HiveField(0)
  final String id;

  @HiveField(1)
  final String name;

  @HiveField(2)
  final List<SavedMealItemDBO> items;

  @HiveField(3)
  final DateTime createdAt;

  @HiveField(4)
  final DateTime updatedAt;

  @HiveField(5)
  final DateTime? deletedAt;

  SavedMealDBO({
    required this.id,
    required this.name,
    required this.items,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  factory SavedMealDBO.fromJson(Map<String, dynamic> json) =>
      _$SavedMealDBOFromJson(json);

  Map<String, dynamic> toJson() => _$SavedMealDBOToJson(this);
}
