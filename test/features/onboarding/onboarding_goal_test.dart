import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/utils/calc/calorie_goal_calc.dart';
import 'package:opennutritracker/features/onboarding/domain/onboarding_draft.dart';

OnboardingDraft _draft({
  UserWeightGoalEntity goal = UserWeightGoalEntity.loseWeight,
  double rate = 0.25,
  double? target = 75,
}) => OnboardingDraft()
  ..gender = UserGenderEntity.male
  ..birthday = DateTime(1995, 3, 14)
  ..heightCm = 178
  ..weightKg = 80
  ..pal = UserPALEntity.active
  ..goal = goal
  ..rateKgPerWeek = rate
  ..targetWeightKg = target;

void main() {
  group('weekly rate sign', () {
    test('lose is negative, gain positive, maintain stores nothing', () {
      expect(_draft().weeklyWeightGoalKg, -0.25);
      expect(
        _draft(goal: UserWeightGoalEntity.gainWeight).weeklyWeightGoalKg,
        0.25,
      );
      expect(
        _draft(goal: UserWeightGoalEntity.maintainWeight).weeklyWeightGoalKg,
        isNull,
      );
    });

    test('the signed rate is what getKcalGoalAdjustment expects', () {
      // 1 kg a week is 1,100 kcal a day in ONT; negative removes calories.
      expect(
        CalorieGoalCalc.getKcalGoalAdjustment(
          UserWeightGoalEntity.loseWeight,
          weeklyWeightGoalKg: -0.25,
        ),
        closeTo(-275, 1e-9),
      );
      expect(
        CalorieGoalCalc.getKcalGoalAdjustment(
          UserWeightGoalEntity.gainWeight,
          weeklyWeightGoalKg: 0.5,
        ),
        closeTo(550, 1e-9),
      );
    });
  });

  group('GoalPlan', () {
    test('maintenance is the TDEE, goal is maintenance plus adjustment', () {
      final user = _draft().toUser()!;
      final plan = GoalPlan.of(user);
      expect(plan.maintenanceKcal, CalorieGoalCalc.getTdee(user).round());
      expect(plan.goalKcal, CalorieGoalCalc.getTotalKcalGoal(user, 0).round());
      expect(plan.adjustmentKcal, closeTo(-275, 1));
      expect(plan.goalKcal, lessThan(plan.maintenanceKcal));
    });

    test('gain goes above maintenance, maintain equals it', () {
      final gain = GoalPlan.of(
        _draft(goal: UserWeightGoalEntity.gainWeight, target: 85).toUser()!,
      );
      expect(gain.adjustmentKcal, closeTo(275, 1));
      final keep = GoalPlan.of(
        _draft(goal: UserWeightGoalEntity.maintainWeight).toUser()!,
      );
      expect(keep.adjustmentKcal, 0);
      expect(keep.goalKcal, keep.maintenanceKcal);
    });

    test('a faster rate lowers the goal further', () {
      final slow = GoalPlan.of(_draft(rate: 0.25).toUser()!);
      final fast = GoalPlan.of(_draft(rate: 1.0).toUser()!);
      expect(fast.adjustmentKcal, closeTo(-1100, 1));
      expect(fast.goalKcal, lessThan(slow.goalKcal));
    });

    test('macros use the default 60 / 15 / 25 split of the goal', () {
      final plan = GoalPlan.of(_draft().toUser()!);
      expect(plan.carbsG, closeTo(plan.goalKcal * 0.6 / 4, 1));
      expect(plan.proteinG, closeTo(plan.goalKcal * 0.15 / 4, 1));
      expect(plan.fatG, closeTo(plan.goalKcal * 0.25 / 9, 1));
    });
  });

  group('validation', () {
    test('goal weight has to be on the right side of today\'s weight', () {
      expect(
        OnboardingDraft.targetError(85, UserWeightGoalEntity.loseWeight, 80),
        isNotNull,
      );
      expect(
        OnboardingDraft.targetError(75, UserWeightGoalEntity.loseWeight, 80),
        isNull,
      );
      expect(
        OnboardingDraft.targetError(75, UserWeightGoalEntity.gainWeight, 80),
        isNotNull,
      );
    });

    test('height and weight outside plausible ranges are errors', () {
      expect(OnboardingDraft.heightError(50), isNotNull);
      expect(OnboardingDraft.heightError(178), isNull);
      expect(OnboardingDraft.weightError(10), isNotNull);
      expect(OnboardingDraft.weightError(78.4), isNull);
    });

    test('maintain needs no goal weight; lose and gain do', () {
      expect(
        _draft(
          goal: UserWeightGoalEntity.maintainWeight,
          target: null,
        ).goalValid,
        isTrue,
      );
      expect(_draft(target: null).goalValid, isFalse);
      expect(_draft().goalValid, isTrue);
      expect(_draft().toUser()!.targetWeightKg, 75);
    });
  });
}
