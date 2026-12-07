import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/onboarding/domain/onboarding_draft.dart';
import 'package:opennutritracker/features/onboarding/domain/onboarding_saver.dart';
import 'package:opennutritracker/features/profile/presentation/utils/profile_switch_coordinator.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';

/// First run, step 2 of 2: the goal, and the daily calories and macros it
/// gives. Start tracking saves everything and opens Today.
class YourGoalScreen extends StatefulWidget {
  final OnboardingDraft draft;

  const YourGoalScreen({super.key, required this.draft});

  @override
  State<YourGoalScreen> createState() => _YourGoalScreenState();
}

class _YourGoalScreenState extends State<YourGoalScreen> {
  OnboardingDraft get _draft => widget.draft;

  late final _target = TextEditingController(
    text: _draft.targetWeightKg == null
        ? ''
        : KFormat.decimal(_draft.targetWeightKg!),
  );
  bool _saving = false;

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  bool get _maintain => _draft.goal == UserWeightGoalEntity.maintainWeight;

  Future<void> _save() async {
    final user = _draft.toUser();
    if (user == null || _saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    HapticFeedback.lightImpact();
    setState(() => _saving = true);
    try {
      await locator<OnboardingSaver>().save(user);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showKToast(
        context,
        'Your details were not saved.',
        actionLabel: 'Try again',
        onAction: _save,
      );
      return;
    }
    if (!mounted) return;
    // Onboarding also runs for a profile added later, so the tab BLoCs may
    // still hold the previous profile's data: reload them against the now
    // populated active profile before landing on Today.
    ProfileSwitchCoordinator.reloadTabBlocs();
    locator<TodayCubit>().load();
    Navigator.of(
      context,
    ).pushNamedAndRemoveUntil(NavigationOptions.mainRoute, (_) => false);
  }

  /// Sentence under the hero: where the number comes from.
  String _explain(GoalPlan plan) {
    final maintenance = KFormat.integer(plan.maintenanceKcal);
    if (_maintain) return '$maintenance maintenance, to keep your weight';
    final below = _draft.goal == UserWeightGoalEntity.loseWeight;
    return '$maintenance maintenance, '
        '${KFormat.integer(plan.adjustmentKcal.abs())} '
        '${below ? 'below to lose' : 'above to gain'} '
        '${KFormat.decimal2(_draft.rateKgPerWeek)} kg a week';
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final UserEntity? user = _draft.toUser();
    final plan = user == null ? null : GoalPlan.of(user);
    final targetText = _target.text.trim();
    final targetError = _maintain || targetText.isEmpty
        ? null
        : OnboardingDraft.targetError(
            _draft.targetWeightKg,
            _draft.goal,
            _draft.weightKg,
          );
    final reduce = context.reduceMotion;
    return KPage(
      topBar: const KTopBar(),
      actionBar: KActionBar(
        children: [
          KButton(
            _saving ? 'Saving' : 'Start tracking',
            block: true,
            semanticsId: 'your-goal-start',
            onPressed: _draft.goalValid && !_saving ? _save : null,
          ),
        ],
      ),
      children: [
        const KScreenTitle(
          'Your goal',
          label: 'Step 2 of 2. You can change this later in You, Goals.',
        ),
        KCascade(
          gap: KSpace.s6,
          children: [
            KSegmented<UserWeightGoalEntity>(
              semanticsId: 'your-goal-direction',
              options: const [
                (UserWeightGoalEntity.loseWeight, 'Lose'),
                (UserWeightGoalEntity.maintainWeight, 'Maintain'),
                (UserWeightGoalEntity.gainWeight, 'Gain'),
              ],
              selected: _draft.goal,
              onChanged: (g) => setState(() => _draft.goal = g),
            ),
            AnimatedSize(
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 250),
              alignment: Alignment.topLeft,
              child: _maintain
                  ? const SizedBox(width: double.infinity)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        KField(
                          label: 'Goal weight',
                          controller: _target,
                          numeric: true,
                          unit: 'kg',
                          hint: '0',
                          semanticsId: 'your-goal-weight',
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'^\d{0,3}([.,]\d?)?'),
                            ),
                          ],
                          error: targetError,
                          onChanged: (v) => setState(
                            () => _draft.targetWeightKg =
                                OnboardingDraft.parseNumber(v),
                          ),
                        ),
                        const SizedBox(height: KSpace.s4),
                        KList(
                          topRule: true,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: KSpace.s3,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'Rate',
                                      style: KType.body.copyWith(color: k.ink),
                                    ),
                                  ),
                                  KStepper(
                                    value: _draft.rateKgPerWeek,
                                    unit: 'kg a week',
                                    step: OnboardingDraft.rateStep,
                                    min: OnboardingDraft.rateMin,
                                    max: OnboardingDraft.rateMax,
                                    format: (v) => KFormat.decimal2(v),
                                    noun: 'rate',
                                    valueMinWidth: KSpace.s16,
                                    semanticsId: 'your-goal-rate',
                                    onChanged: (v) {
                                      HapticFeedback.selectionClick();
                                      setState(
                                        () =>
                                            _draft.rateKgPerWeek = v.toDouble(),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Container(height: KLayout.hairline, color: k.line),
                      ],
                    ),
            ),
          ],
        ),
        if (plan != null)
          KCascade(
            gap: KSpace.s6,
            children: [
              Semantics(
                label:
                    'Daily calorie goal ${KFormat.integer(plan.goalKcal)} '
                    'kcal, ${_explain(plan)}',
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
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: KAnimatedNumber(
                              value: plan.goalKcal,
                              duration: const Duration(milliseconds: 250),
                              style: KType.numHero.copyWith(color: k.ink),
                            ),
                          ),
                        ),
                        const SizedBox(width: KSpace.s2),
                        Text(
                          'kcal',
                          style: KType.callout.copyWith(color: k.ink2),
                        ),
                      ],
                    ),
                    const SizedBox(height: KSpace.s1),
                    Text(
                      _explain(plan),
                      style: KType.callout.copyWith(color: k.ink2),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: KSpace.s8,
                runSpacing: KSpace.s3,
                children: [
                  KStat(
                    label: 'Carbs',
                    value: KFormat.integer(plan.carbsG),
                    unit: 'g',
                    style: KType.numMd,
                  ),
                  KStat(
                    label: 'Protein',
                    value: KFormat.integer(plan.proteinG),
                    unit: 'g',
                    style: KType.numMd,
                  ),
                  KStat(
                    label: 'Fat',
                    value: KFormat.integer(plan.fatG),
                    unit: 'g',
                    style: KType.numMd,
                  ),
                ],
              ),
              if (plan.belowFloor)
                KBanner(
                  'This is under the ${KFormat.integer(plan.floorKcal)} kcal '
                  'usually advised as a daily minimum. A slower rate or a '
                  'higher goal weight keeps it above.',
                  over: true,
                ),
            ],
          ),
      ],
    );
  }
}
