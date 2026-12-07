import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_user_activity_usercase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_macro_goal_usecase.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';

/// Writes an activity and makes sure its day has a tracked-day row.
///
/// Logged activities never change the day's calorie or macro goals; the day
/// row is only created (with the base goals) if absent so the diary has a
/// column for it. Every caller that writes an activity outside the
/// activity-detail screen goes through here.
class LogUserActivityUsecase {
  final AddUserActivityUsecase _addUserActivityUsecase;
  final AddTrackedDayUsecase _addTrackedDayUsecase;
  final GetKcalGoalUsecase _getKcalGoalUsecase;
  final GetMacroGoalUsecase _getMacroGoalUsecase;

  LogUserActivityUsecase(
    this._addUserActivityUsecase,
    this._addTrackedDayUsecase,
    this._getKcalGoalUsecase,
    this._getMacroGoalUsecase,
  );

  /// Persists [activity] and ensures [day] has a tracked-day row.
  ///
  /// [day] is a logical day label, not a moment — an activity's own timestamp
  /// can fall on the other side of a configured day boundary, so the caller
  /// resolves which diary column it belongs to.
  Future<void> logActivity(
    UserActivityEntity activity, {
    required DateTime day,
  }) => withTrackedDayLock(() async {
    // Held across both writes, so no reconciliation or boundary move
    // counts the activity before its day's goal has it (#1317).
    await _addUserActivityUsecase.addUserActivity(activity);
    await _ensureTrackedDay(day);
  });

  Future<void> _ensureTrackedDay(DateTime day) async {
    final hasTrackedDay = await _addTrackedDayUsecase.hasTrackedDay(day);
    if (!hasTrackedDay) {
      final kcalGoal = await _getKcalGoalUsecase.getKcalGoal();
      await _addTrackedDayUsecase.addNewTrackedDayIfAbsent(
        day,
        kcalGoal,
        await _getMacroGoalUsecase.getCarbsGoal(kcalGoal),
        await _getMacroGoalUsecase.getFatsGoal(kcalGoal),
        await _getMacroGoalUsecase.getProteinsGoal(kcalGoal),
      );
    }
  }
}
