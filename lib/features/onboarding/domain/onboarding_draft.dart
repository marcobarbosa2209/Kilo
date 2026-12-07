import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/utils/bounds/ranges_const.dart';
import 'package:opennutritracker/core/utils/bounds/validator.dart';
import 'package:opennutritracker/core/utils/calc/calorie_goal_calc.dart';
import 'package:opennutritracker/core/utils/calc/macro_calc.dart';

/// The answers collected over the first-run screens. One instance is passed
/// from About you to Your goal, so Back keeps what was typed.
class OnboardingDraft {
  /// Rate steps, in kg a week.
  static const double rateStep = 0.25;
  static const double rateMin = 0.25;
  static const double rateMax = 1.0;

  UserGenderEntity gender = UserGenderEntity.male;
  DateTime? birthday;
  double? heightCm;
  double? weightKg;
  UserPALEntity? pal;
  UserWeightGoalEntity goal = UserWeightGoalEntity.loseWeight;
  double? targetWeightKg;

  /// Magnitude of the weekly change, always positive. The sign comes from
  /// [goal] in [weeklyWeightGoalKg].
  double rateKgPerWeek = rateMin;

  /// ONT stores the weekly change signed: negative loses, positive gains.
  /// [CalorieGoalCalc.getKcalGoalAdjustment] multiplies it by 1,100 kcal.
  /// Maintain stores nothing, so the goal's own zero adjustment applies.
  double? get weeklyWeightGoalKg => weeklyChangeFor(goal, rateKgPerWeek);

  static double? weeklyChangeFor(UserWeightGoalEntity goal, double rate) =>
      switch (goal) {
        UserWeightGoalEntity.loseWeight => -rate,
        UserWeightGoalEntity.gainWeight => rate,
        UserWeightGoalEntity.maintainWeight => null,
      };

  bool get aboutYouValid =>
      birthday != null &&
      heightError(heightCm) == null &&
      weightError(weightKg) == null &&
      pal != null;

  bool get goalValid =>
      aboutYouValid &&
      (goal == UserWeightGoalEntity.maintainWeight ||
          targetError(targetWeightKg, goal, weightKg) == null);

  /// Null until About you is complete.
  UserEntity? toUser() {
    if (!aboutYouValid) return null;
    final maintain = goal == UserWeightGoalEntity.maintainWeight;
    return UserEntity(
      birthday: birthday!,
      heightCM: heightCm!,
      weightKG: weightKg!,
      gender: gender,
      goal: goal,
      pal: pal!,
      weeklyWeightGoalKg: weeklyWeightGoalKg,
      targetWeightKg: maintain ? null : targetWeightKg,
    );
  }

  static String? heightError(double? cm) {
    if (cm == null ||
        cm < Ranges.plausibleMinHeight ||
        cm > Ranges.plausibleMaxHeight) {
      return 'Enter a height from ${Ranges.plausibleMinHeight.round()} '
          'to ${Ranges.plausibleMaxHeight.round()} cm.';
    }
    return null;
  }

  static String? weightError(double? kg) {
    if (kg == null ||
        kg < Ranges.plausibleMinWeight ||
        kg > Ranges.plausibleMaxWeight) {
      return 'Enter a weight from ${Ranges.plausibleMinWeight.round()} '
          'to ${Ranges.plausibleMaxWeight.round()} kg.';
    }
    return null;
  }

  /// A goal weight has to be on the right side of today's weight.
  static String? targetError(
    double? kg,
    UserWeightGoalEntity goal,
    double? currentKg,
  ) {
    if (kg == null ||
        kg < Ranges.plausibleMinWeight ||
        kg > Ranges.plausibleMaxWeight) {
      return 'Enter a goal weight from ${Ranges.plausibleMinWeight.round()} '
          'to ${Ranges.plausibleMaxWeight.round()} kg.';
    }
    if (currentKg == null) return null;
    if (goal == UserWeightGoalEntity.loseWeight && kg >= currentKg) {
      return 'To lose weight, the goal has to be under your current weight.';
    }
    if (goal == UserWeightGoalEntity.gainWeight && kg <= currentKg) {
      return 'To gain weight, the goal has to be over your current weight.';
    }
    return null;
  }

  static double? parseNumber(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  /// Hint for the date field when the birthday is young enough to be on the
  /// adult equations' edge.
  static bool isUnderAdultAge(DateTime birthday) =>
      ValueValidator.isUnderAdultAge(birthday);
}

/// The daily calorie goal and macros for a profile, as the app will show
/// them after first run. Whole numbers, so the lines on screen add up.
class GoalPlan {
  /// Energy to stay at the same weight (TDEE).
  final int maintenanceKcal;

  /// What to eat in a day: maintenance plus the weekly-rate adjustment.
  final int goalKcal;
  final int carbsG;
  final int proteinG;
  final int fatG;

  /// The goal is under the usual advised minimum for this profile.
  final bool belowFloor;
  final int floorKcal;

  const GoalPlan({
    required this.maintenanceKcal,
    required this.goalKcal,
    required this.carbsG,
    required this.proteinG,
    required this.fatG,
    required this.belowFloor,
    required this.floorKcal,
  });

  /// Negative below maintenance (lose), positive above (gain).
  int get adjustmentKcal => goalKcal - maintenanceKcal;

  factory GoalPlan.of(UserEntity user) {
    final maintenance = CalorieGoalCalc.getTdee(user);
    final goal = CalorieGoalCalc.getTotalKcalGoal(user, 0);
    return GoalPlan(
      maintenanceKcal: maintenance.round(),
      goalKcal: goal.round(),
      carbsG: MacroCalc.getTotalCarbsGoal(goal).round(),
      proteinG: MacroCalc.getTotalProteinsGoal(goal).round(),
      fatG: MacroCalc.getTotalFatsGoal(goal).round(),
      belowFloor: CalorieGoalCalc.isBelowRecommendedDailyKcalFloor(
        goalKcal: goal,
        gender: user.gender,
        caloriesProfile: user.caloriesProfile,
      ),
      floorKcal: CalorieGoalCalc.recommendedDailyKcalFloor(
        gender: user.gender,
        caloriesProfile: user.caloriesProfile,
      ).round(),
    );
  }
}
