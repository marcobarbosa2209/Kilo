import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/clips/presentation/clip_routes.dart';
import 'package:opennutritracker/features/clips/presentation/clip_thumb.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/default_workout.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/domain/workout_math.dart';
import 'package:opennutritracker/features/train/presentation/train_routes.dart';
import 'package:opennutritracker/features/train/presentation/workout_format.dart';
import 'package:opennutritracker/features/train/presentation/workout_still.dart';

/// What a finished workout lifted, compared with last time, laid out like
/// the workout in progress: each exercise with its sets, and a clip's frame
/// on the set it belongs to. Warm-up sets are never counted. With [saved]
/// (just finished) it ends in "Save workout"; opened from history it shows
/// the workout's name and offers "Delete workout". Either way the workout
/// can be set as the default workout of its routine.
class WorkoutSummaryScreen extends StatelessWidget {
  final String workoutId;
  final bool saved;

  const WorkoutSummaryScreen({
    super.key,
    required this.workoutId,
    this.saved = false,
  });

  /// "240 kg more than Monday", or null with nothing to compare.
  static String? comparison(Workout w, List<Workout> history) {
    final prev = previousOf(w, history);
    if (prev == null) return null;
    final diff = WorkoutMath.workoutVolume(w) - WorkoutMath.workoutVolume(prev);
    final day = WorkoutFormat.weekday(prev.startedAt);
    if (diff.round() == 0) return 'Same as $day';
    return '${KFormat.kg(diff.abs().round())} '
        '${diff > 0 ? 'more' : 'less'} than $day';
  }

  /// The workout before [w] of the same routine (else the same name).
  static Workout? previousOf(Workout w, List<Workout> history) {
    final before =
        history
            .where(
              (x) =>
                  x.finishedAt != null &&
                  x.id != w.id &&
                  x.startedAt.isBefore(w.startedAt) &&
                  (w.routineId != null
                      ? x.routineId == w.routineId
                      : x.routineId == null && x.name == w.name),
            )
            .toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return before.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final repo = locator<TrainRepository>();
    return StreamBuilder<void>(
      stream: repo.changes,
      builder: (context, _) => _body(context, repo),
    );
  }

  Widget _body(BuildContext context, TrainRepository repo) {
    final w = repo.workoutById(workoutId);
    if (w == null) {
      return KPage(
        topBar: const KTopBar(),
        children: [
          KErrorState(
            title: 'This workout is gone.',
            text: 'It was deleted. Go back to Train.',
            onRetry: () => Navigator.of(context).maybePop(),
            retryLabel: 'Go back',
          ),
        ],
      );
    }
    final history = repo.finishedWorkouts();
    return _Summary(workout: w, history: history, saved: saved, repo: repo);
  }
}

class _Summary extends StatelessWidget {
  final Workout workout;
  final List<Workout> history;
  final bool saved;
  final TrainRepository repo;

  const _Summary({
    required this.workout,
    required this.history,
    required this.saved,
    required this.repo,
  });

  Future<void> _delete(BuildContext context) async {
    final ok = await showKSheet<bool>(
      context: context,
      title: 'Delete workout?',
      builder: (ctx) => Text(
        'This removes ${workout.name} and its sets from your history.',
        style: KType.body.copyWith(color: ctx.k.ink2),
      ),
      primary: Builder(
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KButton.danger(
              'Delete workout',
              block: true,
              semanticsId: 'workout-delete-confirm',
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
            const SizedBox(height: KSpace.s2),
            KButton.neutral(
              'Keep workout',
              block: true,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final overlay = Navigator.of(context, rootNavigator: true).context;
    await repo.deleteWorkout(workout.id);
    if (!context.mounted) return;
    Navigator.of(context).maybePop();
    showKToast(
      overlay,
      'Workout deleted',
      actionLabel: 'Undo',
      onAction: () => repo.restoreWorkout(workout.id),
    );
  }

  /// The routine this workout came from, when it still exists.
  Routine? _routine() {
    final id = workout.routineId;
    if (id == null) return null;
    for (final r in repo.routines()) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// Optimistic: the routine is written (locally) before the toast, the
  /// row flips to "default" at once, and Undo puts the old one back.
  Future<void> _setDefault(BuildContext context, Routine? existing) async {
    final overlay = Navigator.of(context, rootNavigator: true).context;
    final routines = repo.routines();
    final id = existing?.id ?? IdGenerator.getUniqueID();
    final order = routines.isEmpty
        ? 0
        : routines.map((r) => r.order).reduce(math.max) + 1;
    final next = DefaultWorkout.routineFrom(
      workout,
      existing: existing,
      id: id,
      order: order,
    );
    HapticFeedback.selectionClick();
    await repo.saveRoutine(next);
    if (!overlay.mounted) return;
    showKToast(
      overlay,
      existing != null
          ? 'Default for ${existing.name} updated'
          : '${workout.name} saved as a routine',
      actionLabel: 'Undo',
      onAction: () => existing != null
          ? repo.saveRoutine(existing)
          : repo.deleteRoutine(id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final w = workout;
    final volume = WorkoutMath.workoutVolume(w);
    final sets = WorkoutMath.workoutSetCount(w);
    final minutes = w.duration.inMinutes;
    final compare = WorkoutSummaryScreen.comparison(w, history);
    final earlier = history.where((x) => x.startedAt.isBefore(w.startedAt));
    final routine = _routine();
    final isDefault = routine != null && DefaultWorkout.matches(w, routine);

    final note = KType.label.copyWith(color: k.ink2);
    return KPage(
      topBar: const KTopBar(),
      actionBar: saved
          ? KActionBar(
              children: [
                KButton(
                  'Save workout',
                  block: true,
                  semanticsId: 'workout-save',
                  onPressed: () =>
                      Navigator.of(context).popUntil((r) => r.isFirst),
                ),
              ],
            )
          : null,
      children: [
        KScreenTitle(
          saved ? '${w.name} finished' : w.name,
          label: '${WorkoutFormat.date(w.startedAt)}. $minutes min',
        ),
        KCascade(
          gap: KLayout.section,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KStat(
                  label: 'Lifted',
                  value: KFormat.integer(volume),
                  unit: 'kg',
                  sub: compare,
                ),
                const SizedBox(height: KSpace.s5),
                Row(
                  children: [
                    KStat(label: 'Sets', value: '$sets', style: KType.numMd),
                    const SizedBox(width: KSpace.s10),
                    KStat(
                      label: 'Exercises',
                      value: '${w.exercises.length}',
                      style: KType.numMd,
                    ),
                    const SizedBox(width: KSpace.s10),
                    KStat(
                      label: 'Time',
                      value: '$minutes',
                      unit: 'min',
                      style: KType.numMd,
                    ),
                  ],
                ),
              ],
            ),
            for (final e in w.exercises)
              _ExerciseSection(
                exercise: e,
                previous: WorkoutMath.sessionsOf(
                  e.exerciseId,
                  earlier,
                ).firstOrNull?.topSet,
                repo: repo,
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const KSectionHead('Default workout'),
                KList(
                  children: [
                    KRow(
                      lead: const KLeadIcon(KIcons.listChecks),
                      title: isDefault
                          ? 'This is the default workout'
                          : 'Set as default workout',
                      sub: isDefault
                          ? '${routine.name} starts with these exercises.'
                          : routine != null
                          ? '${routine.name} will start with these exercises.'
                          : 'Saves ${w.name} as a routine you can start '
                                'from Train.',
                      trailing: isDefault
                          ? Icon(KIcons.check, size: 20, color: k.accent)
                          : null,
                      semanticsId: 'workout-set-default',
                      onTap: isDefault
                          ? null
                          : () => _setDefault(context, routine),
                    ),
                  ],
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Warm-up sets are not counted in weight lifted, sets or '
                  'best sets.',
                  style: note,
                ),
                const SizedBox(height: KSpace.s1),
                Text('Workouts do not change your calorie goal.', style: note),
                const SizedBox(height: KSpace.s1),
                Text('Exercise images © Gym visual', style: note),
                if (!saved) ...[
                  const SizedBox(height: KSpace.s4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: KButton.ghost(
                      'Delete workout',
                      semanticsId: 'workout-delete',
                      onPressed: () => _delete(context),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// One exercise, laid out like the workout in progress: its name, then a
/// row per set with a clip's frame on the sets that have one.
class _ExerciseSection extends StatelessWidget {
  final WorkoutExercise exercise;
  final SetFigure? previous;
  final TrainRepository repo;

  const _ExerciseSection({
    required this.exercise,
    required this.previous,
    required this.repo,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final e = exercise;
    final top = WorkoutMath.topSet(e);
    final parts = <String>[
      if (top != null) 'Best set ${KFormat.set(top.weightKg, top.reps)}',
      if (previous != null)
        'Last time ${KFormat.set(previous!.weightKg, previous!.reps)}',
    ];
    var n = 0;
    final rows = <Widget>[];
    for (final s in [...e.warmups, ...e.workingSlots]) {
      if (!s.isWarmup) n++;
      final name = s.isWarmup ? 'Warm-up set' : 'Set $n';
      final clip = s.clipId == null ? null : repo.clip(s.clipId!);
      rows.add(
        _SetLine(
          label: s.isWarmup ? 'W' : '$n',
          warmup: s.isWarmup,
          set: s,
          semanticsLabel: name,
          clipSeconds: clip == null ? null : (clip.durationMs / 1000).round(),
          clipId: clip?.id,
          onClip: clip == null
              ? null
              : () => ClipRoutes.play(
                  context,
                  clip.id,
                  title: '${e.exerciseName}, ${name.toLowerCase()}',
                ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          identifier: 'summary-exercise-${e.exerciseId}',
          label: '${e.exerciseName}: history and how to do it',
          excludeSemantics: true,
          child: KPressable(
            onTap: () => TrainRoutes.exercise(context, e.exerciseId),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: KSize.tapMin),
              child: Row(
                children: [
                  WorkoutStill(e.exerciseId),
                  const SizedBox(width: KSpace.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.exerciseName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KType.headline.copyWith(color: k.ink),
                        ),
                        if (parts.isNotEmpty)
                          Text(
                            parts.join('. '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KType.caption.copyWith(color: k.ink2),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: KSpace.s3),
                  Icon(KIcons.caretRight, size: 16, color: k.ink),
                ],
              ),
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.only(top: KSpace.s2, bottom: KSpace.s2),
          height: KLayout.hairline,
          color: k.line,
        ),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: KSpace.s1),
          rows[i],
        ],
      ],
    );
  }
}

/// A finished set: number, kg x reps, and the clip's frame when it has one.
class _SetLine extends StatelessWidget {
  final String label;
  final bool warmup;
  final WorkoutSet set;
  final String semanticsLabel;
  final int? clipSeconds;
  final String? clipId;
  final VoidCallback? onClip;

  const _SetLine({
    required this.label,
    required this.warmup,
    required this.set,
    required this.semanticsLabel,
    required this.clipSeconds,
    required this.clipId,
    required this.onClip,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final w = set.weightKg;
    final r = set.reps;
    final figure = w != null && r != null ? KFormat.set(w, r) : 'Not logged';
    return Container(
      constraints: const BoxConstraints(minHeight: KSetLayout.rowMin),
      padding: const EdgeInsets.symmetric(
        horizontal: KSpace.s2,
        vertical: KSpace.s1,
      ),
      decoration: BoxDecoration(
        color: warmup ? k.bgSunken : Colors.transparent,
        borderRadius: BorderRadius.circular(KRadius.md),
      ),
      child: Row(
        children: [
          SizedBox(
            width: KSetLayout.number + KSpace.s2,
            child: Semantics(
              label: semanticsLabel,
              excludeSemantics: true,
              child: Text(label, style: KType.numSm.copyWith(color: k.ink2)),
            ),
          ),
          Expanded(
            child: Semantics(
              label: '$semanticsLabel, $figure',
              excludeSemantics: true,
              child: Text(
                figure,
                style: w == null || r == null
                    ? KType.body.copyWith(color: k.ink3)
                    : KType.numMd.copyWith(color: k.ink),
              ),
            ),
          ),
          if (clipSeconds != null)
            ClipBusy(
              clipId: clipId,
              builder: (busy) => KClip(
                busy: busy,
                seconds: clipSeconds,
                large: true,
                image: ClipThumb(clipId!),
                label: 'Play clip, ${KClip.format(clipSeconds!)}',
                semanticsId: 'summary-clip-$clipId',
                onTap: onClip,
              ),
            ),
        ],
      ),
    );
  }
}
