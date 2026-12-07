import 'package:equatable/equatable.dart';
import 'package:opennutritracker/core/data/dbo/meal_slot_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';

/// Kilo: one meal of the day (renamable, up to six, reorderable). Its
/// calorie goal is [shareOfDayPct] of the day's goal; macro goals in grams
/// are optional.
class MealSlotEntity extends Equatable {
  static const maxSlots = 6;

  final String id;
  final String name;
  final int order;
  final int shareOfDayPct;
  final IntakeTypeEntity legacyType;
  final double? carbsGoalG;
  final double? proteinGoalG;
  final double? fatGoalG;

  const MealSlotEntity({
    required this.id,
    required this.name,
    required this.order,
    required this.shareOfDayPct,
    required this.legacyType,
    this.carbsGoalG,
    this.proteinGoalG,
    this.fatGoalG,
  });

  /// Breakfast, Lunch, Pre-workout, Dinner, Snacks. Shares follow the
  /// design (550 / 660 / 220 / 660 / 110 of 2,200 kcal).
  static const defaults = <MealSlotEntity>[
    MealSlotEntity(
      id: 'breakfast',
      name: 'Breakfast',
      order: 0,
      shareOfDayPct: 25,
      legacyType: IntakeTypeEntity.breakfast,
    ),
    MealSlotEntity(
      id: 'lunch',
      name: 'Lunch',
      order: 1,
      shareOfDayPct: 30,
      legacyType: IntakeTypeEntity.lunch,
    ),
    MealSlotEntity(
      id: 'pre-workout',
      name: 'Pre-workout',
      order: 2,
      shareOfDayPct: 10,
      legacyType: IntakeTypeEntity.snack,
    ),
    MealSlotEntity(
      id: 'dinner',
      name: 'Dinner',
      order: 3,
      shareOfDayPct: 30,
      legacyType: IntakeTypeEntity.dinner,
    ),
    MealSlotEntity(
      id: 'snack',
      name: 'Snacks',
      order: 4,
      shareOfDayPct: 5,
      legacyType: IntakeTypeEntity.snack,
    ),
  ];

  /// The slot an intake with no slot id belongs to (intakes logged before
  /// meal slots existed, or by ONT code that only knows the four types).
  static String defaultIdFor(IntakeTypeEntity type) => switch (type) {
    IntakeTypeEntity.breakfast => 'breakfast',
    IntakeTypeEntity.lunch => 'lunch',
    IntakeTypeEntity.dinner => 'dinner',
    IntakeTypeEntity.snack => 'snack',
  };

  double kcalGoal(double dailyKcalGoal) => dailyKcalGoal * shareOfDayPct / 100;

  factory MealSlotEntity.fromDBO(MealSlotDBO d) => MealSlotEntity(
    id: d.id,
    name: d.name,
    order: d.order,
    shareOfDayPct: d.shareOfDayPct,
    legacyType: IntakeTypeEntity.fromIntakeTypeDBO(d.legacyType),
    carbsGoalG: d.carbsGoalG,
    proteinGoalG: d.proteinGoalG,
    fatGoalG: d.fatGoalG,
  );

  MealSlotEntity copyWith({
    String? name,
    int? order,
    int? shareOfDayPct,
    double? carbsGoalG,
    double? proteinGoalG,
    double? fatGoalG,
  }) => MealSlotEntity(
    id: id,
    name: name ?? this.name,
    order: order ?? this.order,
    shareOfDayPct: shareOfDayPct ?? this.shareOfDayPct,
    legacyType: legacyType,
    carbsGoalG: carbsGoalG ?? this.carbsGoalG,
    proteinGoalG: proteinGoalG ?? this.proteinGoalG,
    fatGoalG: fatGoalG ?? this.fatGoalG,
  );

  @override
  List<Object?> get props => [
    id,
    name,
    order,
    shareOfDayPct,
    legacyType,
    carbsGoalG,
    proteinGoalG,
    fatGoalG,
  ];
}
