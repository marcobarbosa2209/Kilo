import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/utils/calc/calorie_goal_calc.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';

/// Everything the Goals screens show.
class GoalsSnapshot {
  final UserEntity user;
  final ConfigEntity config;
  final double kcalGoal;
  final double maintenance;
  final double goalAdjustment;
  final double carbsG;
  final double proteinG;
  final double fatG;

  const GoalsSnapshot({
    required this.user,
    required this.config,
    required this.kcalGoal,
    required this.maintenance,
    required this.goalAdjustment,
    required this.carbsG,
    required this.proteinG,
    required this.fatG,
  });

  /// "2,480 maintenance, 280 below to lose 0.25 kg a week" style facts.
  double get manualAdjustment => config.userKcalAdjustment ?? 0;

  /// kcal the three macro goals add up to (4 / 4 / 9 per gram).
  double get macrosKcal => carbsG * 4 + proteinG * 4 + fatG * 9;

  /// Weekly rate in kg (always positive), from the user or the goal's
  /// ONT default (500 kcal/day ~ 0.45 kg a week).
  double get weeklyRateKg {
    final w = user.weeklyWeightGoalKg;
    if (w != null) return w.abs();
    return user.goal == UserWeightGoalEntity.maintainWeight ? 0 : 0.5;
  }
}

/// Kilo: reads and changes goals in one place. Every change re-targets
/// today's diary row so Today shows the new goal at once.
class GoalsService {
  final GetUserUsecase _getUser;
  final AddUserUsecase _addUser;
  final GetConfigUsecase _getConfig;
  final AddConfigUsecase _addConfig;
  final GetKcalGoalUsecase _getKcalGoal;
  final GetMacroGoalUsecase _getMacroGoal;
  final AddTrackedDayUsecase _addTrackedDay;
  final void Function() onChanged;

  GoalsService(
    this._getUser,
    this._addUser,
    this._getConfig,
    this._addConfig,
    this._getKcalGoal,
    this._getMacroGoal,
    this._addTrackedDay, {
    required this.onChanged,
  });

  Future<GoalsSnapshot> load() async {
    final user = await _getUser.getUserData();
    final config = await _getConfig.getConfig();
    final kcal = await _getKcalGoal.getKcalGoal();
    return GoalsSnapshot(
      user: user,
      config: config,
      kcalGoal: kcal,
      maintenance: CalorieGoalCalc.getTdee(user),
      goalAdjustment: CalorieGoalCalc.getKcalGoalAdjustment(
        user.goal,
        weeklyWeightGoalKg: user.weeklyWeightGoalKg,
      ),
      carbsG: await _getMacroGoal.getCarbsGoal(kcal),
      proteinG: await _getMacroGoal.getProteinsGoal(kcal),
      fatG: await _getMacroGoal.getFatsGoal(kcal),
    );
  }

  Future<void> saveUser(UserEntity user) async {
    await _addUser.addUser(user);
    await _retargetToday();
  }

  Future<void> setManualAdjustment(double kcal) async {
    await _addConfig.setConfigKcalAdjustment(kcal);
    await _retargetToday();
  }

  /// Percent mode (ONT): shares of the calorie goal, adding up to 100.
  Future<void> setMacroPercent(double carbs, double protein, double fat) async {
    await _addConfig.setConfigMacroGoalPct(carbs, protein, fat);
    await _addConfig.setMacroGoalGrams(useGrams: false);
    await _retargetToday();
  }

  /// Grams mode (Kilo).
  Future<void> setMacroGrams(double carbs, double protein, double fat) async {
    await _addConfig.setMacroGoalGrams(
      useGrams: true,
      carbsG: carbs,
      proteinG: protein,
      fatG: fat,
    );
    await _retargetToday();
  }

  Future<void> setMealSlots(List<MealSlotEntity> slots) async {
    await _addConfig.setMealSlots([
      for (var i = 0; i < slots.length; i++) slots[i].copyWith(order: i),
    ]);
    onChanged();
  }

  Future<void> _retargetToday() async {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    await withTrackedDayLockOnProfile(() async {
      final kcal = await _getKcalGoal.getKcalGoal();
      final carbs = await _getMacroGoal.getCarbsGoal(kcal);
      final fat = await _getMacroGoal.getFatsGoal(kcal);
      final protein = await _getMacroGoal.getProteinsGoal(kcal);
      if (await _addTrackedDay.hasTrackedDay(day)) {
        await _addTrackedDay.updateDayCalorieGoal(day, kcal);
        await _addTrackedDay.updateDayMacroGoals(
          day,
          carbsGoal: carbs,
          fatGoal: fat,
          proteinGoal: protein,
        );
      } else {
        await _addTrackedDay.addNewTrackedDayIfAbsent(
          day,
          kcal,
          carbs,
          fat,
          protein,
        );
      }
    });
    onChanged();
  }
}
