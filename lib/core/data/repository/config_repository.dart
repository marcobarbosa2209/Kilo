import 'package:opennutritracker/core/data/dbo/meal_slot_dbo.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/dbo/app_theme_dbo.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';

class ConfigRepository {
  final ConfigDataSource _configDataSource;

  ConfigRepository(this._configDataSource);

  Future<void> updateConfig(ConfigEntity configEntity) async {
    final configDBO = ConfigDBO.fromConfigEntity(configEntity);
    await _configDataSource.addConfig(configDBO);
  }

  Future<void> setConfigDisclaimer(bool hasAcceptedDisclaimer) async {
    await _configDataSource.setConfigDisclaimer(hasAcceptedDisclaimer);
  }

  Future<void> setConfigHasAcceptedPolicy(bool hasAcceptedPolicy) async {
    await _configDataSource.setConfigAcceptedPolicy(hasAcceptedPolicy);
  }

  Future<void> setConfigPolicyNoticeRevisionSeen(int revision) async {
    await _configDataSource.setConfigPolicyNoticeRevisionSeen(revision);
  }

  Future<AppThemeEntity> getConfigAppTheme() async {
    final appThemeDBO = await _configDataSource.getAppTheme();
    return AppThemeEntity.fromAppThemeDBO(appThemeDBO);
  }

  Future<void> setConfigAppTheme(AppThemeEntity appTheme) async {
    await _configDataSource.setConfigAppTheme(
      AppThemeDBO.fromAppThemeEntity(appTheme),
    );
  }

  Future<ConfigEntity> getConfig() async {
    final configDBO = await _configDataSource.getConfig();
    return ConfigEntity.fromConfigDBO(configDBO);
  }

  Future<ConfigDBO> getConfigDBO() async {
    final configDBO = await _configDataSource.getConfig();
    return configDBO;
  }

  Future<double> getConfigKcalAdjustment() async {
    return await _configDataSource.getKcalAdjustment();
  }

  Future<void> setConfigKcalAdjustment(double kcalAdjustment) async {
    await _configDataSource.setConfigKcalAdjustment(kcalAdjustment);
  }

  Future<void> setConfigShowActivityTracking(bool show) async {
    await _configDataSource.setConfigShowActivityTracking(show);
  }

  Future<void> setConfigShowMealMacros(bool show) async {
    await _configDataSource.setConfigShowMealMacros(show);
  }

  Future<void> setUserMacroPct(double carbs, double protein, double fat) async {
    await _configDataSource.setConfigCarbGoalPct(carbs);
    await _configDataSource.setConfigProteinGoalPct(protein);
    await _configDataSource.setConfigFatGoalPct(fat);
  }

  Future<void> setConfigGoalSettings({
    required double? kcalAdjustment,
    required double? carbGoalPct,
    required double? proteinGoalPct,
    required double? fatGoalPct,
    required Map<String, int>? mealKcalSharesPct,
    required int? dailyWaterGoalMl,
  }) async {
    await _configDataSource.setConfigGoalSettings(
      kcalAdjustment: kcalAdjustment,
      carbGoalPct: carbGoalPct,
      proteinGoalPct: proteinGoalPct,
      fatGoalPct: fatGoalPct,
      mealKcalSharesPct: mealKcalSharesPct,
      dailyWaterGoalMl: dailyWaterGoalMl,
    );
  }

  Future<String?> getSelectedLocale() async {
    return await _configDataSource.getSelectedLocale();
  }

  Future<void> setSelectedLocale(String? locale) async {
    await _configDataSource.setSelectedLocale(locale);
  }

  Future<bool> getLocaleSyncSeeded() async {
    return await _configDataSource.getLocaleSyncSeeded();
  }

  Future<void> setLocaleSyncSeeded() async {
    await _configDataSource.setLocaleSyncSeeded();
  }

  Future<void> clearLocaleSyncSeeded() async {
    await _configDataSource.clearLocaleSyncSeeded();
  }

  Future<void> setConfigShowMicronutrients(bool show) async {
    await _configDataSource.setConfigShowMicronutrients(show);
  }

  Future<void> setConfigDefaultToRawFoodUnits(bool value) async {
    await _configDataSource.setConfigDefaultToRawFoodUnits(value);
  }

  Future<void> setConfigMealKcalSharesPct(Map<String, int> shares) async {
    await _configDataSource.setConfigMealKcalSharesPct(shares);
  }

  Future<String?> getCustomMealFormMode() async {
    return await _configDataSource.getCustomMealFormMode();
  }

  Future<void> setCustomMealFormMode(String mode) async {
    await _configDataSource.setCustomMealFormMode(mode);
  }

  Future<void> setConfigNutrientPanelVisibility(
    Map<String, bool> visibility,
  ) async {
    await _configDataSource.setConfigNutrientPanelVisibility(visibility);
  }

  Future<void> setConfigDailyWaterGoalMl(int goalMl) async {
    await _configDataSource.setConfigDailyWaterGoalMl(goalMl);
  }

  Future<void> setMealSlots(List<MealSlotEntity> slots) async {
    await _configDataSource.setMealSlots(
      slots.map(MealSlotDBO.fromEntity).toList(),
    );
  }

  Future<void> setTodaySections(
    List<String> order,
    Map<String, bool> visibility,
  ) async {
    await _configDataSource.setTodaySections(order, visibility);
  }

  Future<void> setMacroGoalGrams({
    required bool useGrams,
    double? carbsG,
    double? proteinG,
    double? fatG,
  }) => _configDataSource.setMacroGoalGrams(
    useGrams: useGrams,
    carbsG: carbsG,
    proteinG: proteinG,
    fatG: fatG,
  );

  Future<void> setClipQuality(String quality) =>
      _configDataSource.setClipQuality(quality);

  Future<void> setDeleteClipsAfterDays(int? days) =>
      _configDataSource.setDeleteClipsAfterDays(days);

  Future<void> setBackUpClips(bool value) =>
      _configDataSource.setBackUpClips(value);

  Future<void> setShowFoodPhotos(bool value) async {
    await _configDataSource.setShowFoodPhotos(value);
  }

  Future<void> setIsDemoData(bool isDemoData) async {
    await _configDataSource.setIsDemoData(isDemoData);
  }

  Future<void> setConfigScannerPortraitLock(bool value) async {
    await _configDataSource.setConfigScannerPortraitLock(value);
  }

  Future<void> setConfigFoodSourceToggles(Map<String, bool> toggles) async {
    await _configDataSource.setConfigFoodSourceToggles(toggles);
  }
}
