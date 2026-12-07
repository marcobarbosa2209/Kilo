import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/utils/calc/macro_calc.dart';

/// Macro goals in grams. Kilo: when the user states them in grams those
/// win; otherwise they are ONT's percent of the calorie goal.
class GetMacroGoalUsecase {
  final ConfigRepository _configRepository;

  GetMacroGoalUsecase(this._configRepository);

  static double? _grams(ConfigEntity c, double? g) =>
      c.macroGoalsInGrams && g != null && g > 0 ? g : null;

  Future<double> getCarbsGoal(double totalCalorieGoal) async {
    final config = await _configRepository.getConfig();
    return _grams(config, config.carbsGoalG) ??
        MacroCalc.getTotalCarbsGoal(
          totalCalorieGoal,
          userCarbsGoal: config.userCarbGoalPct,
        );
  }

  Future<double> getFatsGoal(double totalCalorieGoal) async {
    final config = await _configRepository.getConfig();
    return _grams(config, config.fatGoalG) ??
        MacroCalc.getTotalFatsGoal(
          totalCalorieGoal,
          userFatsGoal: config.userFatGoalPct,
        );
  }

  Future<double> getProteinsGoal(double totalCalorieGoal) async {
    final config = await _configRepository.getConfig();
    return _grams(config, config.proteinGoalG) ??
        MacroCalc.getTotalProteinsGoal(
          totalCalorieGoal,
          userProteinsGoal: config.userProteinGoalPct,
        );
  }
}
