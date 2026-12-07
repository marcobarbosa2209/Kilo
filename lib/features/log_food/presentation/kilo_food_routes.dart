import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/label_scan/presentation/label_scan_screen.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';
import 'package:opennutritracker/features/log_food/presentation/add_food_screen.dart';
import 'package:opennutritracker/features/log_food/presentation/barcode_screen.dart';
import 'package:opennutritracker/features/log_food/presentation/voice_screen.dart';
import 'package:opennutritracker/features/log_food/presentation/create_food_screen.dart';
import 'package:opennutritracker/features/log_food/presentation/food_photo_sheet.dart';
import 'package:opennutritracker/features/log_food/presentation/quick_add_sheet.dart';
import 'package:opennutritracker/features/log_food/presentation/food_detail_screen.dart';
import 'package:opennutritracker/features/log_food/presentation/recipe_screen.dart';

/// Kilo: every way into the food-logging screens, in one place, so the
/// screens that are rebuilt later in Phase 3 change here only.
abstract final class KiloFoodRoutes {
  static Future<void> addFood(
    BuildContext context, {
    required MealSlotEntity slot,
    required DateTime day,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => AddFoodScreen(
        args: AddFoodArgs(slot: slot, day: day),
      ),
    ),
  );

  /// Opens a food to log it.
  static Future<void> openFood(
    BuildContext context, {
    required MealEntity meal,
    required MealSlotEntity slot,
    required DateTime day,
    FoodToLog? usual,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => FoodDetailScreen(
        args: FoodDetailArgs(meal: meal, slot: slot, day: day, usual: usual),
        onEditPhoto: showFoodPhotoSheet,
      ),
    ),
  );

  /// Opens a logged food to change its amount or remove it.
  static Future<void> editIntake(
    BuildContext context, {
    required IntakeEntity intake,
    required MealSlotEntity slot,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => FoodDetailScreen(
        args: FoodDetailArgs(
          meal: intake.meal,
          slot: slot,
          day: intake.dateTime,
          intake: intake,
        ),
        onEditPhoto: showFoodPhotoSheet,
      ),
    ),
  );

  /// Scans a barcode and opens the food it finds.
  static Future<void> scanBarcode(
    BuildContext context, {
    required MealSlotEntity slot,
    required DateTime day,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => BarcodeScreen(
        args: BarcodeArgs(slot: slot, day: day),
      ),
    ),
  );

  /// Photographs a nutrition label; the result opens Create food to check.
  static Future<void> scanLabel(
    BuildContext context, {
    required MealSlotEntity slot,
    required DateTime day,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => LabelScanScreen(
        args: LabelScanArgs(slot: slot, day: day),
      ),
    ),
  );

  static Future<void> voice(
    BuildContext context, {
    required MealSlotEntity slot,
    required DateTime day,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => VoiceScreen(
        args: VoiceArgs(slot: slot, day: day),
      ),
    ),
  );

  static Future<void> quickAdd(
    BuildContext context, {
    required MealSlotEntity slot,
    required DateTime day,
  }) => showQuickAdd(context, slot: slot, day: day);

  static Future<void> createFood(
    BuildContext context, {
    required MealSlotEntity slot,
    required DateTime day,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => CreateFoodScreen(
        args: CreateFoodArgs(slot: slot, day: day),
      ),
    ),
  );

  static Future<void> newRecipe(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const RecipeScreen()));

  /// Opens a saved recipe to edit it.
  static Future<void> openRecipe(BuildContext context, String recipeId) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => RecipeScreen(args: RecipeArgs(recipeId: recipeId)),
        ),
      );
}
