import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:opennutritracker/core/data/dbo/meal_slot_dbo.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:opennutritracker/core/data/dbo/app_theme_dbo.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';

part 'config_dbo.g.dart';

@HiveType(typeId: 13)
@JsonSerializable() // Used for exporting to JSON
class ConfigDBO extends HiveObject {
  @HiveField(0)
  bool hasAcceptedDisclaimer;
  @HiveField(1)
  bool hasAcceptedPolicy;
  // Kilo: unused (no crash reporting, no consent screen). Kept so stored
  // configs stay readable.
  @HiveField(2)
  bool hasAcceptedSendAnonymousData;
  @HiveField(3)
  AppThemeDBO selectedAppTheme;
  // Kilo: unused, kcal/metric only.
  @HiveField(4)
  bool? usesImperialUnits;
  @HiveField(5)
  double? userKcalAdjustment;
  @HiveField(6)
  double? userCarbGoalPct;
  @HiveField(7)
  double? userProteinGoalPct;
  @HiveField(8)
  double? userFatGoalPct;
  @HiveField(9)
  bool? showActivityTracking;
  // Kilo: fields 10, 11 and 12 (daily reminder switch, hour, minute) were
  // retired with the reminders, do not reuse.
  @HiveField(13)
  String? selectedLocale;
  @HiveField(14)
  bool? showMealMacros;
  @HiveField(15)
  bool? showMicronutrients; // #237: null means default (false)
  // Kilo: unused, kcal/metric only.
  @HiveField(16)
  bool? usesKilojoules;
  // #150: per-meal kcal share, percent values keyed by meal type
  // ("breakfast" / "lunch" / "dinner" / "snack"). Null means use defaults.
  @HiveField(17)
  Map<String, int>? mealKcalSharesPct;
  @HiveField(18)
  String? customMealFormMode; // #232: 'simple' or 'advanced'; null means default (simple)
  // Kilo: unused, the day always starts at midnight.
  @HiveField(19)
  int? dayStartOffsetHours;
  // #160 follow-up: per-nutrient show/hide map for the daily nutrient panel.
  // Keys are nutrient identifiers from [DailyNutrientPanel]; values are
  // explicit user overrides. A nutrient not present in the map (or a null
  // map altogether) means "use the default visibility", which is currently
  // visible for every nutrient — see [ConfigEntity.isNutrientVisible].
  @HiveField(22)
  Map<String, bool>? nutrientPanelVisibility;

  // Kilo: unused, the diary has no sort preference.
  @HiveField(21)
  Map<String, int>? diarySortPreferences;
  // Kilo: unused, the day always starts at midnight.
  @HiveField(23)
  int? dayStartOffsetMinutes;
  // #32: configurable daily water goal in millilitres. Null means use the
  // default (2000 ml), so existing configs without a stored value keep
  // working without a migration.
  @HiveField(24)
  int? dailyWaterGoalMl;
  // Kilo: fields 20 (Material You) and 26 (accent colour) were removed with
  // the accent picker; their indices must not be reused.
  // Kilo: field 25 (fasting warning acknowledged) was retired with fasting,
  // do not reuse.
  // #165: whether the barcode scanner forces portrait. Null means the user
  // has not made a deliberate choice, which the scanner treats as "follow the
  // device" — locked on phone-sized screens (so the camera preview can't tip
  // sideways) and free on tablets (so a landscape tablet isn't forced upright).
  @HiveField(27)
  bool? scannerPortraitLock;
  // Three independent unit preferences that together replace the original
  // single `usesImperialUnits` switch. Each is nullable so existing installs
  // fall back to the legacy flag (see `ConfigEntity.fromConfigDBO`) and keep
  // their current behaviour without a migration. `usesImperialUnits` is kept
  // around as that fallback and as a coherent value for an older build.
  // Kilo: 28, 29 and 30 are unused, kcal/metric only.
  @HiveField(28)
  bool? usesImperialFoodUnits;
  @HiveField(29)
  bool? usesImperialHeightUnits;
  // Body weight is a three-way choice (kg / lb / st), persisted as the
  // BodyWeightUnit enum index. Null means "derive from usesImperialUnits".
  @HiveField(30)
  int? bodyWeightUnitIndex;
  // Food-source selection for the search screens. Keys are backend
  // food_source codes (see SPConst.foodSourceDisplayNames); a source absent
  // from the map — or a null map altogether — is enabled, so newly added
  // sources default to on and existing installs need no migration. Open
  // Food Facts is always enabled and deliberately has no entry here.
  @HiveField(31)
  Map<String, bool>? foodSourceToggles;
  // Set true only by the demo-data seeder (see
  // `lib/core/utils/demo/demo_seeder.dart`) when the active profile holds
  // sample data seeded from the onboarding "try it with sample data" link,
  // rather than a real user's own data. Null/false means real data — the
  // Home screen's demo-mode banner only ever appears when this is true.
  // `DeleteAllUserDataUsecase.deleteAll()` clears the whole config box, so
  // leaving demo mode clears this for free.
  @HiveField(32)
  bool? isDemoData;
  // Kilo: fields 33, 34, 35, 36 and 38 (Health Connect / Apple Health import
  // settings and deleted-workout tombstones) were retired with the health
  // import, do not reuse.
  // Which revision of the privacy policy the user has been *shown a notice
  // about* — not which one they accepted, which `hasAcceptedPolicy` cannot
  // answer because it is an unversioned bool (#887).
  //
  // Device-wide rather than per-profile: the policy describes what the app
  // does, not what one profile does, so it is deliberately absent from the
  // personal-field overlay in `ConfigDataSource._readMerged` and therefore
  // read from the shared app box. A second profile does not get the notice
  // again.
  //
  // Null means "no notice has ever been shown", which is every install that
  // existed before the field did — exactly the users the notice is for.
  @HiveField(37)
  int? policyNoticeRevisionSeen;
  // #1126: default the meal-detail unit dropdown to weight/volume even when
  // the food has a scalable serving. Null means "user has never picked",
  // which reads as false — the app keeps preferring servings until the
  // user opts out, matching every install that predates the field.
  @HiveField(39)
  bool? defaultToRawFoodUnits;
  // #1317: the day boundary, in minutes, this profile's tracked-day rows
  // are keyed by. Per-profile: the boundary is app-wide, but only the
  // active profile's rows move with it, so a profile that was inactive
  // when it changed still has its rows keyed by the old one. Activation
  // moves them from here and records the boundary they are keyed by now.
  // Null means no build since #1317 has touched the rows, which is every
  // profile that predates the field. Those builds keyed a row by the
  // wall-clock date of whatever logged it, so null reads as 0 (the
  // workout import aside; see `ensureTrackedDaysMatchEntries`).
  @HiveField(40)
  int? trackedDaysOffsetMinutes;
  // Set by [reconcileAppLocale] once the OS has been *seen* holding a per-app
  // language override — a value read from Android's picker, or the saved
  // language read back right after the migration push. Never set by the push
  // attempt alone: on platforms with no per-app override the push no-ops on
  // every launch and this stays null, so null means "the OS has not been
  // observed with an override yet", not "the push has not happened". Without
  // it, an override the user cleared in the OS picker is indistinguishable
  // from one that was never seeded, and gets silently pushed back on the next
  // launch. Reset to null when that clear is acted on, so a language picked
  // in the app afterwards whose push silently failed is retried rather than
  // read as a second clear. Device-wide, like selectedLocale: it is a fact
  // about the device.
  @HiveField(41)
  bool? localeSyncSeeded;
  // Kilo: field 42 (hasLeftTip) was retired with the tip jar, do not reuse.

  // Kilo: the meals of the day (renamable, up to six, reorderable).
  @HiveField(43)
  List<MealSlotDBO>? mealSlots;
  // Kilo: which sections Today shows, in order ("calories", "training",
  // "meals", "water", "nutrients", "weight", "note", "photos").
  @HiveField(44)
  List<String>? todaySectionOrder;
  @HiveField(45)
  Map<String, bool>? todaySectionVisibility;
  // Kilo: the "Food photos" switch in Customise Today.
  @HiveField(46)
  bool? showFoodPhotos;
  // Kilo: macro goals in grams (new) or percent (ONT). Null = percent.
  @HiveField(47)
  String? macroGoalMode;
  @HiveField(48)
  double? carbsGoalG;
  @HiveField(49)
  double? proteinGoalG;
  @HiveField(50)
  double? fatGoalG;
  // Kilo: workout clips. Quality 'p480' or 'p720' (null = p480); delete
  // after N days (null = never); back up clips to the account (needs sync).
  @HiveField(51)
  String? clipQuality;
  @HiveField(52)
  int? deleteClipsAfterDays;
  @HiveField(53)
  bool? backUpClips;

  ConfigDBO(
    this.hasAcceptedDisclaimer,
    this.hasAcceptedPolicy,
    this.hasAcceptedSendAnonymousData,
    this.selectedAppTheme, {
    this.usesImperialUnits = false,
    this.userKcalAdjustment,
    this.showActivityTracking,
    this.showMealMacros,
    this.selectedLocale,
    this.showMicronutrients,
    this.usesKilojoules,
    this.mealKcalSharesPct,
    this.customMealFormMode,
    this.dayStartOffsetHours,
    this.diarySortPreferences,
    this.nutrientPanelVisibility,
    this.dayStartOffsetMinutes,
    this.dailyWaterGoalMl,
    this.scannerPortraitLock,
    this.usesImperialFoodUnits,
    this.usesImperialHeightUnits,
    this.bodyWeightUnitIndex,
    this.mealSlots,
    this.todaySectionOrder,
    this.todaySectionVisibility,
    this.showFoodPhotos,
    this.macroGoalMode,
    this.carbsGoalG,
    this.proteinGoalG,
    this.fatGoalG,
    this.clipQuality,
    this.deleteClipsAfterDays,
    this.backUpClips,
    this.foodSourceToggles,
    this.isDemoData,
    this.policyNoticeRevisionSeen,
    this.defaultToRawFoodUnits,
    this.trackedDaysOffsetMinutes,
    this.localeSyncSeeded,
  });

  factory ConfigDBO.empty() =>
      ConfigDBO(false, false, false, AppThemeDBO.system);

  factory ConfigDBO.fromConfigEntity(ConfigEntity entity) => ConfigDBO(
    entity.hasAcceptedDisclaimer,
    entity.hasAcceptedPolicy,
    entity.hasAcceptedSendAnonymousData,
    AppThemeDBO.fromAppThemeEntity(entity.appTheme),
  );

  factory ConfigDBO.fromJson(Map<String, dynamic> json) =>
      _$ConfigDBOFromJson(json);

  Map<String, dynamic> toJson() => _$ConfigDBOToJson(this);
}
