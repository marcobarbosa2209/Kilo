import 'package:intl/intl.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/widget/calorie_widget_labels.dart';
import 'package:opennutritracker/core/utils/widget/calorie_widget_snapshot.dart';
import 'package:opennutritracker/core/utils/widget/calorie_widget_writer.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/presentation/train_ui.dart';

/// Kilo: writes today's figures for the home-screen widgets (calories left,
/// macros and the next workout) whenever Today loads the current day.
/// Never throws: a widget write must not affect the app.
class TodayWidgetPublisher {
  final CalorieWidgetStore? _store;
  final TrainRepository? Function() _train;

  TodayWidgetPublisher({
    CalorieWidgetStore? store,
    TrainRepository? Function()? train,
  }) : _store = store,
       _train = train ?? _locatorTrain;

  static TrainRepository? _locatorTrain() =>
      locator.isRegistered<TrainRepository>()
      ? locator<TrainRepository>()
      : null;

  CalorieWidgetStore? get _resolvedStore =>
      _store ??
      (locator.isRegistered<CalorieWidgetStore>()
          ? locator<CalorieWidgetStore>()
          : null);

  /// "Next: Pull, last done Monday", or null without routines.
  static String? nextWorkoutLine(TrainRepository repo, {DateTime? now}) {
    final finished = repo.finishedWorkouts();
    final next = NextRoutine.pick(repo.routines(), finished);
    if (next == null) return null;
    final last = finished.where((w) => w.routineId == next.id).firstOrNull;
    if (last == null) return 'Next: ${next.name}';
    final today = now ?? DateTime.now();
    final days = DateTime(today.year, today.month, today.day)
        .difference(
          DateTime(
            last.startedAt.year,
            last.startedAt.month,
            last.startedAt.day,
          ),
        )
        .inDays;
    final when = switch (days) {
      0 => 'today',
      1 => 'yesterday',
      < 7 => DateFormat('EEEE', 'en').format(last.startedAt),
      _ => DateFormat('d MMM', 'en').format(last.startedAt),
    };
    return 'Next: ${next.name}, last done $when';
  }

  Future<void> publish(TodayData data) async {
    try {
      final store = _resolvedStore;
      if (store == null) return;
      String? next;
      try {
        final repo = _train();
        if (repo != null) next = nextWorkoutLine(repo);
      } catch (_) {}
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: data.eaten,
        goalKcal: data.kcalGoal,
        offsetMinutes: 0,
        logicalDay: data.day,
        nextWorkout: next,
        macros: CalorieWidgetMacros(
          proteinIntakeG: data.protein.round(),
          proteinGoalG: data.proteinGoal.round(),
          carbsIntakeG: data.carbs.round(),
          carbsGoalG: data.carbsGoal.round(),
          fatsIntakeG: data.fat.round(),
          fatsGoalG: data.fatGoal.round(),
        ),
      );
      await store.write(snapshot, CalorieWidgetLabels.forAppLocale(snapshot));
    } catch (_) {}
  }
}
