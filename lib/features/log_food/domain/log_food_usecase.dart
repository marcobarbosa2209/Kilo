import 'package:logging/logging.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/delete_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';

/// One food to log: [amount] is in the base unit ONT stores ([unit] is
/// 'g', 'ml', 'g/ml', 'serving' or a portion unit 'serving#n').
class FoodToLog {
  final MealEntity meal;
  final String unit;
  final double amount;

  const FoodToLog({
    required this.meal,
    required this.unit,
    required this.amount,
  });
}

/// Kilo: the one way food gets logged, removed or changed. Logs into a meal
/// slot on any day, keeps the day's tracked totals in step under the
/// tracked-day lock (as ONT's MealDetailBloc does), all or nothing per
/// food. Callers refresh the screens with [onChanged].
class LogFoodUsecase {
  static final _log = Logger('LogFoodUsecase');

  final AddIntakeUsecase _addIntake;
  final DeleteIntakeUsecase _deleteIntake;
  final AddTrackedDayUsecase _addTrackedDay;
  final GetTrackedDayUsecase _getTrackedDay;
  final GetKcalGoalUsecase _getKcalGoal;
  final GetMacroGoalUsecase _getMacroGoal;

  /// Called after every successful write (refreshes Today, ONT's blocs).
  final void Function() onChanged;

  LogFoodUsecase(
    this._addIntake,
    this._deleteIntake,
    this._addTrackedDay,
    this._getTrackedDay,
    this._getKcalGoal,
    this._getMacroGoal, {
    required this.onChanged,
  });

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Logs one food into [slot] on [day]. Returns the stored intake, or null
  /// when a profile switch overtook the write.
  Future<IntakeEntity?> log(
    FoodToLog food,
    MealSlotEntity slot,
    DateTime day,
  ) async {
    final result = await _logOne(food, slot, day);
    onChanged();
    return result;
  }

  /// Logs several foods in order (sequential: day totals are
  /// read-modify-write). Stops at the first failure and rethrows.
  Future<List<IntakeEntity>> logAll(
    List<FoodToLog> foods,
    MealSlotEntity slot,
    DateTime day,
  ) async {
    final done = <IntakeEntity>[];
    try {
      for (final f in foods) {
        final i = await _logOne(f, slot, day);
        if (i != null) done.add(i);
      }
    } finally {
      if (done.isNotEmpty) onChanged();
    }
    return done;
  }

  Future<IntakeEntity?> _logOne(
    FoodToLog food,
    MealSlotEntity slot,
    DateTime day,
  ) async {
    final d = _dateOnly(day);
    final now = DateTime.now();
    final intake = IntakeEntity(
      id: IdGenerator.getUniqueID(),
      unit: food.unit,
      amount: food.amount,
      type: slot.legacyType,
      meal: food.meal,
      // Keep the time of day for today; other days sort at noon.
      dateTime: _dateOnly(now) == d
          ? now
          : DateTime(d.year, d.month, d.day, 12),
      mealSlotId: slot.id,
    );
    return withTrackedDayLockOnProfile(() async {
      await _addIntake.addIntake(intake);
      TrackedDayEntity? before;
      try {
        await _ensureDay(d);
        before = await _getTrackedDay.getTrackedDay(d);
        await _addTrackedDay.addDayCaloriesTracked(d, intake.totalKcal);
        await _addTrackedDay.addDayMacrosTracked(
          d,
          carbsTracked: intake.totalCarbsGram,
          fatTracked: intake.totalFatsGram,
          proteinTracked: intake.totalProteinsGram,
        );
      } catch (e, s) {
        _log.warning('Day totals failed; rolling the intake back', e, s);
        await _restore(d, before);
        await _deleteIntake.deleteIntake(intake);
        rethrow;
      }
      return intake;
    });
  }

  /// Removes [intake] and takes it out of its day's totals.
  Future<void> remove(IntakeEntity intake) async {
    final d = _dateOnly(intake.dateTime);
    await withTrackedDayLockOnProfile(() async {
      await _deleteIntake.deleteIntake(intake);
      await _addTrackedDay.removeDayCaloriesTracked(d, intake.totalKcal);
      await _addTrackedDay.removeDayMacrosTracked(
        d,
        carbsTracked: intake.totalCarbsGram,
        fatTracked: intake.totalFatsGram,
        proteinTracked: intake.totalProteinsGram,
      );
    });
    onChanged();
  }

  /// Removes several intakes (Clear meal).
  Future<void> removeAll(List<IntakeEntity> intakes) async {
    for (final i in intakes) {
      final d = _dateOnly(i.dateTime);
      await withTrackedDayLockOnProfile(() async {
        await _deleteIntake.deleteIntake(i);
        await _addTrackedDay.removeDayCaloriesTracked(d, i.totalKcal);
        await _addTrackedDay.removeDayMacrosTracked(
          d,
          carbsTracked: i.totalCarbsGram,
          fatTracked: i.totalFatsGram,
          proteinTracked: i.totalProteinsGram,
        );
      });
    }
    if (intakes.isNotEmpty) onChanged();
  }

  /// Puts back intakes that were just removed (Undo).
  Future<void> restore(List<IntakeEntity> intakes) async {
    for (final i in intakes) {
      final d = _dateOnly(i.dateTime);
      await withTrackedDayLockOnProfile(() async {
        await _addIntake.addIntake(i);
        await _ensureDay(d);
        await _addTrackedDay.addDayCaloriesTracked(d, i.totalKcal);
        await _addTrackedDay.addDayMacrosTracked(
          d,
          carbsTracked: i.totalCarbsGram,
          fatTracked: i.totalFatsGram,
          proteinTracked: i.totalProteinsGram,
        );
      });
    }
    if (intakes.isNotEmpty) onChanged();
  }

  /// Copies [intakes] into [slot] on [day] (Copy meal).
  Future<List<IntakeEntity>> copy(
    List<IntakeEntity> intakes,
    MealSlotEntity slot,
    DateTime day,
  ) => logAll(
    [
      for (final i in intakes)
        FoodToLog(meal: i.meal, unit: i.unit, amount: i.amount),
    ],
    slot,
    day,
  );

  /// Changes how much of a logged food was eaten, keeping its slot.
  Future<IntakeEntity?> changeAmount(
    IntakeEntity intake,
    String unit,
    double amount,
  ) async {
    final updated = IntakeEntity(
      id: intake.id,
      unit: unit,
      amount: amount,
      type: intake.type,
      meal: intake.meal,
      dateTime: intake.dateTime,
      mealSlotId: intake.mealSlotId,
    );
    final d = _dateOnly(intake.dateTime);
    final result = await withTrackedDayLockOnProfile(() async {
      await _deleteIntake.deleteIntake(intake);
      await _addIntake.addIntake(updated);
      await _ensureDay(d);
      await _addTrackedDay.addDayCaloriesTracked(
        d,
        updated.totalKcal - intake.totalKcal,
      );
      await _addTrackedDay.addDayMacrosTracked(
        d,
        carbsTracked: updated.totalCarbsGram - intake.totalCarbsGram,
        fatTracked: updated.totalFatsGram - intake.totalFatsGram,
        proteinTracked: updated.totalProteinsGram - intake.totalProteinsGram,
      );
      return updated;
    });
    onChanged();
    return result;
  }

  Future<void> _ensureDay(DateTime d) async {
    if (await _addTrackedDay.hasTrackedDay(d)) return;
    final kcal = await _getKcalGoal.getKcalGoal();
    await _addTrackedDay.addNewTrackedDayIfAbsent(
      d,
      kcal,
      await _getMacroGoal.getCarbsGoal(kcal),
      await _getMacroGoal.getFatsGoal(kcal),
      await _getMacroGoal.getProteinsGoal(kcal),
    );
  }

  Future<void> _restore(DateTime d, TrackedDayEntity? before) async {
    if (before == null) return;
    try {
      await _addTrackedDay.reconcileDayTracked(
        d,
        before.caloriesTracked,
        before.carbsTracked ?? 0,
        before.fatTracked ?? 0,
        before.proteinTracked ?? 0,
      );
    } catch (e, s) {
      _log.severe('Restoring day totals failed', e, s);
    }
  }
}
