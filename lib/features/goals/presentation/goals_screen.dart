import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/goals/domain/goals_service.dart';
import 'package:opennutritracker/features/goals/presentation/meals_screen.dart';

/// Kilo: daily calorie goal, macro goals and weight goal. Every control
/// saves as it changes; there is no Save button.
class GoalsScreen extends StatefulWidget {
  /// Opens nutrient goals (built with the You screens).
  final void Function(BuildContext context)? onNutrientGoals;

  const GoalsScreen({super.key, this.onNutrientGoals});

  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  final _service = locator<GoalsService>();
  GoalsSnapshot? _s;
  bool _error = false;
  bool _grams = false;
  final _c = TextEditingController();
  final _p = TextEditingController();
  final _f = TextEditingController();
  String? _macroError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _c.dispose();
    _p.dispose();
    _f.dispose();
    super.dispose();
  }

  Future<void> _load({bool resetFields = true}) async {
    try {
      final s = await _service.load();
      if (!mounted) return;
      setState(() {
        _s = s;
        _error = false;
        if (resetFields) {
          _grams = s.config.macroGoalsInGrams;
          _fillFields(s);
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  void _fillFields(GoalsSnapshot s) {
    if (_grams) {
      _c.text = KFormat.integer(s.carbsG).replaceAll(',', '');
      _p.text = KFormat.integer(s.proteinG).replaceAll(',', '');
      _f.text = KFormat.integer(s.fatG).replaceAll(',', '');
    } else {
      final k = s.kcalGoal <= 0 ? 1 : s.kcalGoal;
      _c.text = (s.carbsG * 4 / k * 100).round().toString();
      _p.text = (s.proteinG * 4 / k * 100).round().toString();
      _f.text = (s.fatG * 9 / k * 100).round().toString();
    }
    _macroError = null;
  }

  double _v(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.')) ?? 0;

  Future<void> _saveMacros() async {
    final c = _v(_c), p = _v(_p), f = _v(_f);
    if (!_grams && (c + p + f).round() != 100) {
      setState(
        () => _macroError =
            'Percentages add up to ${(c + p + f).round()}%. Make them 100%.',
      );
      return;
    }
    setState(() => _macroError = null);
    try {
      if (_grams) {
        await _service.setMacroGrams(c, p, f);
      } else {
        await _service.setMacroPercent(c, p, f);
      }
      await _load(resetFields: false);
    } catch (_) {
      if (mounted) showKToast(context, 'Macro goals not saved. Try again.');
    }
  }

  Future<void> _setMode(bool grams) async {
    final s = _s;
    if (s == null || grams == _grams) return;
    setState(() {
      _grams = grams;
      _fillFields(s);
    });
    await _saveMacros();
  }

  Future<void> _setAdjustment(num v) async {
    HapticFeedback.selectionClick();
    final s = _s;
    if (s == null) return;
    try {
      await _service.setManualAdjustment(v.toDouble());
      await _load(resetFields: false);
    } catch (_) {
      if (mounted) showKToast(context, 'Adjustment not saved. Try again.');
    }
  }

  Future<void> _editGoalWeight() async {
    final s = _s;
    if (s == null) return;
    final c = TextEditingController(
      text: KFormat.decimal(s.user.targetWeightKg ?? s.user.weightKG),
    );
    final value = await showKSheet<double>(
      context: context,
      title: 'Goal weight',
      builder: (ctx) => KField(
        controller: c,
        numeric: true,
        unit: 'kg',
        autofocus: true,
        semanticsId: 'goals-goal-weight-field',
      ),
      primary: Builder(
        builder: (ctx) => KButton(
          'Save goal weight',
          block: true,
          onPressed: () => Navigator.of(
            ctx,
          ).pop(double.tryParse(c.text.replaceAll(',', '.'))),
        ),
      ),
    );
    if (value == null || value < 30 || value > 300) return;
    final u = s.user;
    u.targetWeightKg = value;
    u.goal = value < u.weightKG - .2
        ? UserWeightGoalEntity.loseWeight
        : value > u.weightKG + .2
        ? UserWeightGoalEntity.gainWeight
        : UserWeightGoalEntity.maintainWeight;
    await _saveUser();
  }

  Future<void> _editRate() async {
    final s = _s;
    if (s == null) return;
    var goal = s.user.goal;
    var rate = s.weeklyRateKg == 0 ? .25 : s.weeklyRateKg;
    final ok = await showKSheet<bool>(
      context: context,
      title: 'Rate',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            KSegmented<UserWeightGoalEntity>(
              options: const [
                (UserWeightGoalEntity.loseWeight, 'Lose'),
                (UserWeightGoalEntity.maintainWeight, 'Maintain'),
                (UserWeightGoalEntity.gainWeight, 'Gain'),
              ],
              selected: goal,
              onChanged: (g) => setSheet(() => goal = g),
            ),
            if (goal != UserWeightGoalEntity.maintainWeight) ...[
              const SizedBox(height: KSpace.s4),
              Align(
                alignment: Alignment.centerLeft,
                child: KStepper(
                  value: rate,
                  step: .25,
                  min: .25,
                  max: 1,
                  unit: 'kg a week',
                  noun: 'rate',
                  format: KFormat.decimal2,
                  onChanged: (v) => setSheet(() => rate = v.toDouble()),
                ),
              ),
            ],
          ],
        ),
      ),
      primary: Builder(
        builder: (ctx) => KButton(
          'Save rate',
          block: true,
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ),
    );
    if (ok != true) return;
    final u = s.user;
    u.goal = goal;
    u.weeklyWeightGoalKg = switch (goal) {
      UserWeightGoalEntity.loseWeight => -rate,
      UserWeightGoalEntity.gainWeight => rate,
      UserWeightGoalEntity.maintainWeight => 0,
    };
    await _saveUser();
  }

  Future<void> _saveUser() async {
    try {
      await _service.saveUser(_s!.user);
      await _load();
    } catch (_) {
      if (mounted) showKToast(context, 'Goal not saved. Try again.');
    }
  }

  void _explain() {
    final s = _s!;
    showKSheet<void>(
      context: context,
      title: 'How this is calculated',
      builder: (ctx) => Text(
        'Maintenance is the energy you use in a day, from your sex, age, '
        'height, weight and activity level (IOM 2005 equations): '
        '${KFormat.kcal(s.maintenance)}.\n\n'
        'Your goal changes it by ${KFormat.integer(s.goalAdjustment.abs())} '
        'kcal a day (1 kg of body weight is about 7,700 kcal). '
        'The manual adjustment is added on top.\n\n'
        'Workouts and cardio never change the goal.',
        style: KType.body.copyWith(color: ctx.k.ink2),
      ),
    );
  }

  String _sub(GoalsSnapshot s) {
    final adj = s.goalAdjustment;
    final m = KFormat.integer(s.maintenance);
    if (adj.abs() < 1) return '$m maintenance';
    final dir = adj < 0 ? 'below to lose' : 'above to gain';
    return '$m maintenance, ${KFormat.integer(adj.abs())} $dir '
        '${KFormat.decimal2(s.weeklyRateKg)} kg a week';
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final k = context.k;
    if (_error) {
      return KPage(
        topBar: const KTopBar(),
        children: [
          const KScreenTitle('Goals'),
          KErrorState(
            title: 'Goals could not be loaded',
            text: 'Nothing was changed. Try again.',
            onRetry: _load,
          ),
        ],
      );
    }
    return KPage(
      topBar: const KTopBar(),
      children: [
        const KScreenTitle('Goals'),
        KLoadSwitch(
          loading: s == null,
          skeleton: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              KSkeleton.line(width: 120),
              SizedBox(height: KSpace.s3),
              KSkeleton(width: 200, height: 64, radius: KRadius.sm),
              SizedBox(height: KSpace.s3),
              KSkeleton.line(width: 240),
              SizedBox(height: KSpace.s8),
              KSkeletonRow(lead: false),
              KSkeletonRow(lead: false),
            ],
          ),
          child: s == null
              ? const SizedBox.shrink()
              : KCascade(
                  children: [
                    Semantics(
                      label:
                          'Daily calorie goal ${KFormat.kcal(s.kcalGoal)}. '
                          '${_sub(s)}',
                      excludeSemantics: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Daily calorie goal',
                            style: KType.callout.copyWith(color: k.ink2),
                          ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              KAnimatedNumber(
                                value: s.kcalGoal,
                                style: KType.numHero.copyWith(color: k.ink),
                              ),
                              const SizedBox(width: KSpace.s1),
                              Text(
                                'kcal',
                                style: KType.callout.copyWith(color: k.ink2),
                              ),
                            ],
                          ),
                          Text(
                            _sub(s),
                            style: KType.callout.copyWith(color: k.ink2),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: KSpace.s6),
                    KList(
                      topRule: true,
                      children: [
                        KRow(
                          title: 'How this is calculated',
                          chevron: true,
                          semanticsId: 'goals-how',
                          onTap: _explain,
                        ),
                        KRow(
                          title: 'Manual adjustment',
                          trailing: KStepper(
                            value: s.manualAdjustment,
                            step: 50,
                            min: -1000,
                            max: 1000,
                            unit: 'kcal',
                            noun: 'adjustment',
                            valueMinWidth: 64,
                            format: KFormat.integer,
                            semanticsId: 'goals-adjustment',
                            onChanged: _setAdjustment,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: KLayout.section),
                    const KSectionHead('Macros'),
                    const SizedBox(height: KSpace.s4),
                    KSegmented<bool>(
                      semanticsId: 'goals-macro-mode',
                      options: const [(false, 'Percent'), (true, 'Grams')],
                      selected: _grams,
                      onChanged: _setMode,
                    ),
                    const SizedBox(height: KSpace.s4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final (label, ctl) in [
                          ('Carbs', _c),
                          ('Protein', _p),
                          ('Fat', _f),
                        ]) ...[
                          if (label != 'Carbs')
                            const SizedBox(width: KSpace.s3),
                          Expanded(
                            child: Focus(
                              onFocusChange: (has) {
                                if (!has) _saveMacros();
                              },
                              child: KField(
                                label: label,
                                controller: ctl,
                                numeric: true,
                                decimal: false,
                                unit: _grams ? 'g' : '%',
                                textInputAction: TextInputAction.done,
                                semanticsId:
                                    'goals-macro-${label.toLowerCase()}',
                                onSubmitted: (_) => _saveMacros(),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: KSpace.s2),
                    Text(
                      _macroError ??
                          (_grams
                              ? 'Adds up to ${KFormat.kcal(s.macrosKcal)}'
                              : '${KFormat.integer(s.carbsG)} g carbs, '
                                    '${KFormat.integer(s.proteinG)} g protein, '
                                    '${KFormat.integer(s.fatG)} g fat'),
                      style: KType.label.copyWith(
                        color: _macroError != null ? k.over : k.ink2,
                      ),
                    ),
                    const SizedBox(height: KLayout.section),
                    const KSectionHead('Weight'),
                    KList(
                      children: [
                        KRow(
                          title: 'Goal weight',
                          chevron: true,
                          semanticsId: 'goals-goal-weight',
                          trailing: KRowValue(
                            s.user.targetWeightKg == null
                                ? 'Not set'
                                : s.user.targetWeightKg!.toStringAsFixed(1),
                            unit: s.user.targetWeightKg == null ? null : 'kg',
                          ),
                          onTap: _editGoalWeight,
                        ),
                        KRow(
                          title: 'Rate',
                          chevron: true,
                          semanticsId: 'goals-rate',
                          trailing: KRowValue(
                            s.user.goal == UserWeightGoalEntity.maintainWeight
                                ? 'Maintain'
                                : KFormat.decimal2(s.weeklyRateKg),
                            unit:
                                s.user.goal ==
                                    UserWeightGoalEntity.maintainWeight
                                ? null
                                : 'kg a week',
                          ),
                          onTap: _editRate,
                        ),
                      ],
                    ),
                    const SizedBox(height: KLayout.section),
                    const KSectionHead('More'),
                    KList(
                      children: [
                        KRow(
                          title: 'Goals per meal',
                          chevron: true,
                          semanticsId: 'goals-per-meal',
                          onTap: () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const MealsScreen(),
                              ),
                            );
                            _load(resetFields: false);
                          },
                        ),
                        KRow(
                          title: 'Nutrient goals',
                          chevron: true,
                          semanticsId: 'goals-nutrients',
                          onTap: widget.onNutrientGoals == null
                              ? null
                              : () => widget.onNutrientGoals!(context),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
