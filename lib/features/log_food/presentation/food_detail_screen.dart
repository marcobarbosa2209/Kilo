import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_favourite_meals_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/toggle_favourite_meal_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/usecase/search_products_usecase.dart';
import 'package:opennutritracker/features/log_food/domain/food_amount.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';

/// Arguments for [FoodDetailScreen]. With [intake] it edits a logged food;
/// without, it logs [meal] into [slot] on [day].
class FoodDetailArgs {
  final MealEntity meal;
  final MealSlotEntity slot;
  final DateTime day;
  final IntakeEntity? intake;

  /// Start at this amount (the last one logged, from Recent).
  final FoodToLog? usual;

  const FoodDetailArgs({
    required this.meal,
    required this.slot,
    required this.day,
    this.intake,
    this.usual,
  });
}

/// Kilo: one food. Choose the amount, see calories and macros for it, add
/// it to the meal (or change a logged amount).
class FoodDetailScreen extends StatefulWidget {
  final FoodDetailArgs args;

  /// Opens the photo sheet for the food (FoodPhoto). Null hides the tap.
  final Future<MealEntity?> Function(BuildContext, MealEntity)? onEditPhoto;

  const FoodDetailScreen({super.key, required this.args, this.onEditPhoto});

  @override
  State<FoodDetailScreen> createState() => _FoodDetailScreenState();
}

class _FoodDetailScreenState extends State<FoodDetailScreen> {
  late MealEntity _meal = widget.args.meal;
  late List<FoodAmountUnit> _units = FoodAmount.unitsFor(_meal);
  late FoodAmountUnit _unit;
  late double _amount;
  bool _favourite = false;
  bool _hydrating = false;
  ({double kcal, double carbs, double protein, double fat})? _goals;

  bool get _editing => widget.args.intake != null;

  @override
  void initState() {
    super.initState();
    LocalPhoto.warmUp().then((_) {
      if (mounted) setState(() {});
    });
    _pickInitialUnit();
    _loadSide();
    _hydrate();
  }

  void _pickInitialUnit() {
    final intake = widget.args.intake;
    final start = intake == null
        ? widget.args.usual
        : FoodToLog(
            meal: intake.meal,
            unit: intake.unit,
            amount: intake.amount,
          );
    if (start != null) {
      _unit = _units.firstWhere(
        (u) => u.storedUnit == start.unit && u.label != 'package',
        orElse: () => _units.first,
      );
      _amount = _round(start.amount / _unit.gramsPerUnit);
    } else {
      // A food with servings starts at one serving, as the design does.
      _unit = _units.length > 1 ? _units[1] : _units.first;
      _amount = _unit.defaultAmount;
      if (_unit.label == 'package') {
        _unit = _units.first;
        _amount = _unit.defaultAmount;
      }
    }
  }

  static double _round(double v) => (v * 10).round() / 10;

  Future<void> _loadSide() async {
    try {
      final fav = await locator<GetFavouriteMealsUsecase>().isFavourite(_meal);
      final kcal = await locator<GetKcalGoalUsecase>().getKcalGoal();
      final macro = locator<GetMacroGoalUsecase>();
      final goals = (
        kcal: kcal,
        carbs: await macro.getCarbsGoal(kcal),
        protein: await macro.getProteinsGoal(kcal),
        fat: await macro.getFatsGoal(kcal),
      );
      if (!mounted) return;
      setState(() {
        _favourite = fav;
        _goals = goals;
      });
    } catch (_) {
      // Goals and the star are context; the food still logs without them.
    }
  }

  /// Open Food Facts search results come without serving sizes; the full
  /// record loads now, and its units appear when it arrives.
  Future<void> _hydrate() async {
    if (_meal.source != MealSourceEntity.off || _meal.code == null) return;
    setState(() => _hydrating = true);
    try {
      final full = await locator<SearchProductsUseCase>().fetchFullOffRecord(
        _meal,
      );
      if (!mounted || full == null) return;
      setState(() {
        _meal = full;
        final grams = _amount * _unit.gramsPerUnit;
        _units = FoodAmount.unitsFor(full);
        if (!_editing &&
            widget.args.usual == null &&
            _unit.isBase &&
            _units.length > 1) {
          _unit = _units[1];
          _amount = _unit.defaultAmount;
        } else {
          _unit = _units.firstWhere(
            (u) => u.label == _unit.label,
            orElse: () => _units.first,
          );
          _amount = _round(grams / _unit.gramsPerUnit);
        }
      });
    } catch (_) {
      // Offline or OFF is slow: grams still work.
    } finally {
      if (mounted) setState(() => _hydrating = false);
    }
  }

  double get _grams => _amount * _unit.gramsPerUnit;

  ImageProvider? get _image {
    final own = LocalPhoto.of(_meal.localImagePath);
    if (own != null) return own;
    final url = _meal.mainImageUrl ?? _meal.thumbnailImageUrl;
    if (url != null && url.startsWith('http')) {
      return CachedNetworkImageProvider(url);
    }
    return null;
  }

  Future<void> _toggleFavourite() async {
    HapticFeedback.selectionClick();
    setState(() => _favourite = !_favourite);
    try {
      final now = await locator<ToggleFavouriteMealUsecase>().toggle(_meal);
      if (mounted && now != null) setState(() => _favourite = now);
    } catch (_) {
      if (!mounted) return;
      setState(() => _favourite = !_favourite);
      showKToast(context, 'Favourite not saved. Try again.');
    }
  }

  Future<void> _typeAmount() async {
    final c = TextEditingController(text: KFormat.decimal(_amount));
    final value = await showKSheet<double>(
      context: context,
      title: 'Amount',
      builder: (ctx) => KField(
        controller: c,
        numeric: true,
        unit: _unit.label,
        autofocus: true,
        semanticsId: 'food-amount-field',
        onSubmitted: (v) =>
            Navigator.of(ctx).pop(double.tryParse(v.replaceAll(',', '.'))),
      ),
      primary: Builder(
        builder: (ctx) => KButton(
          'Set amount',
          block: true,
          onPressed: () => Navigator.of(
            ctx,
          ).pop(double.tryParse(c.text.replaceAll(',', '.'))),
        ),
      ),
    );
    if (value != null && value > 0) setState(() => _amount = value);
  }

  Future<void> _submit() async {
    final logFood = locator<LogFoodUsecase>();
    final args = widget.args;
    final food = FoodToLog(meal: _meal, unit: _unit.storedUnit, amount: _grams);
    final navigator = Navigator.of(context);
    final messenger = navigator.context;
    HapticFeedback.lightImpact();
    if (args.intake != null) {
      navigator.pop(true);
      try {
        await logFood.changeAmount(args.intake!, food.unit, food.amount);
        if (messenger.mounted) showKToast(messenger, 'Amount saved');
      } catch (_) {
        if (messenger.mounted) {
          showKToast(messenger, 'Amount not saved. Try again.');
        }
      }
      return;
    }
    // Optimistic: back to where the user came from at once, write after.
    navigator.popUntil((r) => r.isFirst);
    try {
      final logged = await logFood.log(food, args.slot, args.day);
      if (logged != null && messenger.mounted) {
        showKToast(
          messenger,
          'Added to ${args.slot.name}',
          actionLabel: 'Undo',
          onAction: () => logFood.remove(logged),
        );
      }
    } catch (_) {
      if (messenger.mounted) {
        showKToast(messenger, '${_meal.name ?? 'Food'} not added. Try again.');
      }
    }
  }

  Future<void> _remove() async {
    final intake = widget.args.intake!;
    final logFood = locator<LogFoodUsecase>();
    final navigator = Navigator.of(context);
    final messenger = navigator.context;
    navigator.pop(true);
    try {
      await logFood.remove(intake);
      if (messenger.mounted) {
        showKToast(
          messenger,
          'Food removed',
          actionLabel: 'Undo',
          onAction: () => logFood.restore([intake]),
        );
      }
    } catch (_) {
      if (messenger.mounted) showKToast(messenger, 'Food not removed.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final t = FoodAmount.totals(_meal, _grams);
    final g = _goals;
    final nutrients = _nutrientRows(_meal, _grams);
    final unitLabel = _unit.isBase
        ? _unit.label
        : (_amount == 1 ? _unit.label : '${_unit.label}s');
    return KPage(
      topBar: KTopBar(
        action: KIconButton(
          icon: _favourite ? KIconsFill.star : KIcons.star,
          label: _favourite ? 'Remove from favourites' : 'Add to favourites',
          semanticsId: 'food-favourite',
          onPressed: _toggleFavourite,
        ),
      ),
      actionBar: KActionBar(
        children: [
          if (_editing)
            KButton.neutral(
              'Remove',
              semanticsId: 'food-remove',
              onPressed: _remove,
            ),
          KButton(
            _editing ? 'Save amount' : 'Add to ${widget.args.slot.name}',
            block: true,
            semanticsId: 'food-add',
            onPressed: _amount > 0 ? _submit : null,
          ),
        ],
      ),
      children: [
        KScreenTitle(_meal.name ?? 'Food', label: _meal.brands),
        KCascade(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Semantics(
                    label:
                        'Calories ${KFormat.integer(t.kcal)}, in '
                        '${KFormat.decimal(_amount)} $unitLabel',
                    excludeSemantics: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Calories',
                          style: KType.callout.copyWith(color: k.ink2),
                        ),
                        KAnimatedNumber(
                          value: t.kcal,
                          duration: const Duration(milliseconds: 250),
                          style: KType.numHero.copyWith(color: k.ink),
                        ),
                        Text(
                          'in ${KFormat.decimal(_amount)} $unitLabel'
                          '${_unit.isBase ? '' : ', ${KFormat.decimal(_grams)} ${FoodAmount.baseUnit(_meal)}'}',
                          style: KType.callout.copyWith(color: k.ink2),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: KSpace.s4),
                KPhoto(
                  image: _image,
                  addLabel: 'Photo',
                  semanticsLabel: 'Photo of ${_meal.name}. Change photo',
                  onTap: widget.onEditPhoto == null
                      ? null
                      : () async {
                          final updated = await widget.onEditPhoto!(
                            context,
                            _meal,
                          );
                          if (updated != null && mounted) {
                            setState(() => _meal = updated);
                          }
                        },
                ),
              ],
            ),
            const SizedBox(height: KSpace.s8),
            Text('Amount', style: KType.label.copyWith(color: k.ink2)),
            const SizedBox(height: KSpace.s2),
            Align(
              alignment: Alignment.centerLeft,
              child: KStepper(
                value: _amount,
                unit: _unit.isBase ? _unit.label : null,
                step: _unit.step,
                min: _unit.step,
                noun: 'amount',
                semanticsId: 'food-amount',
                onTapValue: _typeAmount,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => _amount = v.toDouble());
                },
              ),
            ),
            const SizedBox(height: KSpace.s3),
            AnimatedSize(
              duration: context.reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 250),
              alignment: Alignment.topLeft,
              child: _units.length < 2
                  ? (_hydrating
                        ? const KSkeleton(
                            height: KSize.controlHSm,
                            radius: KRadius.md,
                          )
                        : const SizedBox(width: double.infinity))
                  : KSegmented<int>(
                      semanticsId: 'food-unit',
                      options: [
                        for (var i = 0; i < _units.length; i++)
                          (i, _units[i].label),
                      ],
                      selected: _units.indexOf(_unit),
                      onChanged: (i) => setState(() {
                        final grams = _grams;
                        _unit = _units[i];
                        _amount = _unit.isBase
                            ? grams.roundToDouble()
                            : _unit.defaultAmount;
                      }),
                    ),
            ),
            const SizedBox(height: KSpace.s8),
            KSectionHead(
              'Macros',
              trailing: Text(
                'Of your daily goal',
                style: KType.label.copyWith(color: k.ink2),
              ),
            ),
            const SizedBox(height: KSpace.s3),
            KMacroBar(
              name: 'Carbs',
              eaten: t.carbs,
              goal: g?.carbs ?? 0,
              macro: KMacro.carbs,
            ),
            const SizedBox(height: KSpace.s1),
            KMacroBar(
              name: 'Protein',
              eaten: t.protein,
              goal: g?.protein ?? 0,
              macro: KMacro.protein,
            ),
            const SizedBox(height: KSpace.s1),
            KMacroBar(
              name: 'Fat',
              eaten: t.fat,
              goal: g?.fat ?? 0,
              macro: KMacro.fat,
            ),
            if (nutrients.isNotEmpty) ...[
              const SizedBox(height: KSpace.s8),
              const KSectionHead('More nutrients'),
              KList(children: nutrients),
            ],
          ],
        ),
      ],
    );
  }

  /// Only nutrients the food has a value for are listed.
  static List<Widget> _nutrientRows(MealEntity meal, double grams) {
    final n = meal.nutriments;
    double per(double? v100) => (v100 ?? 0) * grams / 100;
    final rows = <(String, double?, String, double)>[
      ('Fibre', n.fiber100, 'g', 1),
      ('Sugar', n.sugars100, 'g', 1),
      ('Saturated fat', n.saturatedFat100, 'g', 1),
      // ONT stores sodium in mg per 100 g; the design shows grams.
      ('Sodium', n.sodium100, 'g', 1000),
      ('Potassium', n.potassium100, 'mg', 1),
      ('Calcium', n.calcium100, 'mg', 1),
      ('Iron', n.iron100, 'mg', 1),
      ('Magnesium', n.magnesium100, 'mg', 1),
      ('Vitamin D', n.vitaminD100, 'µg', 1),
      ('Vitamin B12', n.vitaminB12100, 'µg', 1),
    ];
    return [
      for (final (name, v100, unit, div) in rows)
        if (v100 != null)
          KRow(
            title: name,
            trailing: KRowValue(_fmt(per(v100) / div), unit: unit),
          ),
    ];
  }

  static String _fmt(double v) {
    if (v == 0) return '0';
    if (v < 1) return KFormat.decimal2(v);
    return KFormat.decimal(v);
  }
}
