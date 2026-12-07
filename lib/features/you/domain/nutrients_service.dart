import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/features/you/domain/nutrients.dart';

/// What the Nutrients screen shows for one day or one week.
class NutrientsSnapshot {
  final NutrientTotals totals;

  /// Goals in storage units, for every nutrient.
  final Map<Nutrient, double> goals;

  const NutrientsSnapshot({required this.totals, required this.goals});
}

/// Kilo: reads intakes and nutrient goals, and saves nutrient goals.
///
/// ONT keeps a nutrient goal on each tracked day's row. A goal saved here is
/// written to today's row, and any later day with no goals of its own uses
/// the most recent earlier row that has some ([NutrientReferences.pickGoalDay]),
/// so a goal holds going forward.
class NutrientsService {
  static const _lookBackDays = 400;

  final GetIntakeUsecase _getIntake;
  final GetUserUsecase _getUser;
  final GetTrackedDayUsecase _getTrackedDay;
  final AddTrackedDayUsecase _addTrackedDay;
  final GetKcalGoalUsecase _getKcalGoal;
  final GetMacroGoalUsecase _getMacroGoal;
  final void Function() onChanged;

  NutrientsService(
    this._getIntake,
    this._getUser,
    this._getTrackedDay,
    this._addTrackedDay,
    this._getKcalGoal,
    this._getMacroGoal, {
    required this.onChanged,
  });

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  Future<List<IntakeEntity>> _intakesOn(DateTime day) async => [
    ...await _getIntake.getBreakfastIntakeByDay(day),
    ...await _getIntake.getLunchIntakeByDay(day),
    ...await _getIntake.getDinnerIntakeByDay(day),
    ...await _getIntake.getSnackIntakeByDay(day),
  ];

  Future<UserEntity?> _userOrNull() async {
    try {
      return await _getUser.getUserData();
    } catch (_) {
      return null;
    }
  }

  Future<List<TrackedDayEntity>> _trackedUpTo(DateTime day) =>
      _getTrackedDay.getTrackedDaysByRange(
        day.subtract(const Duration(days: _lookBackDays)),
        day,
      );

  Future<Map<Nutrient, double>> goalsFor(DateTime day) async {
    final user = await _userOrNull();
    final goalDay = NutrientReferences.pickGoalDay(
      await _trackedUpTo(dateOnly(day)),
      day,
    );
    return NutrientReferences.resolve(goalDay: goalDay, user: user);
  }

  /// The goals the user set themselves (storage units); null where none.
  Future<Map<Nutrient, double?>> explicitGoals() async {
    final today = dateOnly(DateTime.now());
    final goalDay = NutrientReferences.pickGoalDay(
      await _trackedUpTo(today),
      today,
    );
    return {for (final n in Nutrient.values) n: n.goalOn(goalDay)};
  }

  /// [weekly]: the seven days ending on [day], as a daily average.
  Future<NutrientsSnapshot> load(DateTime day, {required bool weekly}) async {
    final anchor = dateOnly(day);
    final intakes = <IntakeEntity>[];
    for (var i = 0; i < (weekly ? 7 : 1); i++) {
      intakes.addAll(await _intakesOn(anchor.subtract(Duration(days: i))));
    }
    return NutrientsSnapshot(
      totals: NutrientTotals.fromIntakes(intakes, weekly: weekly),
      goals: await goalsFor(anchor),
    );
  }

  /// Saves goals (storage units) to today. A null value goes back to the
  /// recommended reference. When every value is null (reset), earlier rows
  /// that hold goals are cleared too, or they would be carried forward.
  Future<void> saveGoals(Map<Nutrient, double?> goals) async {
    final today = dateOnly(DateTime.now());
    final allNull = goals.values.every((v) => v == null);
    await withTrackedDayLockOnProfile(() async {
      if (!await _addTrackedDay.hasTrackedDay(today)) {
        final kcal = await _getKcalGoal.getKcalGoal();
        await _addTrackedDay.addNewTrackedDayIfAbsent(
          today,
          kcal,
          await _getMacroGoal.getCarbsGoal(kcal),
          await _getMacroGoal.getFatsGoal(kcal),
          await _getMacroGoal.getProteinsGoal(kcal),
        );
      }
      await _write(today, goals);
      if (allNull) {
        for (final d in await _trackedUpTo(today)) {
          if (NutrientReferences.hasAnyGoal(d)) await _write(d.day, goals);
        }
      }
    });
    onChanged();
  }

  Future<void> _write(DateTime day, Map<Nutrient, double?> g) =>
      _addTrackedDay.updateDayNutrientGoals(
        day,
        fibreGoal: g[Nutrient.fibre],
        sugarsGoal: g[Nutrient.sugar],
        satFatGoal: g[Nutrient.satFat],
        sodiumGoal: g[Nutrient.sodium],
        potassiumGoal: g[Nutrient.potassium],
        calciumGoal: g[Nutrient.calcium],
        ironGoal: g[Nutrient.iron],
        magnesiumGoal: g[Nutrient.magnesium],
        vitaminDGoal: g[Nutrient.vitaminD],
        vitaminB12Goal: g[Nutrient.vitaminB12],
        clearAll: true,
      );

  /// The recommended reference for each nutrient (storage units).
  Future<Map<Nutrient, double>> recommended() async {
    final user = await _userOrNull();
    return NutrientReferences.resolve(user: user);
  }
}
