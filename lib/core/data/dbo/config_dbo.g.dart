// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'config_dbo.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class ConfigDBOAdapter extends TypeAdapter<ConfigDBO> {
  @override
  final typeId = 13;

  @override
  ConfigDBO read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ConfigDBO(
        fields[0] as bool,
        fields[1] as bool,
        fields[2] as bool,
        fields[3] as AppThemeDBO,
        usesImperialUnits: fields[4] == null ? false : fields[4] as bool?,
        userKcalAdjustment: (fields[5] as num?)?.toDouble(),
        showActivityTracking: fields[9] as bool?,
        showMealMacros: fields[14] as bool?,
        selectedLocale: fields[13] as String?,
        showMicronutrients: fields[15] as bool?,
        usesKilojoules: fields[16] as bool?,
        mealKcalSharesPct: (fields[17] as Map?)?.cast<String, int>(),
        customMealFormMode: fields[18] as String?,
        dayStartOffsetHours: (fields[19] as num?)?.toInt(),
        diarySortPreferences: (fields[21] as Map?)?.cast<String, int>(),
        nutrientPanelVisibility: (fields[22] as Map?)?.cast<String, bool>(),
        dayStartOffsetMinutes: (fields[23] as num?)?.toInt(),
        dailyWaterGoalMl: (fields[24] as num?)?.toInt(),
        scannerPortraitLock: fields[27] as bool?,
        usesImperialFoodUnits: fields[28] as bool?,
        usesImperialHeightUnits: fields[29] as bool?,
        bodyWeightUnitIndex: (fields[30] as num?)?.toInt(),
        mealSlots: (fields[43] as List?)?.cast<MealSlotDBO>(),
        todaySectionOrder: (fields[44] as List?)?.cast<String>(),
        todaySectionVisibility: (fields[45] as Map?)?.cast<String, bool>(),
        showFoodPhotos: fields[46] as bool?,
        macroGoalMode: fields[47] as String?,
        carbsGoalG: (fields[48] as num?)?.toDouble(),
        proteinGoalG: (fields[49] as num?)?.toDouble(),
        fatGoalG: (fields[50] as num?)?.toDouble(),
        clipQuality: fields[51] as String?,
        deleteClipsAfterDays: (fields[52] as num?)?.toInt(),
        backUpClips: fields[53] as bool?,
        foodSourceToggles: (fields[31] as Map?)?.cast<String, bool>(),
        isDemoData: fields[32] as bool?,
        policyNoticeRevisionSeen: (fields[37] as num?)?.toInt(),
        defaultToRawFoodUnits: fields[39] as bool?,
        trackedDaysOffsetMinutes: (fields[40] as num?)?.toInt(),
        localeSyncSeeded: fields[41] as bool?,
      )
      ..userCarbGoalPct = (fields[6] as num?)?.toDouble()
      ..userProteinGoalPct = (fields[7] as num?)?.toDouble()
      ..userFatGoalPct = (fields[8] as num?)?.toDouble();
  }

  @override
  void write(BinaryWriter writer, ConfigDBO obj) {
    writer
      ..writeByte(42)
      ..writeByte(0)
      ..write(obj.hasAcceptedDisclaimer)
      ..writeByte(1)
      ..write(obj.hasAcceptedPolicy)
      ..writeByte(2)
      ..write(obj.hasAcceptedSendAnonymousData)
      ..writeByte(3)
      ..write(obj.selectedAppTheme)
      ..writeByte(4)
      ..write(obj.usesImperialUnits)
      ..writeByte(5)
      ..write(obj.userKcalAdjustment)
      ..writeByte(6)
      ..write(obj.userCarbGoalPct)
      ..writeByte(7)
      ..write(obj.userProteinGoalPct)
      ..writeByte(8)
      ..write(obj.userFatGoalPct)
      ..writeByte(9)
      ..write(obj.showActivityTracking)
      ..writeByte(13)
      ..write(obj.selectedLocale)
      ..writeByte(14)
      ..write(obj.showMealMacros)
      ..writeByte(15)
      ..write(obj.showMicronutrients)
      ..writeByte(16)
      ..write(obj.usesKilojoules)
      ..writeByte(17)
      ..write(obj.mealKcalSharesPct)
      ..writeByte(18)
      ..write(obj.customMealFormMode)
      ..writeByte(19)
      ..write(obj.dayStartOffsetHours)
      ..writeByte(21)
      ..write(obj.diarySortPreferences)
      ..writeByte(22)
      ..write(obj.nutrientPanelVisibility)
      ..writeByte(23)
      ..write(obj.dayStartOffsetMinutes)
      ..writeByte(24)
      ..write(obj.dailyWaterGoalMl)
      ..writeByte(27)
      ..write(obj.scannerPortraitLock)
      ..writeByte(28)
      ..write(obj.usesImperialFoodUnits)
      ..writeByte(29)
      ..write(obj.usesImperialHeightUnits)
      ..writeByte(30)
      ..write(obj.bodyWeightUnitIndex)
      ..writeByte(31)
      ..write(obj.foodSourceToggles)
      ..writeByte(32)
      ..write(obj.isDemoData)
      ..writeByte(37)
      ..write(obj.policyNoticeRevisionSeen)
      ..writeByte(39)
      ..write(obj.defaultToRawFoodUnits)
      ..writeByte(40)
      ..write(obj.trackedDaysOffsetMinutes)
      ..writeByte(41)
      ..write(obj.localeSyncSeeded)
      ..writeByte(43)
      ..write(obj.mealSlots)
      ..writeByte(44)
      ..write(obj.todaySectionOrder)
      ..writeByte(45)
      ..write(obj.todaySectionVisibility)
      ..writeByte(46)
      ..write(obj.showFoodPhotos)
      ..writeByte(47)
      ..write(obj.macroGoalMode)
      ..writeByte(48)
      ..write(obj.carbsGoalG)
      ..writeByte(49)
      ..write(obj.proteinGoalG)
      ..writeByte(50)
      ..write(obj.fatGoalG)
      ..writeByte(51)
      ..write(obj.clipQuality)
      ..writeByte(52)
      ..write(obj.deleteClipsAfterDays)
      ..writeByte(53)
      ..write(obj.backUpClips);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ConfigDBOAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ConfigDBO _$ConfigDBOFromJson(Map<String, dynamic> json) =>
    ConfigDBO(
        json['hasAcceptedDisclaimer'] as bool,
        json['hasAcceptedPolicy'] as bool,
        json['hasAcceptedSendAnonymousData'] as bool,
        $enumDecode(_$AppThemeDBOEnumMap, json['selectedAppTheme']),
        usesImperialUnits: json['usesImperialUnits'] as bool? ?? false,
        userKcalAdjustment: (json['userKcalAdjustment'] as num?)?.toDouble(),
        showActivityTracking: json['showActivityTracking'] as bool?,
        showMealMacros: json['showMealMacros'] as bool?,
        selectedLocale: json['selectedLocale'] as String?,
        showMicronutrients: json['showMicronutrients'] as bool?,
        usesKilojoules: json['usesKilojoules'] as bool?,
        mealKcalSharesPct: (json['mealKcalSharesPct'] as Map<String, dynamic>?)
            ?.map((k, e) => MapEntry(k, (e as num).toInt())),
        customMealFormMode: json['customMealFormMode'] as String?,
        dayStartOffsetHours: (json['dayStartOffsetHours'] as num?)?.toInt(),
        diarySortPreferences:
            (json['diarySortPreferences'] as Map<String, dynamic>?)?.map(
              (k, e) => MapEntry(k, (e as num).toInt()),
            ),
        nutrientPanelVisibility:
            (json['nutrientPanelVisibility'] as Map<String, dynamic>?)?.map(
              (k, e) => MapEntry(k, e as bool),
            ),
        dayStartOffsetMinutes: (json['dayStartOffsetMinutes'] as num?)?.toInt(),
        dailyWaterGoalMl: (json['dailyWaterGoalMl'] as num?)?.toInt(),
        scannerPortraitLock: json['scannerPortraitLock'] as bool?,
        usesImperialFoodUnits: json['usesImperialFoodUnits'] as bool?,
        usesImperialHeightUnits: json['usesImperialHeightUnits'] as bool?,
        bodyWeightUnitIndex: (json['bodyWeightUnitIndex'] as num?)?.toInt(),
        mealSlots: (json['mealSlots'] as List<dynamic>?)
            ?.map((e) => MealSlotDBO.fromJson(e as Map<String, dynamic>))
            .toList(),
        todaySectionOrder: (json['todaySectionOrder'] as List<dynamic>?)
            ?.map((e) => e as String)
            .toList(),
        todaySectionVisibility:
            (json['todaySectionVisibility'] as Map<String, dynamic>?)?.map(
              (k, e) => MapEntry(k, e as bool),
            ),
        showFoodPhotos: json['showFoodPhotos'] as bool?,
        macroGoalMode: json['macroGoalMode'] as String?,
        carbsGoalG: (json['carbsGoalG'] as num?)?.toDouble(),
        proteinGoalG: (json['proteinGoalG'] as num?)?.toDouble(),
        fatGoalG: (json['fatGoalG'] as num?)?.toDouble(),
        clipQuality: json['clipQuality'] as String?,
        deleteClipsAfterDays: (json['deleteClipsAfterDays'] as num?)?.toInt(),
        backUpClips: json['backUpClips'] as bool?,
        foodSourceToggles: (json['foodSourceToggles'] as Map<String, dynamic>?)
            ?.map((k, e) => MapEntry(k, e as bool)),
        isDemoData: json['isDemoData'] as bool?,
        policyNoticeRevisionSeen: (json['policyNoticeRevisionSeen'] as num?)
            ?.toInt(),
        defaultToRawFoodUnits: json['defaultToRawFoodUnits'] as bool?,
        trackedDaysOffsetMinutes: (json['trackedDaysOffsetMinutes'] as num?)
            ?.toInt(),
        localeSyncSeeded: json['localeSyncSeeded'] as bool?,
      )
      ..userCarbGoalPct = (json['userCarbGoalPct'] as num?)?.toDouble()
      ..userProteinGoalPct = (json['userProteinGoalPct'] as num?)?.toDouble()
      ..userFatGoalPct = (json['userFatGoalPct'] as num?)?.toDouble();

Map<String, dynamic> _$ConfigDBOToJson(ConfigDBO instance) => <String, dynamic>{
  'hasAcceptedDisclaimer': instance.hasAcceptedDisclaimer,
  'hasAcceptedPolicy': instance.hasAcceptedPolicy,
  'hasAcceptedSendAnonymousData': instance.hasAcceptedSendAnonymousData,
  'selectedAppTheme': _$AppThemeDBOEnumMap[instance.selectedAppTheme]!,
  'usesImperialUnits': instance.usesImperialUnits,
  'userKcalAdjustment': instance.userKcalAdjustment,
  'userCarbGoalPct': instance.userCarbGoalPct,
  'userProteinGoalPct': instance.userProteinGoalPct,
  'userFatGoalPct': instance.userFatGoalPct,
  'showActivityTracking': instance.showActivityTracking,
  'selectedLocale': instance.selectedLocale,
  'showMealMacros': instance.showMealMacros,
  'showMicronutrients': instance.showMicronutrients,
  'usesKilojoules': instance.usesKilojoules,
  'mealKcalSharesPct': instance.mealKcalSharesPct,
  'customMealFormMode': instance.customMealFormMode,
  'dayStartOffsetHours': instance.dayStartOffsetHours,
  'nutrientPanelVisibility': instance.nutrientPanelVisibility,
  'diarySortPreferences': instance.diarySortPreferences,
  'dayStartOffsetMinutes': instance.dayStartOffsetMinutes,
  'dailyWaterGoalMl': instance.dailyWaterGoalMl,
  'scannerPortraitLock': instance.scannerPortraitLock,
  'usesImperialFoodUnits': instance.usesImperialFoodUnits,
  'usesImperialHeightUnits': instance.usesImperialHeightUnits,
  'bodyWeightUnitIndex': instance.bodyWeightUnitIndex,
  'foodSourceToggles': instance.foodSourceToggles,
  'isDemoData': instance.isDemoData,
  'policyNoticeRevisionSeen': instance.policyNoticeRevisionSeen,
  'defaultToRawFoodUnits': instance.defaultToRawFoodUnits,
  'trackedDaysOffsetMinutes': instance.trackedDaysOffsetMinutes,
  'localeSyncSeeded': instance.localeSyncSeeded,
  'mealSlots': instance.mealSlots,
  'todaySectionOrder': instance.todaySectionOrder,
  'todaySectionVisibility': instance.todaySectionVisibility,
  'showFoodPhotos': instance.showFoodPhotos,
  'macroGoalMode': instance.macroGoalMode,
  'carbsGoalG': instance.carbsGoalG,
  'proteinGoalG': instance.proteinGoalG,
  'fatGoalG': instance.fatGoalG,
  'clipQuality': instance.clipQuality,
  'deleteClipsAfterDays': instance.deleteClipsAfterDays,
  'backUpClips': instance.backUpClips,
};

const _$AppThemeDBOEnumMap = {
  AppThemeDBO.light: 'light',
  AppThemeDBO.dark: 'dark',
  AppThemeDBO.system: 'system',
};
