import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/goals/domain/goals_service.dart';

/// Kilo: rename, add, remove and reorder the meals of the day, and give
/// each a share of the day's calories. Changes save as they are made.
class MealsScreen extends StatefulWidget {
  const MealsScreen({super.key});

  @override
  State<MealsScreen> createState() => _MealsScreenState();
}

class _MealsScreenState extends State<MealsScreen> {
  final _service = locator<GoalsService>();
  GoalsSnapshot? _s;
  List<MealSlotEntity> _slots = const [];
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final s = await _service.load();
      if (!mounted) return;
      setState(() {
        _s = s;
        _slots = List.of(s.config.mealSlots);
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  /// Optimistic: the list changes at once, the write follows.
  Future<void> _save(List<MealSlotEntity> next) async {
    final before = _slots;
    setState(() => _slots = next);
    try {
      await _service.setMealSlots(next);
    } catch (_) {
      if (!mounted) return;
      setState(() => _slots = before);
      showKToast(context, 'Meals not saved. Try again.');
    }
  }

  int get _total => _slots.fold(0, (s, m) => s + m.shareOfDayPct);

  Future<void> _edit(MealSlotEntity? slot) async {
    final isNew = slot == null;
    final name = TextEditingController(text: slot?.name ?? '');
    var share = slot?.shareOfDayPct ?? (100 - _total).clamp(5, 100);
    final result = await showKSheet<String>(
      context: context,
      title: isNew ? 'Add meal' : slot.name,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            KField(
              label: 'Name',
              controller: name,
              hint: 'Pre-workout',
              autofocus: isNew,
              semanticsId: 'meal-name-field',
            ),
            const SizedBox(height: KSpace.s4),
            Text(
              'Share of the day',
              style: KType.label.copyWith(color: ctx.k.ink2),
            ),
            const SizedBox(height: KSpace.s2),
            Row(
              children: [
                KStepper(
                  value: share,
                  step: 5,
                  min: 0,
                  max: 100,
                  unit: '%',
                  noun: 'share',
                  format: KFormat.integer,
                  onChanged: (v) => setSheet(() => share = v.toInt()),
                ),
                const SizedBox(width: KSpace.s4),
                if (_s != null)
                  Text(
                    KFormat.kcal(_s!.kcalGoal * share / 100),
                    style: KType.callout.copyWith(color: ctx.k.ink2),
                  ),
              ],
            ),
            if (!isNew && _slots.length > 1) ...[
              const SizedBox(height: KSpace.s4),
              KList(
                topRule: true,
                children: [
                  KRow(
                    title: 'Remove meal',
                    titleStyle: KType.body.copyWith(color: ctx.k.over),
                    semanticsId: 'meal-remove',
                    sub:
                        'Foods already logged move to ${_slots.first.id == slot.id ? _slots[1].name : _slots.first.name}',
                    onTap: () => Navigator.of(ctx).pop('remove'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
      primary: Builder(
        builder: (ctx) => KButton(
          isNew ? 'Add meal' : 'Save meal',
          block: true,
          semanticsId: 'meal-save',
          onPressed: () => Navigator.of(ctx).pop('save'),
        ),
      ),
    );
    if (result == null) return;
    HapticFeedback.lightImpact();
    if (result == 'remove' && slot != null) {
      final before = _slots;
      await _save(_slots.where((s) => s.id != slot.id).toList());
      if (mounted) {
        showKToast(
          context,
          '${slot.name} removed',
          actionLabel: 'Undo',
          onAction: () => _save(before),
        );
      }
      return;
    }
    final n = name.text.trim();
    if (n.isEmpty) {
      if (mounted) showKToast(context, 'A meal needs a name.');
      return;
    }
    if (isNew) {
      await _save([
        ..._slots,
        MealSlotEntity(
          id: IdGenerator.getUniqueID(),
          name: n,
          order: _slots.length,
          shareOfDayPct: share,
          legacyType: IntakeTypeEntity.snack,
        ),
      ]);
    } else {
      await _save([
        for (final s in _slots)
          s.id == slot.id ? s.copyWith(name: n, shareOfDayPct: share) : s,
      ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final s = _s;
    final total = _total;
    return KPage(
      topBar: const KTopBar(),
      gap: KSpace.s6,
      children: [
        const KScreenTitle(
          'Meals',
          label: 'Rename, reorder and set a share of the day for each.',
        ),
        if (_error)
          KErrorState(
            title: 'Meals could not be loaded',
            text: 'Nothing was changed. Try again.',
            onRetry: _load,
          )
        else if (s == null)
          const Column(
            children: [
              KSkeletonRow(lead: false),
              KSkeletonRow(lead: false),
              KSkeletonRow(lead: false),
            ],
          )
        else
          KCascade(
            children: [
              if (total != 100) ...[
                KBanner(
                  'Shares add up to $total%. Meal goals only add up to the '
                  'day when they make 100%.',
                  over: true,
                ),
                const SizedBox(height: KSpace.s4),
              ],
              Container(height: KLayout.hairline, color: k.line),
              ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                proxyDecorator: (child, _, a) => Material(
                  color: k.bgRaised,
                  child: ScaleTransition(
                    scale: Tween(begin: 1.0, end: 1.02).animate(a),
                    child: child,
                  ),
                ),
                onReorderItem: (from, to) {
                  HapticFeedback.selectionClick();
                  final next = List.of(_slots);
                  next.insert(to, next.removeAt(from));
                  _save(next);
                },
                children: [
                  for (var i = 0; i < _slots.length; i++)
                    _MealRow(
                      key: ValueKey(_slots[i].id),
                      index: i,
                      slot: _slots[i],
                      snapshot: s,
                      last: i == _slots.length - 1,
                      onTap: () => _edit(_slots[i]),
                    ),
                ],
              ),
              const SizedBox(height: KSpace.s6),
              Align(
                alignment: Alignment.centerLeft,
                child: KButton.tonal(
                  'Add meal',
                  icon: KIcons.plus,
                  semanticsId: 'meals-add',
                  onPressed: _slots.length >= MealSlotEntity.maxSlots
                      ? null
                      : () => _edit(null),
                ),
              ),
              const SizedBox(height: KSpace.s3),
              Text(
                'Up to ${MealSlotEntity.maxSlots} meals. Shares add up to 100%.',
                style: KType.label.copyWith(color: k.ink2),
              ),
            ],
          ),
      ],
    );
  }
}

class _MealRow extends StatelessWidget {
  final int index;
  final MealSlotEntity slot;
  final GoalsSnapshot snapshot;
  final bool last;
  final VoidCallback onTap;

  const _MealRow({
    super.key,
    required this.index,
    required this.slot,
    required this.snapshot,
    required this.last,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final f = slot.shareOfDayPct / 100;
    final sub =
        '${KFormat.integer(slot.carbsGoalG ?? snapshot.carbsG * f)} g carbs, '
        '${KFormat.integer(slot.proteinGoalG ?? snapshot.proteinG * f)} g protein, '
        '${KFormat.integer(slot.fatGoalG ?? snapshot.fatG * f)} g fat';
    return DecoratedBox(
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(color: k.line, width: KLayout.hairline),
              ),
      ),
      child: Row(
        children: [
          Transform.translate(
            offset: const Offset(-10, 0),
            child: ReorderableDragStartListener(
              index: index,
              child: Semantics(
                label: 'Reorder ${slot.name}',
                button: true,
                child: SizedBox(
                  width: KSize.tapMin,
                  height: KSize.tapMin,
                  child: Icon(KIcons.dotsSixVertical, size: 24, color: k.ink3),
                ),
              ),
            ),
          ),
          Expanded(
            child: Transform.translate(
              offset: const Offset(-6, 0),
              child: KRow(
                title: slot.name,
                sub: sub,
                semanticsId: 'meals-row',
                onTap: onTap,
                trailing: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KRowValue(
                      KFormat.integer(slot.kcalGoal(snapshot.kcalGoal)),
                      unit: 'kcal',
                    ),
                    Text(
                      '${slot.shareOfDayPct}%',
                      style: KType.numXs.copyWith(color: k.ink2),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
