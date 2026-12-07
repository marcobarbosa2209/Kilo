import 'package:hive_ce/hive.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';

part 'meal_slot_dbo.g.dart';

/// Kilo: one meal of the day. Stored as a list on the per-profile
/// [ConfigDBO]. [legacyType] is the ONT meal type intakes of this slot are
/// filed under, so code that still groups by type keeps working.
@HiveType(typeId: 24)
@JsonSerializable()
class MealSlotDBO extends HiveObject {
  @HiveField(0)
  String id;
  @HiveField(1)
  String name;
  @HiveField(2)
  int order;
  @HiveField(3)
  int shareOfDayPct;
  @HiveField(4)
  double? carbsGoalG;
  @HiveField(5)
  double? proteinGoalG;
  @HiveField(6)
  double? fatGoalG;
  @HiveField(7)
  IntakeTypeDBO legacyType;
  @HiveField(8)
  DateTime? updatedAt;

  MealSlotDBO({
    required this.id,
    required this.name,
    required this.order,
    required this.shareOfDayPct,
    required this.legacyType,
    this.carbsGoalG,
    this.proteinGoalG,
    this.fatGoalG,
    this.updatedAt,
  });

  factory MealSlotDBO.fromJson(Map<String, dynamic> json) =>
      _$MealSlotDBOFromJson(json);

  Map<String, dynamic> toJson() => _$MealSlotDBOToJson(this);

  factory MealSlotDBO.fromEntity(MealSlotEntity e) => MealSlotDBO(
    id: e.id,
    name: e.name,
    order: e.order,
    shareOfDayPct: e.shareOfDayPct,
    legacyType: IntakeTypeDBO.fromIntakeTypeEntity(e.legacyType),
    carbsGoalG: e.carbsGoalG,
    proteinGoalG: e.proteinGoalG,
    fatGoalG: e.fatGoalG,
    updatedAt: DateTime.now(),
  );
}
