import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/log_food/presentation/kilo_food_routes.dart';
import 'package:opennutritracker/features/progress/presentation/log_weight_sheet.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';

/// The meal a food logged now most likely belongs to.
MealSlotEntity suggestSlot(List<MealSlotEntity> slots, DateTime now) {
  final minutes = now.hour * 60 + now.minute;
  final id = minutes < 10 * 60 + 30
      ? 'breakfast'
      : minutes < 14 * 60 + 30
      ? 'lunch'
      : minutes < 17 * 60 + 30
      ? 'pre-workout'
      : minutes < 21 * 60
      ? 'dinner'
      : 'snack';
  return slots.firstWhere(
    (s) => s.id == id,
    orElse: () => slots.isEmpty ? MealSlotEntity.defaults.first : slots.first,
  );
}

/// Kilo: the Log sheet opened by the tab bar's add button.
Future<void> showLogSheet(
  BuildContext context, {
  required VoidCallback onWorkout,
}) async {
  final config = await locator<GetConfigUsecase>().getConfig();
  String? lastWeight;
  try {
    final weights = (await locator<GetWeightLogUsecase>().getAllEntries())
      ..sort((a, b) => a.date.compareTo(b.date));
    if (weights.isNotEmpty) {
      final w = weights.last;
      lastWeight =
          'Last: ${KFormat.kg(w.weightKg)} on '
          '${DateFormat('EEEE', 'en').format(w.date)}';
    }
  } catch (_) {}
  if (!context.mounted) return;
  final today = TodayCubit.dateOnly(DateTime.now());
  await showKSheet<void>(
    context: context,
    title: 'Log',
    builder: (ctx) => KList(
      children: [
        KRow(
          lead: const KLeadIcon(KIcons.forkKnife),
          title: 'Food',
          sub: 'Search, scan a barcode or a label, or say it',
          chevron: true,
          semanticsId: 'log-food',
          onTap: () {
            Navigator.of(ctx).pop();
            KiloFoodRoutes.addFood(
              context,
              slot: suggestSlot(config.mealSlots, DateTime.now()),
              day: today,
            );
          },
        ),
        KRow(
          lead: const KLeadIcon(KIcons.drop),
          title: 'Water',
          sub: 'Add 250 ml or another amount',
          chevron: true,
          semanticsId: 'log-water',
          onTap: () async {
            Navigator.of(ctx).pop();
            final cubit = locator<TodayCubit>();
            if (cubit.state.data?.day != today) await cubit.load(today);
            await cubit.addWater();
            if (context.mounted) {
              showKToast(
                context,
                '250 ml of water added',
                actionLabel: 'Undo',
                onAction: cubit.removeLastWater,
              );
            }
          },
        ),
        KRow(
          lead: const KLeadIcon(KIcons.scales),
          title: 'Weight',
          sub: lastWeight ?? 'No weight logged yet',
          chevron: true,
          semanticsId: 'log-weight',
          onTap: () {
            Navigator.of(ctx).pop();
            showLogWeightSheet(context);
          },
        ),
        KRow(
          lead: const KLeadIcon(KIcons.barbell),
          title: 'Workout',
          sub: 'Start a routine or an empty workout',
          chevron: true,
          semanticsId: 'log-workout',
          onTap: () {
            Navigator.of(ctx).pop();
            onWorkout();
          },
        ),
      ],
    ),
  );
}
