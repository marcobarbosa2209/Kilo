part of 'settings_bloc.dart';

abstract class SettingsState extends Equatable {
  const SettingsState();
}

class SettingsInitial extends SettingsState {
  @override
  List<Object> get props => [];
}

class SettingsLoadingState extends SettingsState {
  @override
  List<Object?> get props => [];
}

class SettingsLoadedState extends SettingsState {
  final String versionNumber;
  final AppThemeEntity appTheme;
  final bool showActivityTracking;
  final bool showMealMacros;
  final String? selectedLocale;
  final int offCacheCount;
  final int offCacheSizeBytes;
  final bool showMicronutrients; // #237

  /// True while the active profile holds Try Demo / dev sample data.
  final bool isDemoData;

  /// #1126: whether the meal-detail unit dropdown defaults to weight/volume
  /// even when the food has a scalable serving. False = pre-existing
  /// behaviour.
  final bool defaultToRawFoodUnits;

  const SettingsLoadedState(
    this.versionNumber,
    this.appTheme, {
    this.showActivityTracking = true,
    this.showMealMacros = true,
    this.selectedLocale,
    this.offCacheCount = 0,
    this.offCacheSizeBytes = 0,
    this.showMicronutrients = false,
    this.isDemoData = false,
    this.defaultToRawFoodUnits = false,
  });

  @override
  List<Object?> get props => [
    versionNumber,
    appTheme,
    showActivityTracking,
    showMealMacros,
    selectedLocale,
    offCacheCount,
    offCacheSizeBytes,
    showMicronutrients,
    isDemoData,
    defaultToRawFoodUnits,
  ];
}
