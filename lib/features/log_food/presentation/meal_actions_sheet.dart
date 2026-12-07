import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';

/// Kilo: Meal options, opened from a meal's title on Today.
Future<void> showMealActions(
  BuildContext context, {
  required MealSlotEntity slot,
  required List<IntakeEntity> intakes,
  required DateTime day,
  required List<MealSlotEntity> slots,
  required VoidCallback onRenameOrReorder,
  required Future<void> Function(List<IntakeEntity> intakes) onSaveAsMeal,
}) {
  final kcal = intakes.fold<double>(0, (s, i) => s + i.totalKcal);
  final empty = intakes.isEmpty;
  return showKSheet<void>(
    context: context,
    title: slot.name,
    subtitle: empty
        ? 'Nothing logged'
        : '${intakes.length} food${intakes.length == 1 ? '' : 's'}, '
              '${KFormat.kcal(kcal)}',
    builder: (ctx) {
      final k = ctx.k;
      return KList(
        topRule: true,
        children: [
          if (!empty)
            KRow(
              lead: const KLeadIcon(KIcons.copy),
              title: 'Copy to another day or meal',
              chevron: true,
              semanticsId: 'meal-actions-copy',
              onTap: () {
                Navigator.of(ctx).pop();
                showCopyMeal(
                  context,
                  slot: slot,
                  intakes: intakes,
                  day: day,
                  slots: slots,
                );
              },
            ),
          if (!empty)
            KRow(
              lead: const KLeadIcon(KIcons.bookmarkSimple),
              title: 'Save as a meal',
              sub:
                  'Log these ${intakes.length} food${intakes.length == 1 ? '' : 's'} '
                  'together next time',
              semanticsId: 'meal-actions-save',
              onTap: () async {
                Navigator.of(ctx).pop();
                await onSaveAsMeal(intakes);
              },
            ),
          KRow(
            lead: const KLeadIcon(KIcons.listBullets),
            title: 'Rename or reorder meals',
            chevron: true,
            semanticsId: 'meal-actions-meals',
            onTap: () {
              Navigator.of(ctx).pop();
              onRenameOrReorder();
            },
          ),
          if (!empty)
            KRow(
              lead: Container(
                width: KLayout.thumbSm,
                height: KLayout.thumbSm,
                decoration: BoxDecoration(
                  color: k.bgSunken,
                  borderRadius: BorderRadius.circular(KRadius.sm),
                ),
                child: Icon(KIcons.trash, size: 20, color: k.over),
              ),
              title: 'Clear meal',
              titleStyle: KType.body.copyWith(color: k.over),
              semanticsId: 'meal-actions-clear',
              onTap: () async {
                Navigator.of(ctx).pop();
                final logFood = locator<LogFoodUsecase>();
                try {
                  await logFood.removeAll(intakes);
                  if (context.mounted) {
                    showKToast(
                      context,
                      '${slot.name} cleared',
                      actionLabel: 'Undo',
                      onAction: () => logFood.restore(intakes),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    showKToast(context, '${slot.name} not cleared.');
                  }
                }
              },
            ),
        ],
      );
    },
  );
}

/// Kilo: copy a meal's foods to any day and any meal.
Future<void> showCopyMeal(
  BuildContext context, {
  required MealSlotEntity slot,
  required List<IntakeEntity> intakes,
  required DateTime day,
  required List<MealSlotEntity> slots,
}) {
  var target = DateTime.now();
  target = DateTime(target.year, target.month, target.day);
  var toSlot = slot;
  return showKSheet<void>(
    context: context,
    title: 'Copy ${slot.name}',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final k = ctx.k;
        final names = intakes.map((i) => i.meal.name ?? 'Food').toList();
        final list = names.length <= 1
            ? names.join()
            : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
        final dayName = DateFormat('EEEE d', 'en').format(target);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Day', style: KType.label.copyWith(color: k.ink2)),
            const SizedBox(height: KSpace.s2),
            KWeekStrip(
              selected: target,
              today: TodayCubit.dateOnly(DateTime.now()),
              fractionOf: (d) =>
                  locator<TodayCubit>()
                      .state
                      .data
                      ?.weekFractions[TodayCubit.dateOnly(d)] ??
                  0,
              onSelect: (d) => setState(() => target = d),
            ),
            Row(
              children: [
                KIconButton(
                  icon: KIcons.caretLeft,
                  label: 'Previous week',
                  small: true,
                  onPressed: () => setState(
                    () => target = target.subtract(const Duration(days: 7)),
                  ),
                ),
                const Spacer(),
                KIconButton(
                  icon: KIcons.caretRight,
                  label: 'Next week',
                  small: true,
                  onPressed: () => setState(
                    () => target = target.add(const Duration(days: 7)),
                  ),
                ),
              ],
            ),
            Text('Meal', style: KType.label.copyWith(color: k.ink2)),
            const SizedBox(height: KSpace.s2),
            KChipRow(
              chips: [
                for (final s in slots)
                  KChip(
                    label: s.name,
                    selected: s.id == toSlot.id,
                    onChanged: (_) => setState(() => toSlot = s),
                  ),
              ],
            ),
            const SizedBox(height: KSpace.s3),
            Text(
              'Copies $list to ${toSlot.name} on $dayName.',
              style: KType.label.copyWith(color: k.ink2),
            ),
            const SizedBox(height: KSpace.s4),
            KButton(
              'Copy ${intakes.length} food${intakes.length == 1 ? '' : 's'}',
              block: true,
              semanticsId: 'copy-meal-submit',
              onPressed: () async {
                Navigator.of(ctx).pop();
                try {
                  final done = await locator<LogFoodUsecase>().copy(
                    intakes,
                    toSlot,
                    target,
                  );
                  if (context.mounted) {
                    showKToast(
                      context,
                      '${done.length} food${done.length == 1 ? '' : 's'} '
                      'copied to ${toSlot.name}',
                      actionLabel: 'Undo',
                      onAction: () => locator<LogFoodUsecase>().removeAll(done),
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    showKToast(context, 'Meal not copied. Try again.');
                  }
                }
              },
            ),
          ],
        );
      },
    ),
  );
}
