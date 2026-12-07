import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';

/// Kilo: Quick add. A name, calories and optional macros, logged into a
/// meal at once. Stored like ONT's quick add: a custom food with the values
/// per 100 g, eaten as 100 g, so the totals equal what was typed.
Future<void> showQuickAdd(
  BuildContext context, {
  required MealSlotEntity slot,
  required DateTime day,
}) {
  // The toast needs a context that outlives the sheet.
  final host = Navigator.of(context, rootNavigator: true).context;
  return showKSheet<void>(
    context: context,
    title: 'Quick add',
    scrollable: true,
    builder: (_) => QuickAddForm(slot: slot, day: day, toastContext: host),
  );
}

class QuickAddForm extends StatefulWidget {
  final MealSlotEntity slot;
  final DateTime day;
  final BuildContext toastContext;

  const QuickAddForm({
    super.key,
    required this.slot,
    required this.day,
    required this.toastContext,
  });

  @override
  State<QuickAddForm> createState() => _QuickAddFormState();
}

class _QuickAddFormState extends State<QuickAddForm> {
  final _name = TextEditingController();
  final _kcal = TextEditingController();
  final _carbs = TextEditingController();
  final _protein = TextEditingController();
  final _fat = TextEditingController();

  late MealSlotEntity _slot = widget.slot;
  List<MealSlotEntity>? _slots;

  @override
  void initState() {
    super.initState();
    _loadSlots();
  }

  Future<void> _loadSlots() async {
    try {
      final config = await locator<GetConfigUsecase>().getConfig();
      if (mounted) setState(() => _slots = config.mealSlots);
    } catch (_) {
      // Fall back to the slot we were opened for.
      if (mounted) setState(() => _slots = [widget.slot]);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _kcal.dispose();
    _carbs.dispose();
    _protein.dispose();
    _fat.dispose();
    super.dispose();
  }

  static double? _num(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  double get _energy => _num(_kcal.text) ?? 0;
  bool get _valid => _energy > 0;

  Future<void> _submit() async {
    final slot = _slot;
    final host = widget.toastContext;
    final day = widget.day;
    final name = _name.text.trim().isEmpty ? 'Quick add' : _name.text.trim();
    double? macro(TextEditingController c) {
      final v = _num(c.text);
      return v == null || v < 0 ? null : v;
    }

    final meal = MealEntity(
      code: IdGenerator.getUniqueID(),
      name: name,
      url: null,
      mealQuantity: '100',
      mealUnit: 'gml',
      servingQuantity: null,
      servingUnit: 'gml',
      servingSize: '',
      nutriments: MealNutrimentsEntity(
        energyKcal100: _energy,
        carbohydrates100: macro(_carbs),
        fat100: macro(_fat),
        proteins100: macro(_protein),
        sugars100: null,
        saturatedFat100: null,
        fiber100: null,
      ),
      source: MealSourceEntity.custom,
    );
    final logFood = locator<LogFoodUsecase>();
    // Optimistic: close now, write in the background.
    Navigator.of(context).pop();
    try {
      final intake = await logFood.log(
        FoodToLog(meal: meal, unit: 'g', amount: 100),
        slot,
        day,
      );
      if (!host.mounted) return;
      showKToast(
        host,
        'Added to ${slot.name}',
        actionLabel: intake == null ? null : 'Undo',
        onAction: intake == null ? null : () => logFood.remove(intake),
      );
    } catch (_) {
      if (host.mounted) {
        showKToast(host, 'Not added to ${slot.name}. Try again.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final slots = _slots;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        KField(
          label: 'Name (optional)',
          controller: _name,
          hint: 'Quick add',
          semanticsId: 'quick-add-name',
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: KSpace.s4),
        KField(
          label: 'Energy',
          controller: _kcal,
          unit: 'kcal',
          numeric: true,
          hint: '0',
          autofocus: true,
          semanticsId: 'quick-add-kcal',
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: KSpace.s4),
        Text('Macros (optional)', style: KType.label.copyWith(color: k.ink2)),
        const SizedBox(height: KSpace.s2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: KField(
                label: 'Carbs',
                controller: _carbs,
                unit: 'g',
                numeric: true,
                hint: '0',
                semanticsId: 'quick-add-carbs',
              ),
            ),
            const SizedBox(width: KSpace.s3),
            Expanded(
              child: KField(
                label: 'Protein',
                controller: _protein,
                unit: 'g',
                numeric: true,
                hint: '0',
                semanticsId: 'quick-add-protein',
              ),
            ),
            const SizedBox(width: KSpace.s3),
            Expanded(
              child: KField(
                label: 'Fat',
                controller: _fat,
                unit: 'g',
                numeric: true,
                hint: '0',
                semanticsId: 'quick-add-fat',
              ),
            ),
          ],
        ),
        const SizedBox(height: KSpace.s4),
        Text('Meal', style: KType.label.copyWith(color: k.ink2)),
        const SizedBox(height: KSpace.s2),
        if (slots == null)
          const KSkeleton(width: double.infinity, height: KSize.tapMin)
        else
          KChipRow(
            chips: [
              for (final s in slots)
                KChip(
                  label: s.name,
                  selected: s.id == _slot.id,
                  onChanged: (_) => setState(() => _slot = s),
                ),
            ],
          ),
        const SizedBox(height: KSpace.s4),
        KButton(
          'Add to ${_slot.name}',
          block: true,
          semanticsId: 'quick-add-submit',
          onPressed: _valid ? _submit : null,
        ),
      ],
    );
  }
}
