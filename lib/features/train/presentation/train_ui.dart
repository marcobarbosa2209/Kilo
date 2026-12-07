import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/domain/workout_math.dart';

/// Kilo: small helpers shared by the Train screens.
abstract final class TrainUi {
  static final _weekday = DateFormat('EEEE', 'en_US');
  static final _dayMonth = DateFormat('d MMM', 'en_US');

  /// The still (or own photo) of an exercise for a 36 or 48 px thumb.
  static ImageProvider? still(Exercise? e) {
    if (e == null) return null;
    if (e.image != null) {
      return AssetImage('assets/exercises/images/${e.image}');
    }
    return LocalPhoto.of(e.localImagePath);
  }

  /// "Tuesday" within the last week, otherwise "24 Nov".
  static String shortDay(DateTime d, {DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    final days = today.difference(_day(d)).inDays;
    return days >= 0 && days < 7 ? _weekday.format(d) : _dayMonth.format(d);
  }

  /// "Tuesday 24 Nov".
  static String longDay(DateTime d) =>
      '${_weekday.format(d)} ${_dayMonth.format(d)}';

  static int minutes(Workout w) => w.duration.inMinutes;

  /// "Tuesday 24 Nov, 52 min".
  static String dayAndDuration(Workout w) =>
      '${longDay(w.startedAt)}, ${minutes(w)} min';

  /// "12 min" or "1 h 05 min".
  static String elapsed(Duration d) {
    final m = d.inMinutes;
    if (m < 60) return '$m min';
    return '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')} min';
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// "4 sets and 1 warm-up", "3 sets".
  static String setsLine(int sets, int warmups) {
    final s = '$sets ${sets == 1 ? 'set' : 'sets'}';
    return warmups > 0 ? '$s and $warmups warm-up' : s;
  }

  /// The finished workouts of [routineId], newest first.
  static List<Workout> workoutsOf(String routineId, Iterable<Workout> all) => [
    for (final w in all)
      if (w.routineId == routineId && w.finishedAt != null) w,
  ];

  /// Working sets of the last finished workout of a routine for [exerciseId],
  /// "60 x 8" figures. Empty when none.
  static List<SetFigure> lastSets(String exerciseId, Iterable<Workout> all) {
    final sessions = WorkoutMath.sessionsOf(exerciseId, all);
    return sessions.isEmpty ? const [] : sessions.first.workingSets;
  }
}

/// The routine to suggest next: the one after the routine of the most
/// recently finished workout, in routine order (wrapping), or the first
/// routine when nothing matches. Null without routines.
abstract final class NextRoutine {
  static Routine? pick(List<Routine> routines, Iterable<Workout> finished) {
    if (routines.isEmpty) return null;
    final ordered = [...routines]..sort((a, b) => a.order.compareTo(b.order));
    final done = [
      for (final w in finished)
        if (w.finishedAt != null) w,
    ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    for (final w in done) {
      final i = ordered.indexOfId(w.routineId);
      if (i >= 0) return ordered[(i + 1) % ordered.length];
    }
    return ordered.first;
  }
}

extension on List<Routine> {
  int indexOfId(String? id) => id == null ? -1 : indexWhere((r) => r.id == id);
}
