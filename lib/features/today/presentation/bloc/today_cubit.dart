import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/features/today/data/today_widget_publisher.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/domain/entity/water_intake_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_water_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/delete_water_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_profiles_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_water_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/diary/presentation/widgets/daily_nutrient_panel.dart';
import 'package:uuid/uuid.dart';

/// One meal of the day on Today: the slot and its intakes.
class TodayMeal extends Equatable {
  final MealSlotEntity slot;
  final List<IntakeEntity> intakes;
  final double kcalGoal;

  const TodayMeal({
    required this.slot,
    required this.intakes,
    required this.kcalGoal,
  });

  double get kcal => intakes.fold(0, (s, i) => s + i.totalKcal);
  double get carbs => intakes.fold(0, (s, i) => s + i.totalCarbsGram);
  double get protein => intakes.fold(0, (s, i) => s + i.totalProteinsGram);
  double get fat => intakes.fold(0, (s, i) => s + i.totalFatsGram);

  @override
  List<Object?> get props => [slot, intakes, kcalGoal];
}

/// Everything Today shows for one day.
class TodayData extends Equatable {
  final DateTime day;
  final double kcalGoal;
  final double carbsGoal;
  final double proteinGoal;
  final double fatGoal;
  final List<TodayMeal> meals;
  final int waterMl;
  final int waterGoalMl;
  final List<WaterIntakeEntity> waterEntries;
  final double? weightKg;
  final double? weightChangeWeekKg;
  final double fibreG;
  final double fibreGoalG;
  final double sodiumG;
  final double sodiumGoalG;
  final String? note;
  final String profileName;
  final String? profileImagePath;
  final Map<DateTime, double> weekFractions;
  final List<String> sectionOrder;
  final Map<String, bool> sectionVisible;
  final bool showFoodPhotos;

  const TodayData({
    required this.day,
    required this.kcalGoal,
    required this.carbsGoal,
    required this.proteinGoal,
    required this.fatGoal,
    required this.meals,
    required this.waterMl,
    required this.waterGoalMl,
    required this.waterEntries,
    required this.weightKg,
    required this.weightChangeWeekKg,
    required this.fibreG,
    required this.fibreGoalG,
    required this.sodiumG,
    required this.sodiumGoalG,
    required this.note,
    required this.profileName,
    required this.profileImagePath,
    required this.weekFractions,
    required this.sectionOrder,
    required this.sectionVisible,
    required this.showFoodPhotos,
  });

  double get eaten => meals.fold(0, (s, m) => s + m.kcal);
  double get carbs => meals.fold(0, (s, m) => s + m.carbs);
  double get protein => meals.fold(0, (s, m) => s + m.protein);
  double get fat => meals.fold(0, (s, m) => s + m.fat);
  double get left => kcalGoal - eaten;

  bool isVisible(String id) => sectionVisible[id] ?? true;

  String get initials {
    final parts = profileName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'Me';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  TodayData copyWith({
    int? waterMl,
    List<WaterIntakeEntity>? waterEntries,
    String? note,
    bool clearNote = false,
  }) => TodayData(
    day: day,
    kcalGoal: kcalGoal,
    carbsGoal: carbsGoal,
    proteinGoal: proteinGoal,
    fatGoal: fatGoal,
    meals: meals,
    waterMl: waterMl ?? this.waterMl,
    waterGoalMl: waterGoalMl,
    waterEntries: waterEntries ?? this.waterEntries,
    weightKg: weightKg,
    weightChangeWeekKg: weightChangeWeekKg,
    fibreG: fibreG,
    fibreGoalG: fibreGoalG,
    sodiumG: sodiumG,
    sodiumGoalG: sodiumGoalG,
    note: clearNote ? null : (note ?? this.note),
    profileName: profileName,
    profileImagePath: profileImagePath,
    weekFractions: weekFractions,
    sectionOrder: sectionOrder,
    sectionVisible: sectionVisible,
    showFoodPhotos: showFoodPhotos,
  );

  @override
  List<Object?> get props => [
    day,
    kcalGoal,
    carbsGoal,
    proteinGoal,
    fatGoal,
    meals,
    waterMl,
    waterGoalMl,
    waterEntries,
    weightKg,
    weightChangeWeekKg,
    fibreG,
    sodiumG,
    note,
    profileName,
    profileImagePath,
    weekFractions,
    sectionOrder,
    sectionVisible,
    showFoodPhotos,
  ];
}

enum TodayStatus { loading, loaded, error }

class TodayState extends Equatable {
  final TodayStatus status;
  final DateTime selectedDay;
  final TodayData? data;

  /// A message for a write that failed after an optimistic update; the
  /// page shows it once as a toast.
  final String? failure;

  const TodayState({
    required this.status,
    required this.selectedDay,
    this.data,
    this.failure,
  });

  @override
  List<Object?> get props => [status, selectedDay, data, failure];
}

/// Kilo: the Today tab for any day. Workouts never change the calorie goal.
class TodayCubit extends Cubit<TodayState> {
  static final _log = Logger('TodayCubit');
  static const waterStepMl = 250;

  final GetConfigUsecase _getConfig;
  final AddConfigUsecase _addConfig;
  final GetIntakeUsecase _getIntake;
  final GetKcalGoalUsecase _getKcalGoal;
  final GetMacroGoalUsecase _getMacroGoal;
  final GetTrackedDayUsecase _getTrackedDay;
  final AddTrackedDayUsecase _addTrackedDay;
  final GetWaterIntakeUsecase _getWater;
  final AddWaterIntakeUsecase _addWater;
  final DeleteWaterIntakeUsecase _deleteWater;
  final GetWeightLogUsecase _getWeight;
  final GetUserUsecase _getUser;
  final GetProfilesUsecase _getProfiles;
  final TodayWidgetPublisher _widget;

  int _loadToken = 0;

  TodayCubit(
    this._getConfig,
    this._addConfig,
    this._getIntake,
    this._getKcalGoal,
    this._getMacroGoal,
    this._getTrackedDay,
    this._addTrackedDay,
    this._getWater,
    this._addWater,
    this._deleteWater,
    this._getWeight,
    this._getUser,
    this._getProfiles, {
    TodayWidgetPublisher? widget,
  }) : _widget = widget ?? TodayWidgetPublisher(),
       super(TodayState(status: TodayStatus.loading, selectedDay: _dateOnly()));

  static DateTime _dateOnly([DateTime? d]) {
    final v = d ?? DateTime.now();
    return DateTime(v.year, v.month, v.day);
  }

  DateTime get today => _dateOnly();

  /// Loads [day] (today by default). Keeps the current content on screen
  /// while a reload of the same day runs, so refreshes never flash.
  Future<void> load([DateTime? day]) async {
    final target = _dateOnly(day ?? state.selectedDay);
    final sameDay = state.data?.day == target;
    final token = ++_loadToken;
    if (!sameDay) {
      emit(TodayState(status: TodayStatus.loading, selectedDay: target));
    }
    try {
      final data = await _build(target);
      if (token != _loadToken || isClosed) return;
      emit(
        TodayState(status: TodayStatus.loaded, selectedDay: target, data: data),
      );
      // The home-screen widgets show today only.
      if (target == today) unawaited(_widget.publish(data));
    } catch (e, s) {
      _log.severe('Could not load $target', e, s);
      if (token != _loadToken || isClosed) return;
      emit(TodayState(status: TodayStatus.error, selectedDay: target));
    }
  }

  void selectDay(DateTime day) => load(day);

  Future<TodayData> _build(DateTime day) async {
    final config = await _getConfig.getConfig();
    final user = await _getUser.getUserData();
    final tracked = await _getTrackedDay.getTrackedDay(day);
    final kcalGoal = tracked?.calorieGoal ?? await _getKcalGoal.getKcalGoal();
    final carbsGoal =
        tracked?.carbsGoal ?? await _getMacroGoal.getCarbsGoal(kcalGoal);
    final proteinGoal =
        tracked?.proteinGoal ?? await _getMacroGoal.getProteinsGoal(kcalGoal);
    final fatGoal =
        tracked?.fatGoal ?? await _getMacroGoal.getFatsGoal(kcalGoal);

    final all = <IntakeEntity>[
      ...await _getIntake.getBreakfastIntakeByDay(day),
      ...await _getIntake.getLunchIntakeByDay(day),
      ...await _getIntake.getDinnerIntakeByDay(day),
      ...await _getIntake.getSnackIntakeByDay(day),
    ]..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    final slots = config.mealSlots;
    final slotIds = slots.map((s) => s.id).toSet();
    final meals = [
      for (final slot in slots)
        TodayMeal(
          slot: slot,
          kcalGoal: slot.kcalGoal(kcalGoal),
          intakes: all.where((i) {
            final id = i.slotId;
            // An intake whose slot was removed shows under its type's
            // default slot, or the first slot as a last resort.
            if (slotIds.contains(id)) return id == slot.id;
            final fallback = MealSlotEntity.defaultIdFor(i.type);
            if (slotIds.contains(fallback)) return fallback == slot.id;
            return slot == slots.first;
          }).toList(),
        ),
    ];

    final water = await _getWater.getEntriesForDay(
      day,
      dayStartOffsetTotalMinutes: 0,
    );
    final weights = (await _getWeight.getAllEntries())
      ..sort((a, b) => a.date.compareTo(b.date));
    final upToDay = weights
        .where((w) => !w.date.isAfter(day.add(const Duration(days: 1))))
        .toList();
    final latest = upToDay.isEmpty ? null : upToDay.last;
    double? change;
    if (latest != null) {
      final weekAgo = latest.date.subtract(const Duration(days: 7));
      final before = upToDay.where((w) => !w.date.isAfter(weekAgo)).toList();
      if (before.isNotEmpty) change = latest.weightKg - before.last.weightKg;
    }

    final totals = NutrientPanelTotals.fromIntakes(all);
    final fibreGoal = DailyNutrientPanel.resolveFibreReference(tracked);
    final sodiumGoalMg =
        tracked?.sodiumGoal ?? DailyNutrientPanel.defaultSodiumRefMg;

    final monday = day.subtract(Duration(days: day.weekday - 1));
    final week = await _getTrackedDay.getTrackedDaysByRange(
      monday,
      monday.add(const Duration(days: 6)),
    );
    final fractions = <DateTime, double>{
      for (final t in week)
        _dateOnly(t.day): t.calorieGoal <= 0
            ? 0
            : t.caloriesTracked / t.calorieGoal,
    };
    fractions[day] = kcalGoal <= 0
        ? 0
        : meals.fold<double>(0, (s, m) => s + m.kcal) / kcalGoal;

    final profile = _getProfiles.getActiveProfile();
    String? imagePath;
    if (profile?.imagePath != null) {
      imagePath = await UserImageStorage.absolutePath(profile!.imagePath!);
    }

    return TodayData(
      day: day,
      kcalGoal: kcalGoal,
      carbsGoal: carbsGoal,
      proteinGoal: proteinGoal,
      fatGoal: fatGoal,
      meals: meals,
      waterMl: water.fold(0, (s, w) => s + w.amountMl),
      waterGoalMl: config.effectiveDailyWaterGoalMl(
        user.gender,
        caloriesProfile: user.caloriesProfile,
      ),
      waterEntries: water,
      weightKg: latest?.weightKg,
      weightChangeWeekKg: change,
      fibreG: totals.fiberG,
      fibreGoalG: fibreGoal,
      sodiumG: totals.sodiumMg / 1000,
      sodiumGoalG: sodiumGoalMg / 1000,
      note: tracked?.note,
      profileName: profile?.name ?? '',
      profileImagePath: imagePath,
      weekFractions: fractions,
      sectionOrder: config.todaySectionOrder,
      sectionVisible: {
        for (final id in ConfigEntity.todaySectionIds)
          id: config.isTodaySectionVisible(id),
      },
      showFoodPhotos: config.showFoodPhotos,
    );
  }

  /// Adds a glass of water. The bar fills at once; the write follows.
  Future<void> addWater([int ml = waterStepMl]) async {
    final data = state.data;
    if (data == null) return;
    final d = data.day;
    final now = DateTime.now();
    final at = _dateOnly(now) == d ? now : DateTime(d.year, d.month, d.day, 12);
    final entry = WaterIntakeEntity(
      id: const Uuid().v4(),
      dateTime: at,
      amountMl: ml,
    );
    _emitData(
      data.copyWith(
        waterMl: data.waterMl + ml,
        waterEntries: [...data.waterEntries, entry],
      ),
    );
    try {
      await _addWater.addEntry(entry);
    } catch (e, s) {
      _log.warning('Water not saved', e, s);
      _emitData(data, failure: 'Water not saved. Try again.');
    }
  }

  /// Takes the last glass back.
  Future<void> removeLastWater() async {
    final data = state.data;
    if (data == null || data.waterEntries.isEmpty) return;
    final last = data.waterEntries.last;
    _emitData(
      data.copyWith(
        waterMl: (data.waterMl - last.amountMl).clamp(0, 1 << 30),
        waterEntries: data.waterEntries.sublist(
          0,
          data.waterEntries.length - 1,
        ),
      ),
    );
    try {
      await _deleteWater.deleteEntry(last.id);
    } catch (e, s) {
      _log.warning('Water not removed', e, s);
      _emitData(data, failure: 'Water not removed. Try again.');
    }
  }

  /// Saves the day's note (blank clears it).
  Future<void> saveNote(String text) async {
    final data = state.data;
    if (data == null) return;
    final trimmed = text.trim();
    _emitData(
      trimmed.isEmpty
          ? data.copyWith(clearNote: true)
          : data.copyWith(note: trimmed),
    );
    try {
      await _addTrackedDay.setDayNote(
        data.day,
        trimmed,
        kcalGoal: data.kcalGoal,
        carbsGoal: data.carbsGoal,
        fatGoal: data.fatGoal,
        proteinGoal: data.proteinGoal,
      );
    } catch (e, s) {
      _log.warning('Note not saved', e, s);
      _emitData(data, failure: 'Note not saved. Try again.');
    }
  }

  /// Customise Today: section order and visibility, food photos.
  Future<void> saveSections(
    List<String> order,
    Map<String, bool> visible,
  ) async {
    await _addConfig.setTodaySections(order, visible);
    await load();
  }

  Future<void> setShowFoodPhotos(bool value) async {
    await _addConfig.setShowFoodPhotos(value);
    await load();
  }

  void _emitData(TodayData data, {String? failure}) {
    if (isClosed) return;
    emit(
      TodayState(
        status: TodayStatus.loaded,
        selectedDay: data.day,
        data: data,
        failure: failure,
      ),
    );
  }

  static DateTime dateOnly(DateTime d) => _dateOnly(d);
}
