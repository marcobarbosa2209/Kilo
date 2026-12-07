import 'package:flutter/material.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/presentation/cardio_sheet.dart';
import 'package:opennutritracker/features/train/presentation/create_exercise_screen.dart';
import 'package:opennutritracker/features/train/presentation/exercise_screen.dart';
import 'package:opennutritracker/features/train/presentation/exercises_screen.dart';
import 'package:opennutritracker/features/train/presentation/routine_edit_screen.dart';
import 'package:opennutritracker/features/train/presentation/routine_screen.dart';
import 'package:opennutritracker/features/train/presentation/workout_screen.dart';
import 'package:opennutritracker/features/train/presentation/workout_summary_screen.dart';

/// Kilo: every way into the train screens, in one place.
abstract final class TrainRoutes {
  /// The workout in progress (start it with ActiveWorkoutCubit.start).
  static Future<void> workout(BuildContext context) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => const WorkoutScreen(),
        ),
      );

  /// The summary of a finished workout. [saved] is true right after
  /// finishing (shows "Save workout"); [replace] swaps the workout screen.
  static Future<void> summary(
    BuildContext context,
    String workoutId, {
    bool saved = false,
    bool replace = false,
  }) {
    final route = MaterialPageRoute<void>(
      builder: (_) => WorkoutSummaryScreen(workoutId: workoutId, saved: saved),
    );
    final nav = Navigator.of(context);
    return replace
        ? nav.pushReplacement<void, void>(route)
        : nav.push<void>(route);
  }

  /// The exercise library. With [pick] a tap on a row pops that [Exercise]
  /// instead of opening it.
  static Future<Exercise?> exercises(
    BuildContext context, {
    bool pick = false,
  }) => Navigator.of(context).push<Exercise>(
    MaterialPageRoute(builder: (_) => ExercisesScreen(pickMode: pick)),
  );

  /// One exercise: history and how to do it.
  static Future<void> exercise(BuildContext context, String exerciseId) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ExerciseScreen(exerciseId: exerciseId),
        ),
      );

  /// Create his own exercise; pops it once saved.
  static Future<Exercise?> createExercise(BuildContext context) =>
      Navigator.of(context).push<Exercise>(
        MaterialPageRoute(builder: (_) => const CreateExerciseScreen()),
      );

  // ---- Train tab, routines and cardio ------------------------------------

  /// One routine before starting it.
  static Future<void> routine(BuildContext context, String routineId) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => RoutineScreen(routineId: routineId)),
      );

  /// Create (null [routine]) or edit a routine.
  static Future<void> routineEdit(BuildContext context, {Routine? routine}) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => RoutineEditScreen(routine: routine)),
      );

  /// The Log cardio sheet.
  static Future<void> cardio(BuildContext context) => showCardioSheet(context);
}
