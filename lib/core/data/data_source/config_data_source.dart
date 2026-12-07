import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:opennutritracker/core/data/dbo/meal_slot_dbo.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/dbo/app_theme_dbo.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';

/// Reads and writes the app config, which is split across two boxes:
///
/// - the **shared** [HiveDBProvider.appConfigBox] holds everything that is
///   a device-wide preference (theme, language,
///   legal acceptances, and the
///   various view toggles), so it stays consistent whichever profile is
///   active;
/// - the **per-profile** [HiveDBProvider.configBox] holds the personal
///   nutrition goals (kcal adjustment, macro split, per-meal kcal shares and
///   the daily water goal), which differ from one profile to the next.
///   The boundary the profile's tracked-day rows are keyed by is here for
///   the same reason: the rows are per-profile too.
///
/// Reads merge the two — shared fields from the app box, personal fields
/// from the active profile's box. Writes store a detached copy of the merged
/// config into both boxes; because reads always source each field from its
/// authoritative box, the redundant copy in the other box is simply ignored,
/// so the two never disagree on a field that matters.
class ConfigDataSource {
  static const _configKey = "ConfigKey";

  final _log = Logger('ConfigDataSource');
  final HiveDBProvider _db;

  ConfigDataSource(this._db);

  Box<ConfigDBO> get _appBox => _db.appConfigBox;
  Box<ConfigDBO> get _profileBox => _db.configBox;

  /// Builds a detached config from the shared app box with the personal
  /// fields overlaid from the active profile's box. Detached (via JSON) so
  /// callers can't accidentally mutate a stored instance.
  ///
  /// Personal fields come exclusively from the active profile's box — if
  /// that box is absent (fresh profile or after a reset) they are cleared
  /// so stale values don't leak from the app box.
  ConfigDBO _readMerged() {
    final app = _appBox.get(_configKey);
    final profile = _profileBox.get(_configKey);
    final merged = app != null
        ? ConfigDBO.fromJson(app.toJson())
        : ConfigDBO.empty();
    if (profile != null) {
      merged.userKcalAdjustment = profile.userKcalAdjustment;
      merged.userCarbGoalPct = profile.userCarbGoalPct;
      merged.userProteinGoalPct = profile.userProteinGoalPct;
      merged.userFatGoalPct = profile.userFatGoalPct;
      merged.mealKcalSharesPct = profile.mealKcalSharesPct;
      merged.dailyWaterGoalMl = profile.dailyWaterGoalMl;
      merged.trackedDaysOffsetMinutes = profile.trackedDaysOffsetMinutes;
    } else {
      // Explicitly clear personal fields so they don't leak from the
      // app box after a profile reset.
      merged.userKcalAdjustment = null;
      merged.userCarbGoalPct = null;
      merged.userProteinGoalPct = null;
      merged.userFatGoalPct = null;
      merged.mealKcalSharesPct = null;
      merged.dailyWaterGoalMl = null;
      merged.trackedDaysOffsetMinutes = null;
    }
    return merged;
  }

  /// Persists [config] to both boxes. Each box gets its own detached copy so
  /// the same `HiveObject` instance is never shared between boxes.
  ///
  /// Both puts are started before either is awaited, deliberately.
  ///
  /// [_profileBox] resolves through [HiveDBProvider], which swaps the
  /// per-profile box in place when the user switches profiles. Awaiting the
  /// app-box put before resolving the profile box would leave a window for a
  /// switch to land between them, writing the two halves of one config into
  /// two different profiles (#944). Resolving and starting both in the same
  /// synchronous step closes it.
  Future<void> _writeBoth(ConfigDBO config) async {
    final app = _appBox.put(_configKey, ConfigDBO.fromJson(config.toJson()));
    final profile = _profileBox.put(
      _configKey,
      ConfigDBO.fromJson(config.toJson()),
    );
    await Future.wait([app, profile]);
  }

  Future<bool> configInitialized() async =>
      _appBox.containsKey(_configKey) && _profileBox.containsKey(_configKey);

  Future<void> initializeConfig() async {
    if (!_appBox.containsKey(_configKey)) {
      await _appBox.put(_configKey, ConfigDBO.empty());
    }
    if (!_profileBox.containsKey(_configKey)) {
      await _profileBox.put(_configKey, ConfigDBO.empty());
    }
  }

  /// One-time upgrade path: an existing single-user install keeps all its
  /// settings in what is now the default profile's ConfigBox. On first launch
  /// after the split, seed the shared app box from it so the user's theme,
  /// language, units and so on carry across untouched.
  Future<void> migrateAppConfigFromProfile() async {
    if (_appBox.containsKey(_configKey)) return;
    final profile = _profileBox.get(_configKey);
    if (profile != null) {
      await _appBox.put(_configKey, ConfigDBO.fromJson(profile.toJson()));
    }
  }

  Future<void> addConfig(ConfigDBO configDBO) async {
    _log.fine('Adding new config item to db');
    await _writeBoth(configDBO);
  }

  Future<void> _update(void Function(ConfigDBO config) mutate) async {
    final config = _readMerged();
    mutate(config);
    await _writeBoth(config);
  }

  Future<void> setConfigDisclaimer(bool hasAcceptedDisclaimer) async {
    await _update((c) => c.hasAcceptedDisclaimer = hasAcceptedDisclaimer);
  }

  Future<void> setConfigAcceptedPolicy(bool hasAcceptedPolicy) async {
    await _update((c) => c.hasAcceptedPolicy = hasAcceptedPolicy);
  }

  /// Records that the user has been shown the policy-change notice for
  /// [revision]. Device-wide: it is not in [_readMerged]'s personal-field
  /// overlay, so it is read from the shared app box and a second profile is
  /// not notified again.
  Future<void> setConfigPolicyNoticeRevisionSeen(int revision) async {
    await _update((c) => c.policyNoticeRevisionSeen = revision);
  }

  Future<AppThemeDBO> getAppTheme() async => _readMerged().selectedAppTheme;

  Future<void> setConfigAppTheme(AppThemeDBO appTheme) async {
    await _update((c) => c.selectedAppTheme = appTheme);
  }

  Future<double> getKcalAdjustment() async =>
      _readMerged().userKcalAdjustment ?? 0;

  Future<void> setConfigKcalAdjustment(double kcalAdjustment) async {
    await _update((c) => c.userKcalAdjustment = kcalAdjustment);
  }

  Future<void> setConfigCarbGoalPct(double carbGoalPct) async {
    await _update((c) => c.userCarbGoalPct = carbGoalPct);
  }

  Future<void> setConfigProteinGoalPct(double proteinGoalPct) async {
    await _update((c) => c.userProteinGoalPct = proteinGoalPct);
  }

  Future<void> setConfigFatGoalPct(double fatGoalPct) async {
    await _update((c) => c.userFatGoalPct = fatGoalPct);
  }

  Future<void> setConfigShowActivityTracking(bool show) async {
    await _update((c) => c.showActivityTracking = show);
  }

  Future<void> setConfigShowMealMacros(bool show) async {
    await _update((c) => c.showMealMacros = show);
  }

  Future<String?> getSelectedLocale() async {
    final raw = _readMerged().selectedLocale;
    // Backward-compat: the project used to ship Czech as 'cz' (non-standard).
    // It was renamed to the BCP-47 code 'cs' so iOS surfaces it correctly in
    // its system language picker. Migrate any stored 'cz' value silently so
    // existing users keep their language preference across the rename.
    if (raw == 'cz') return 'cs';
    return raw;
  }

  Future<void> setSelectedLocale(String? locale) async {
    await _update((c) => c.selectedLocale = locale);
  }

  Future<bool> getLocaleSyncSeeded() async {
    return _readMerged().localeSyncSeeded ?? false;
  }

  Future<void> setLocaleSyncSeeded() async {
    await _update((c) => c.localeSyncSeeded = true);
  }

  Future<void> clearLocaleSyncSeeded() async {
    await _update((c) => c.localeSyncSeeded = null);
  }

  Future<void> setConfigShowMicronutrients(bool show) async {
    await _update((c) => c.showMicronutrients = show);
  }

  Future<void> setConfigDefaultToRawFoodUnits(bool value) async {
    await _update((c) => c.defaultToRawFoodUnits = value);
  }

  Future<void> setConfigMealKcalSharesPct(Map<String, int> shares) async {
    // Copy into a fresh map so Hive sees a distinct object reference on save.
    await _update((c) => c.mealKcalSharesPct = Map<String, int>.from(shares));
  }

  Future<String?> getCustomMealFormMode() async =>
      _readMerged().customMealFormMode;

  Future<void> setCustomMealFormMode(String mode) async {
    await _update((c) => c.customMealFormMode = mode);
  }

  Future<void> setConfigNutrientPanelVisibility(
    Map<String, bool> visibility,
  ) async {
    // Persist a defensive copy — a caller-owned map mutating later would
    // otherwise silently change the saved value.
    await _update(
      (c) => c.nutrientPanelVisibility = Map<String, bool>.from(visibility),
    );
  }

  /// Sets both halves of the day boundary in one write.
  ///
  /// Records the day boundary the active profile's tracked-day rows are
  /// now keyed by (#1317). See [ConfigDBO.trackedDaysOffsetMinutes].
  ///
  /// In the box before the returned future is first awaited, like the
  /// boundary itself, so the rows and this record change in one step.
  Future<void> setConfigTrackedDaysOffsetMinutes(int minutes) async {
    await _update((c) => c.trackedDaysOffsetMinutes = minutes);
  }

  Future<void> setConfigDailyWaterGoalMl(int goalMl) async {
    await _update((c) => c.dailyWaterGoalMl = goalMl);
  }

  /// Replaces every per-profile goal at once, as a restore from a backup
  /// does (#1363). One write, so the goals cannot end up half restored. A
  /// null clears that override and the app falls back to its default.
  Future<void> setConfigGoalSettings({
    required double? kcalAdjustment,
    required double? carbGoalPct,
    required double? proteinGoalPct,
    required double? fatGoalPct,
    required Map<String, int>? mealKcalSharesPct,
    required int? dailyWaterGoalMl,
  }) async {
    await _update((c) {
      c.userKcalAdjustment = kcalAdjustment;
      c.userCarbGoalPct = carbGoalPct;
      c.userProteinGoalPct = proteinGoalPct;
      c.userFatGoalPct = fatGoalPct;
      c.mealKcalSharesPct = mealKcalSharesPct == null
          ? null
          : Map<String, int>.from(mealKcalSharesPct);
      c.dailyWaterGoalMl = dailyWaterGoalMl;
    });
  }

  Future<void> setMealSlots(List<MealSlotDBO> slots) async {
    await _update((c) => c.mealSlots = slots);
  }

  Future<void> setTodaySections(
    List<String> order,
    Map<String, bool> visibility,
  ) async {
    await _update((c) {
      c.todaySectionOrder = order;
      c.todaySectionVisibility = visibility;
    });
  }

  Future<void> setMacroGoalGrams({
    required bool useGrams,
    double? carbsG,
    double? proteinG,
    double? fatG,
  }) async {
    await _update((c) {
      c.macroGoalMode = useGrams ? 'grams' : 'percent';
      if (carbsG != null) c.carbsGoalG = carbsG;
      if (proteinG != null) c.proteinGoalG = proteinG;
      if (fatG != null) c.fatGoalG = fatG;
    });
  }

  Future<void> setClipQuality(String quality) async {
    await _update((c) => c.clipQuality = quality);
  }

  /// Null means never.
  Future<void> setDeleteClipsAfterDays(int? days) async {
    await _update((c) => c.deleteClipsAfterDays = days);
  }

  Future<void> setBackUpClips(bool value) async {
    await _update((c) => c.backUpClips = value);
  }

  Future<void> setShowFoodPhotos(bool value) async {
    await _update((c) => c.showFoodPhotos = value);
  }

  Future<void> setIsDemoData(bool isDemoData) async {
    await _update((c) => c.isDemoData = isDemoData);
  }

  Future<void> setConfigScannerPortraitLock(bool value) async {
    await _update((c) => c.scannerPortraitLock = value);
  }

  /// Per-source enable flags for the food search, keyed by backend
  /// food_source code. Null means the user never touched the setting —
  /// every source is enabled. Returned as a defensive copy.
  Future<Map<String, bool>?> getFoodSourceToggles() async {
    final stored = _readMerged().foodSourceToggles;
    if (stored == null) return null;
    return Map<String, bool>.from(stored);
  }

  Future<void> setConfigFoodSourceToggles(Map<String, bool> toggles) async {
    // Copy into a fresh map so Hive sees a distinct object reference on save.
    await _update((c) => c.foodSourceToggles = Map<String, bool>.from(toggles));
  }

  /// Records that the imported workout behind [externalId], which started at
  /// [startedAt], was deleted — so the importer stops re-creating it.
  ///
  /// Drops tombstones for workouts that started before [cutoff].
  ///
  /// The dated tombstones, with any undated legacy ids folded in.
  ///
  /// Before #768 a tombstone was an id with no date, so there is nothing to
  /// compare a legacy entry against. It is dated *now* instead, which keeps it
  /// for one more full window and then lets it drain — erring toward keeping a
  /// deletion honoured, which is the direction that cannot annoy anyone.
  ///
  Future<ConfigDBO> getConfig() async => _readMerged();

  /// [getConfig] without the yield, for a caller that has to read the
  /// config and write what depends on it before any other code runs
  /// (#1317).
  ConfigDBO getConfigNow() => _readMerged();
}
