import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/utils/app_const.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';

part 'settings_event.dart';

part 'settings_state.dart';

class SettingsBloc extends Bloc<SettingsEvent, SettingsState> {
  final log = Logger('SettingsBloc');

  final GetConfigUsecase _getConfigUsecase;
  final AddConfigUsecase _addConfigUsecase;
  final AddTrackedDayUsecase _addTrackedDayUsecase;
  final GetKcalGoalUsecase _getKcalGoalUsecase;
  final GetMacroGoalUsecase _getMacroGoalUsecase;
  final RemoteSearchCacheDataSource _cachedOffMealDataSource;
  // #173: needed so the Calculations dialog can pre-fill its
  // fibre / sat-fat / sugar sliders with the user's existing per-day
  // overrides rather than always starting from defaults.
  final GetTrackedDayUsecase _getTrackedDayUsecase;

  SettingsBloc(
    this._getConfigUsecase,
    this._addConfigUsecase,
    this._addTrackedDayUsecase,
    this._getKcalGoalUsecase,
    this._getMacroGoalUsecase,
    this._cachedOffMealDataSource,
    this._getTrackedDayUsecase,
  ) : super(SettingsInitial()) {
    on<LoadSettingsEvent>((event, emit) async {
      emit(SettingsLoadingState());

      final userConfig = await _getConfigUsecase.getConfig();
      final appVersion = await AppConst.getVersionNumber();
      final offCacheCount = _cachedOffMealDataSource.count;
      final offCacheSizeBytes = await _cachedOffMealDataSource
          .getStorageSizeBytes();

      emit(
        SettingsLoadedState(
          appVersion,
          userConfig.appTheme,
          showActivityTracking: userConfig.showActivityTracking,
          showMealMacros: userConfig.showMealMacros,
          selectedLocale: userConfig.selectedLocale,
          offCacheCount: offCacheCount,
          offCacheSizeBytes: offCacheSizeBytes,
          showMicronutrients: userConfig.showMicronutrients,
          isDemoData: userConfig.isDemoData,
          defaultToRawFoodUnits: userConfig.defaultToRawFoodUnits,
        ),
      );
    });
  }

  Future<void> clearOffCache() async {
    await _cachedOffMealDataSource.clear();
    add(LoadSettingsEvent());
  }

  void setAppTheme(AppThemeEntity appTheme) async {
    await _addConfigUsecase.setConfigAppTheme(appTheme);
  }

  void setShowActivityTracking(bool showActivityTracking) {
    _addConfigUsecase.setConfigShowActivityTracking(showActivityTracking);
  }

  Future<void> setShowMealMacros(bool showMealMacros) {
    return _addConfigUsecase.setConfigShowMealMacros(showMealMacros);
  }

  Future<void> setSelectedLocale(String? locale) =>
      _addConfigUsecase.setSelectedLocale(locale);

  void setShowMicronutrients(bool show) {
    _addConfigUsecase.setConfigShowMicronutrients(show);
  }

  void setDefaultToRawFoodUnits(bool value) {
    _addConfigUsecase.setConfigDefaultToRawFoodUnits(value);
  }

  Future<double> getKcalAdjustment() async {
    final config = await _getConfigUsecase.getConfig();
    return config.userKcalAdjustment ?? 0;
  }

  Future<double?> getUserCarbGoalPct() async {
    final config = await _getConfigUsecase.getConfig();
    return config.userCarbGoalPct;
  }

  Future<double?> getUserProteinGoalPct() async {
    final config = await _getConfigUsecase.getConfig();
    return config.userProteinGoalPct;
  }

  Future<double?> getUserFatGoalPct() async {
    final config = await _getConfigUsecase.getConfig();
    return config.userFatGoalPct;
  }

  Future<void> setKcalAdjustment(double kcalAdjustment) async {
    await _addConfigUsecase.setConfigKcalAdjustment(kcalAdjustment);
  }

  Future<int?> getDailyWaterGoalMl() async {
    final config = await _getConfigUsecase.getConfig();
    return config.dailyWaterGoalMl;
  }

  Future<void> setDailyWaterGoalMl(int goalMl) async {
    await _addConfigUsecase.setConfigDailyWaterGoalMl(goalMl);
  }

  Future<void> setMacroGoals(
    double carbGoalPct,
    double proteinGoalPct,
    double fatGoalPct,
  ) async {
    await _addConfigUsecase.setConfigMacroGoalPct(
      carbGoalPct.toInt() / 100,
      proteinGoalPct.toInt() / 100,
      fatGoalPct.toInt() / 100,
    );
  }

  // #150: per-meal kcal share configuration
  Future<Map<String, int>> getMealKcalSharesPct() async {
    final config = await _getConfigUsecase.getConfig();
    return config.mealKcalSharesPct;
  }

  Future<void> setMealKcalSharesPct(Map<String, int> shares) async {
    await _addConfigUsecase.setConfigMealKcalSharesPct(shares);
  }

  /// The day a goal edit means by "today": the logical day under the
  /// configured "Day starts at" boundary (#139), the one Home and the
  /// Diary show, and the one an entry logged now is filed under. On a
  /// 22:00 boundary at 20:40 that is yesterday's date; `DateTime.now()`
  /// would put the goal on a day the user is not looking at (#1360).
  ///
  /// Resolve it once per save and pass the result to every call that
  /// follows, so the row check, its creation and the per-nutrient writes
  /// cannot land on two different days if the boundary passes mid-save.
  Future<DateTime> getCurrentLogicalDay() async {
    final config = await _getConfigUsecase.getConfig();
    return DayBoundaryCalc.currentLogicalDayMinutes(
      config.dayStartOffsetTotalMinutes,
    );
  }

  /// #173: read today's per-nutrient goal overrides from the stored
  /// TrackedDayDBO row. The dialog uses these to pre-fill the sliders
  /// so users see their previously-saved targets rather than defaults.
  /// Returns nulls (and a null entity) when nothing has been logged
  /// for the day yet.
  Future<TrackedDayEntity?> getTodayTrackedDay(DateTime day) async {
    return await _getTrackedDayUsecase.getTrackedDay(day);
  }

  /// #173 (+follow-up): persist user-set per-nutrient goals to today's
  /// tracked-day row. Must be called after ensuring the row exists (the
  /// macro updateTrackedDay flow takes care of creating it). Accepts
  /// the original three nutrients plus the seven from the follow-up.
  Future<void> setTodayNutrientGoals(
    DateTime day, {
    double? fibreGoal,
    double? satFatGoal,
    double? sugarsGoal,
    double? sodiumGoal,
    double? calciumGoal,
    double? ironGoal,
    double? potassiumGoal,
    double? vitaminDGoal,
    double? vitaminB12Goal,
    double? magnesiumGoal,
    bool clearAll = false,
  }) async {
    await withTrackedDayLockOnProfile(
      () => _addTrackedDayUsecase.updateDayNutrientGoals(
        day,
        fibreGoal: fibreGoal,
        satFatGoal: satFatGoal,
        sugarsGoal: sugarsGoal,
        sodiumGoal: sodiumGoal,
        calciumGoal: calciumGoal,
        ironGoal: ironGoal,
        potassiumGoal: potassiumGoal,
        vitaminDGoal: vitaminDGoal,
        vitaminB12Goal: vitaminB12Goal,
        magnesiumGoal: magnesiumGoal,
        clearAll: clearAll,
      ),
    );
  }

  Future<void> updateTrackedDay(DateTime day) =>
      // The goal counts the day's activities, so it is read and written
      // with no boundary move between (#1317).
      withTrackedDayLockOnProfile(() async {
        final totalKcalGoal = await _getKcalGoalUsecase.getKcalGoal();
        final totalCarbsGoal = await _getMacroGoalUsecase.getCarbsGoal(
          totalKcalGoal,
        );
        final totalFatGoal = await _getMacroGoalUsecase.getFatsGoal(
          totalKcalGoal,
        );
        final totalProteinGoal = await _getMacroGoalUsecase.getProteinsGoal(
          totalKcalGoal,
        );

        final hasTrackedDay = await _addTrackedDayUsecase.hasTrackedDay(day);

        if (hasTrackedDay) {
          await _addTrackedDayUsecase.updateDayCalorieGoal(day, totalKcalGoal);
          await _addTrackedDayUsecase.updateDayMacroGoals(
            day,
            carbsGoal: totalCarbsGoal,
            fatGoal: totalFatGoal,
            proteinGoal: totalProteinGoal,
          );
        } else {
          // No diary entry yet for this day (e.g. first thing in the
          // morning, or right after onboarding). Create the row from the
          // current goals, as callers rely on: without it, follow-up
          // writes like setTodayNutrientGoals find no row and are
          // silently skipped (#1348). Same creation pattern as
          // MealDetailBloc/ActivityDetailBloc.
          await _addTrackedDayUsecase.addNewTrackedDay(
            day,
            totalKcalGoal,
            totalCarbsGoal,
            totalFatGoal,
            totalProteinGoal,
          );
        }
      });
}
