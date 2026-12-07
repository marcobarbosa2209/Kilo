import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/domain/usecase/saved_meal_usecases.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/log_food/domain/food_amount.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';
import 'package:opennutritracker/features/saved_meals/domain/entity/saved_meal_entity.dart';

/// Kilo: "Save as a meal" from Meal options. Asks for a name, saves the
/// foods of [intakes] (their amounts as logged) and says so.
Future<void> showSaveMealSheet(
  BuildContext context, {
  required MealSlotEntity slot,
  required DateTime day,
  required List<IntakeEntity> intakes,
}) async {
  final controller = TextEditingController(
    text: '${slot.name} ${DateFormat('EEEE', 'en').format(day)}',
  );
  final name = await showKSheet<String>(
    context: context,
    title: 'Save as a meal',
    subtitle:
        '${intakes.length} food${intakes.length == 1 ? '' : 's'} '
        'from ${slot.name}',
    builder: (ctx) => KField(
      label: 'Name',
      controller: controller,
      autofocus: true,
      semanticsId: 'save-meal-name',
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.done,
      onSubmitted: (v) {
        if (v.trim().isNotEmpty) Navigator.of(ctx).pop(v.trim());
      },
    ),
    primary: ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (ctx, v, _) => KButton(
        'Save meal',
        block: true,
        semanticsId: 'save-meal-confirm',
        onPressed: v.text.trim().isEmpty
            ? null
            : () => Navigator.of(ctx).pop(v.text.trim()),
      ),
    ),
  );
  controller.dispose();
  if (name == null || !context.mounted) return;
  try {
    await locator<SaveSavedMealUsecase>().save(name, [
      for (final i in intakes)
        FoodToLog(meal: i.meal, unit: i.unit, amount: i.amount),
    ]);
    if (context.mounted) showKToast(context, 'Meal saved');
  } catch (_) {
    if (context.mounted) showKToast(context, 'Meal not saved. Try again.');
  }
}

enum SavedMealAction { log, deleted }

/// A saved meal's foods, with the one primary action: log them all. Delete
/// is a quiet row that asks first. Returns what the caller must do.
Future<SavedMealAction?> showSavedMealSheet(
  BuildContext context, {
  required SavedMealEntity meal,
  required MealSlotEntity slot,
  required DateTime day,
}) {
  final n = meal.items.length;
  final noun = '$n food${n == 1 ? '' : 's'}';
  return showKSheet<SavedMealAction>(
    context: context,
    title: meal.name,
    subtitle: '$noun, ${KFormat.kcal(meal.totalKcal)}',
    scrollable: true,
    builder: (ctx) => KList(
      topRule: true,
      children: [
        for (final i in meal.items)
          KRow(
            title: i.meal.name ?? 'Food',
            sub: FoodAmount.label(
              IntakeEntity(
                id: '',
                unit: i.unit,
                amount: i.amount,
                type: slot.legacyType,
                meal: i.meal,
                dateTime: day,
              ),
            ),
            trailing: KRowValue(KFormat.integer(i.kcal), unit: 'kcal'),
          ),
        KRow(
          lead: const KLeadIcon(KIcons.trash),
          title: 'Delete saved meal',
          semanticsId: 'saved-meal-delete',
          onTap: () async {
            final ok = await _confirmDelete(ctx, meal);
            if (ok == true && ctx.mounted) {
              Navigator.of(ctx).pop(SavedMealAction.deleted);
            }
          },
        ),
      ],
    ),
    primary: Builder(
      builder: (ctx) => KButton(
        'Log $noun',
        block: true,
        icon: KIcons.plus,
        semanticsId: 'saved-meal-log',
        onPressed: () => Navigator.of(ctx).pop(SavedMealAction.log),
      ),
    ),
  );
}

Future<bool?> _confirmDelete(BuildContext context, SavedMealEntity meal) =>
    showKSheet<bool>(
      context: context,
      title: 'Delete saved meal',
      subtitle:
          '"${meal.name}" is removed from Meals. Food already logged stays.',
      builder: (_) => const SizedBox.shrink(),
      primary: Builder(
        builder: (ctx) => KButton.danger(
          'Delete saved meal',
          block: true,
          semanticsId: 'saved-meal-delete-confirm',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ),
    );
