import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';

class AddConfigUsecase {
  final ConfigRepository _configRepository;

  AddConfigUsecase(this._configRepository);

  Future<void> addConfig(ConfigEntity configEntity) async {
    await _configRepository.updateConfig(configEntity);
  }

  Future<void> setConfigDisclaimer(bool hasAcceptedDisclaimer) async {
    await _configRepository.setConfigDisclaimer(hasAcceptedDisclaimer);
  }

  Future<void> setConfigHasAcceptedPolicy(bool hasAcceptedPolicy) async {
    await _configRepository.setConfigHasAcceptedPolicy(hasAcceptedPolicy);
  }

  Future<void> setConfigPolicyNoticeRevisionSeen(int revision) async {
    await _configRepository.setConfigPolicyNoticeRevisionSeen(revision);
  }

  Future<void> setConfigAppTheme(AppThemeEntity appTheme) async {
    await _configRepository.setConfigAppTheme(appTheme);
  }

  Future<void> setConfigKcalAdjustment(double kcalAdjustment) async {
    await _configRepository.setConfigKcalAdjustment(kcalAdjustment);
  }

  Future<void> setConfigMacroGoalPct(
    double carbGoalPct,
    double proteinGoalPct,
    double fatPctGoal,
  ) async {
    await _configRepository.setUserMacroPct(
      carbGoalPct,
      proteinGoalPct,
      fatPctGoal,
    );
  }

  Future<void> setConfigShowActivityTracking(bool show) async {
    await _configRepository.setConfigShowActivityTracking(show);
  }

  Future<void> setConfigShowMealMacros(bool show) async {
    await _configRepository.setConfigShowMealMacros(show);
  }

  Future<void> setSelectedLocale(String? locale) async {
    await _configRepository.setSelectedLocale(locale);
  }

  Future<void> setConfigShowMicronutrients(bool show) async {
    await _configRepository.setConfigShowMicronutrients(show);
  }

  Future<void> setConfigDefaultToRawFoodUnits(bool value) async {
    await _configRepository.setConfigDefaultToRawFoodUnits(value);
  }

  Future<void> setConfigMealKcalSharesPct(Map<String, int> shares) async {
    await _configRepository.setConfigMealKcalSharesPct(shares);
  }

  Future<void> setConfigNutrientPanelVisibility(
    Map<String, bool> visibility,
  ) async {
    await _configRepository.setConfigNutrientPanelVisibility(visibility);
  }

  Future<void> setConfigDailyWaterGoalMl(int goalMl) async {
    await _configRepository.setConfigDailyWaterGoalMl(goalMl);
  }

  Future<void> setMealSlots(List<MealSlotEntity> slots) async {
    await _configRepository.setMealSlots(slots);
  }

  Future<void> setTodaySections(
    List<String> order,
    Map<String, bool> visibility,
  ) async {
    await _configRepository.setTodaySections(order, visibility);
  }

  /// Kilo: macro goals in grams (or back to percent).
  Future<void> setMacroGoalGrams({
    required bool useGrams,
    double? carbsG,
    double? proteinG,
    double? fatG,
  }) => _configRepository.setMacroGoalGrams(
    useGrams: useGrams,
    carbsG: carbsG,
    proteinG: proteinG,
    fatG: fatG,
  );

  /// Kilo: workout clip settings.
  Future<void> setClipQuality(String quality) =>
      _configRepository.setClipQuality(quality);

  Future<void> setDeleteClipsAfterDays(int? days) =>
      _configRepository.setDeleteClipsAfterDays(days);

  Future<void> setBackUpClips(bool value) =>
      _configRepository.setBackUpClips(value);

  Future<void> setShowFoodPhotos(bool value) async {
    await _configRepository.setShowFoodPhotos(value);
  }

  Future<void> setConfigFoodSourceToggles(Map<String, bool> toggles) async {
    await _configRepository.setConfigFoodSourceToggles(toggles);
  }

  Future<void> setConfigIsDemoData(bool isDemoData) async {
    await _configRepository.setIsDemoData(isDemoData);
  }
}
