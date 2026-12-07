import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:equatable/equatable.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/calories_profile_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';

class ConfigEntity extends Equatable {
  // #150: keys for the per-meal kcal share map. Kept as plain strings rather
  // than tied to IntakeTypeEntity so the persisted value stays stable across
  // any future enum renames.
  static const mealKeyBreakfast = 'breakfast';
  static const mealKeyLunch = 'lunch';
  static const mealKeyDinner = 'dinner';
  static const mealKeySnack = 'snack';

  /// Default share across breakfast / lunch / dinner / snack used when the
  /// user has never tuned the values themselves. Sums to 100; sensible
  /// without claiming to be medically prescriptive.
  static const Map<String, int> defaultMealKcalSharesPct = {
    mealKeyBreakfast: 30,
    mealKeyLunch: 40,
    mealKeyDinner: 20,
    mealKeySnack: 10,
  };

  final bool hasAcceptedDisclaimer;
  final bool hasAcceptedPolicy;
  final bool hasAcceptedSendAnonymousData;
  final AppThemeEntity appTheme;
  final double? userKcalAdjustment;
  final double? userCarbGoalPct;
  final double? userProteinGoalPct;
  final double? userFatGoalPct;
  final bool showActivityTracking;
  final bool showMealMacros;
  final String? selectedLocale;
  final bool showMicronutrients; // #237
  final Map<String, int> mealKcalSharesPct; // #150
  // #160 follow-up: per-nutrient show/hide overrides for the daily panel.
  // Keys are nutrient identifiers (see `DailyNutrientPanel.nutrientKeys`),
  // values are explicit user overrides. A nutrient not present in this map
  // falls back to the default, which is currently "visible" for every
  // nutrient — see [isNutrientVisible].
  final Map<String, bool> nutrientPanelVisibility;
  // #32: nullable so "I haven't picked yet" can fall back to a
  // gendered default at read time. Once the user has touched the
  // setting, their override is persisted and survives a profile edit.
  final int? dailyWaterGoalMl;
  // #165: explicit user override for the scanner's portrait lock. Null means
  // "follow the device" — the scanner falls back to locking portrait on
  // phone-sized screens and leaving rotation free on tablets. Once the user
  // taps the in-scanner toggle, their choice is stored here and sticks.
  final bool? scannerPortraitLock;
  // Per-source enable flags for the food search, keyed by backend
  // food_source code (see SPConst.foodSourceDisplayNames). A source not in
  // the map is enabled — see [isFoodSourceEnabled]. Open Food Facts is
  // always enabled and never appears here.
  final Map<String, bool> foodSourceToggles;

  /// True only when the active profile holds sample data seeded from the
  /// onboarding "try it with sample data" link, not a real user's own
  /// data — drives the Home screen's demo-mode banner. See
  /// `lib/core/utils/demo/demo_seeder.dart`.
  final bool isDemoData;

  /// #1126: default the meal-detail unit dropdown to weight/volume even
  /// when the food has a scalable serving. False = keep the pre-existing
  /// behaviour (prefer serving whenever one exists) — flipped only from
  /// Settings → Meal Detail.
  final bool defaultToRawFoodUnits;

  /// Which revision of the privacy policy the user has been shown a *notice*
  /// about. Zero for every install that predates the field, which is exactly
  /// who the notice is for.
  ///
  /// Not a record of what anyone agreed to. #874 settled that the onboarding
  /// checkbox is an acknowledgement and no legal basis rests on it, so there
  /// is nothing here to re-collect — this only answers "have they been told".
  final int policyNoticeRevisionSeen;

  /// Default daily water goal in millilitres for the home chip when the
  /// user has not picked one yet.
  ///
  /// The popular "8 × 8 oz = 2 L of plain water" target has no
  /// scientific basis — Valtin (2002, AJP-Reg) traced it to a misreading
  /// of a 1945 US Food and Nutrition Board note that explicitly said
  /// "most of this quantity is contained in prepared foods". No major
  /// guideline body recommends a single "2 L of plain water" figure
  /// today.
  ///
  /// Picking 1500 ml lands inside the NHS Eatwell Guide's "6 to 8 cups
  /// or glasses of fluid a day" (≈ 1.2–1.5 L of drinks of any kind)
  /// and is consistent with the EFSA 2010 Adequate Intake of 2.0 L/day
  /// total water for women / 2.5 L/day for men once the ~20% EFSA
  /// attributes to food moisture is subtracted. The user can adjust it
  /// from 100 to 10000 ml in Settings → Calculations whenever a
  /// different target fits their own activity level, climate, or
  /// clinical advice.
  ///
  /// Sources:
  ///   * NHS, "Water, drinks and your health" —
  ///     https://www.nhs.uk/live-well/eat-well/food-guidelines-and-food-labels/water-drinks-nutrition/
  ///   * EFSA NDA Panel, "Scientific Opinion on Dietary Reference
  ///     Values for water", EFSA Journal 2010;8(3):1459.
  ///   * Valtin H., "Drink at least eight glasses of water a day.
  ///     Really?", AJP-Reg 2002;283(5):R993–R1004.
  static const int defaultDailyWaterGoalMl = 1500;

  /// Gendered seed defaults applied when [dailyWaterGoalMl] is null —
  /// derived from EFSA 2010 total-water AI (2.0 L women / 2.5 L men)
  /// minus the ~20% food-moisture share. Non-binary users fall back to
  /// the female / male / averaged figure based on their
  /// [CaloriesProfileEntity], which is the same decoupling the TDEE
  /// calculator uses so a user only states their reference body
  /// chemistry once.
  static const int waterGoalFemaleMl = 1500;
  static const int waterGoalMaleMl = 1900;
  static const int waterGoalAveragedMl = 1700;

  /// Kilo: the sections of Today, in their default order.
  static const todaySectionIds = <String>[
    'calories',
    'training',
    'meals',
    'water',
    'nutrients',
    'weight',
    'note',
    'photos',
  ];

  /// Progress photos are off on Today by default, as in the design.
  static const todaySectionsHiddenByDefault = <String>{'photos'};

  /// Kilo: the meals of the day, in order.
  final List<MealSlotEntity> mealSlots;

  /// Kilo: Today's sections in display order, and which are shown.
  final List<String> todaySectionOrder;
  final Map<String, bool> todaySectionVisibility;

  /// Kilo: food photos on Today.
  final bool showFoodPhotos;

  /// Kilo: macro goals stated in grams instead of percent of calories.
  final bool macroGoalsInGrams;
  final double? carbsGoalG;
  final double? proteinGoalG;
  final double? fatGoalG;

  /// Kilo: workout clips. Quality is 'p480' or 'p720'; null days = never.
  final String clipQuality;
  final int? deleteClipsAfterDays;
  final bool backUpClips;

  bool isTodaySectionVisible(String id) =>
      todaySectionVisibility[id] ?? !todaySectionsHiddenByDefault.contains(id);

  MealSlotEntity slotById(String id) =>
      mealSlots.firstWhere((s) => s.id == id, orElse: () => mealSlots.first);

  const ConfigEntity(
    this.hasAcceptedDisclaimer,
    this.hasAcceptedPolicy,
    this.hasAcceptedSendAnonymousData,
    this.appTheme, {
    this.mealSlots = MealSlotEntity.defaults,
    this.todaySectionOrder = todaySectionIds,
    this.todaySectionVisibility = const <String, bool>{},
    this.showFoodPhotos = true,
    this.macroGoalsInGrams = false,
    this.carbsGoalG,
    this.proteinGoalG,
    this.fatGoalG,
    this.clipQuality = 'p480',
    this.deleteClipsAfterDays,
    this.backUpClips = false,
    this.userKcalAdjustment,
    this.userCarbGoalPct,
    this.userProteinGoalPct,
    this.userFatGoalPct,
    this.showActivityTracking = true,
    this.showMealMacros = true,
    this.selectedLocale,
    this.showMicronutrients = false,
    this.mealKcalSharesPct = defaultMealKcalSharesPct,
    this.nutrientPanelVisibility = const <String, bool>{},
    this.dailyWaterGoalMl,
    this.scannerPortraitLock,
    this.foodSourceToggles = const <String, bool>{},
    this.isDemoData = false,
    this.policyNoticeRevisionSeen = 0,
    this.defaultToRawFoodUnits = false,
  });

  /// Resolves the daily water goal for the home chip. Returns the user's
  /// stored override if one exists, otherwise the gendered seed default
  /// derived from EFSA 2010 (see [defaultDailyWaterGoalMl] for the full
  /// reasoning and citations). Non-binary users fall back to the same
  /// `CaloriesProfileEntity` they pick for TDEE — averaged sits at the
  /// midpoint of the female / male figures.
  int effectiveDailyWaterGoalMl(
    UserGenderEntity gender, {
    CaloriesProfileEntity? caloriesProfile,
  }) {
    final stored = dailyWaterGoalMl;
    if (stored != null) return stored;
    return seedWaterGoalForGender(gender, caloriesProfile: caloriesProfile);
  }

  /// Gendered seed used when no override is stored. Public so the goal
  /// dialog can show "reset to the gender-appropriate default" without
  /// having to recompute the rules itself.
  static int seedWaterGoalForGender(
    UserGenderEntity gender, {
    CaloriesProfileEntity? caloriesProfile,
  }) {
    switch (gender) {
      case UserGenderEntity.male:
        return waterGoalMaleMl;
      case UserGenderEntity.female:
        return waterGoalFemaleMl;
      case UserGenderEntity.nonBinary:
        switch (caloriesProfile ?? CaloriesProfileEntity.averaged) {
          case CaloriesProfileEntity.testosteroneTypical:
            return waterGoalMaleMl;
          case CaloriesProfileEntity.estrogenTypical:
            return waterGoalFemaleMl;
          case CaloriesProfileEntity.averaged:
            return waterGoalAveragedMl;
        }
    }
  }

  /// Whether a particular nutrient on the daily panel should be rendered.
  /// All nutrients default to visible; the user can hide individual ones
  /// from Settings → Nutrients.
  bool isNutrientVisible(String key) => nutrientPanelVisibility[key] ?? true;

  /// Whether a backend food source should contribute to search results.
  /// Sources default to enabled; the user can disable individual ones from
  /// Settings → Food databases. Open Food Facts is not covered by this map
  /// and is always enabled.
  bool isFoodSourceEnabled(String sourceCode) =>
      foodSourceToggles[sourceCode] ?? true;

  /// Kilo: the day always starts at midnight. The data layer still takes a
  /// day boundary as parameters, so these stay as constants: always 0.
  int get dayStartOffsetHours => 0;
  int get dayStartOffsetMinutes => 0;
  int get dayStartOffsetTotalMinutes => 0;

  factory ConfigEntity.fromConfigDBO(ConfigDBO dbo) => ConfigEntity(
    dbo.hasAcceptedDisclaimer,
    dbo.hasAcceptedPolicy,
    dbo.hasAcceptedSendAnonymousData,
    AppThemeEntity.fromAppThemeDBO(dbo.selectedAppTheme),
    mealSlots: dbo.mealSlots == null || dbo.mealSlots!.isEmpty
        ? MealSlotEntity.defaults
        : (dbo.mealSlots!.map(MealSlotEntity.fromDBO).toList()
            ..sort((a, b) => a.order.compareTo(b.order))),
    todaySectionOrder: _normaliseTodayOrder(dbo.todaySectionOrder),
    todaySectionVisibility: dbo.todaySectionVisibility != null
        ? Map<String, bool>.from(dbo.todaySectionVisibility!)
        : const <String, bool>{},
    showFoodPhotos: dbo.showFoodPhotos ?? true,
    macroGoalsInGrams: dbo.macroGoalMode == 'grams',
    carbsGoalG: dbo.carbsGoalG,
    proteinGoalG: dbo.proteinGoalG,
    fatGoalG: dbo.fatGoalG,
    clipQuality: dbo.clipQuality == 'p720' ? 'p720' : 'p480',
    deleteClipsAfterDays: dbo.deleteClipsAfterDays,
    backUpClips: dbo.backUpClips ?? false,
    userKcalAdjustment: dbo.userKcalAdjustment,
    userCarbGoalPct: dbo.userCarbGoalPct,
    userProteinGoalPct: dbo.userProteinGoalPct,
    userFatGoalPct: dbo.userFatGoalPct,
    showActivityTracking: dbo.showActivityTracking ?? true,
    showMealMacros: dbo.showMealMacros ?? true,
    selectedLocale: dbo.selectedLocale,
    showMicronutrients: dbo.showMicronutrients ?? false,
    mealKcalSharesPct:
        _sanitiseShares(dbo.mealKcalSharesPct) ?? defaultMealKcalSharesPct,
    nutrientPanelVisibility:
        dbo.nutrientPanelVisibility ?? const <String, bool>{},
    dailyWaterGoalMl: _normaliseWaterGoal(dbo.dailyWaterGoalMl),
    scannerPortraitLock: dbo.scannerPortraitLock,
    foodSourceToggles: dbo.foodSourceToggles != null
        ? Map<String, bool>.from(dbo.foodSourceToggles!)
        : const <String, bool>{},
    isDemoData: dbo.isDemoData ?? false,
    policyNoticeRevisionSeen: dbo.policyNoticeRevisionSeen ?? 0,
    defaultToRawFoodUnits: dbo.defaultToRawFoodUnits ?? false,
  );

  /// Returns the recommended kcal target for [mealKey] given a daily goal.
  double targetKcalForMeal(String mealKey, double dailyKcalGoal) {
    final pct = mealKcalSharesPct[mealKey] ?? 0;
    return (dailyKcalGoal * pct) / 100;
  }

  /// Drops any keys outside the known set and only returns a map if all four
  /// expected meals are present. Defensive in case the stored map was written
  /// by an older or partially-broken build.
  static Map<String, int>? _sanitiseShares(Map<String, int>? raw) {
    if (raw == null) return null;
    final keys = [mealKeyBreakfast, mealKeyLunch, mealKeyDinner, mealKeySnack];
    if (!keys.every(raw.containsKey)) return null;
    return {for (final k in keys) k: raw[k] ?? 0};
  }

  // Defensive clamp on the persisted water goal. null means "no
  // override stored" — caller falls back to the gendered seed in
  // [seedWaterGoalForGender]. A non-null value outside 100–10000 ml is
  // treated as corrupt and dropped to null so the seed kicks in.
  static int? _normaliseWaterGoal(int? raw) {
    if (raw == null) return null;
    if (raw < 100 || raw > 10000) return null;
    return raw;
  }

  /// Keeps a stored order but adds sections it does not know yet (at
  /// the end) and drops ids that no longer exist.
  static List<String> _normaliseTodayOrder(List<String>? stored) {
    if (stored == null || stored.isEmpty) return todaySectionIds;
    final known = stored.where(todaySectionIds.contains).toList();
    for (final id in todaySectionIds) {
      if (!known.contains(id)) known.add(id);
    }
    return known;
  }

  @override
  List<Object?> get props => [
    mealSlots,
    todaySectionOrder,
    todaySectionVisibility,
    showFoodPhotos,
    macroGoalsInGrams,
    carbsGoalG,
    proteinGoalG,
    fatGoalG,
    clipQuality,
    deleteClipsAfterDays,
    backUpClips,
    hasAcceptedDisclaimer,
    hasAcceptedPolicy,
    hasAcceptedSendAnonymousData,
    userKcalAdjustment,
    userCarbGoalPct,
    userProteinGoalPct,
    userFatGoalPct,
    showActivityTracking,
    showMealMacros,
    selectedLocale,
    showMicronutrients,
    mealKcalSharesPct,
    nutrientPanelVisibility,
    dailyWaterGoalMl,
    scannerPortraitLock,
    foodSourceToggles,
    isDemoData,
    policyNoticeRevisionSeen,
    defaultToRawFoodUnits,
  ];
}
