import 'package:equatable/equatable.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/saved_meal_dbo.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/log_food/domain/food_amount.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';

/// A food inside a saved meal.
class SavedMealItemEntity extends Equatable {
  final MealEntity meal;
  final String unit;
  final double amount;

  const SavedMealItemEntity({
    required this.meal,
    required this.unit,
    required this.amount,
  });

  factory SavedMealItemEntity.fromDBO(SavedMealItemDBO dbo) =>
      SavedMealItemEntity(
        meal: MealEntity.fromMealDBO(dbo.meal),
        unit: dbo.unit,
        amount: dbo.amount,
      );

  SavedMealItemDBO toDBO() => SavedMealItemDBO(
    meal: MealDBO.fromMealEntity(meal),
    unit: unit,
    amount: amount,
  );

  FoodToLog toFoodToLog() => FoodToLog(meal: meal, unit: unit, amount: amount);

  double get kcal => FoodAmount.totals(meal, amount).kcal;

  @override
  List<Object?> get props => [meal.code, meal.name, unit, amount];
}

class SavedMealEntity extends Equatable {
  final String id;
  final String name;
  final List<SavedMealItemEntity> items;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  const SavedMealEntity({
    required this.id,
    required this.name,
    required this.items,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  factory SavedMealEntity.fromDBO(SavedMealDBO dbo) => SavedMealEntity(
    id: dbo.id,
    name: dbo.name,
    items: dbo.items.map(SavedMealItemEntity.fromDBO).toList(),
    createdAt: dbo.createdAt,
    updatedAt: dbo.updatedAt,
    deletedAt: dbo.deletedAt,
  );

  SavedMealDBO toDBO() => SavedMealDBO(
    id: id,
    name: name,
    items: items.map((i) => i.toDBO()).toList(),
    createdAt: createdAt,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
  );

  SavedMealEntity copyWith({
    String? name,
    DateTime? updatedAt,
    DateTime? deletedAt,
  }) => SavedMealEntity(
    id: id,
    name: name ?? this.name,
    items: items,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt ?? this.deletedAt,
  );

  /// Total energy of all foods at their saved amounts.
  double get totalKcal => items.fold(0.0, (sum, i) => sum + i.kcal);

  List<FoodToLog> toFoodsToLog() => [for (final i in items) i.toFoodToLog()];

  @override
  List<Object?> get props => [id, name, items, createdAt, updatedAt, deletedAt];
}
