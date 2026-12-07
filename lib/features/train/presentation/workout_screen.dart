import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/clips/data/clip_service.dart';
import 'package:opennutritracker/features/clips/presentation/clip_routes.dart';
import 'package:opennutritracker/features/clips/presentation/clip_thumb.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/domain/workout_math.dart';
import 'package:opennutritracker/features/train/presentation/bloc/active_workout_cubit.dart';
import 'package:opennutritracker/features/train/presentation/exercise_reorder.dart';
import 'package:opennutritracker/features/train/presentation/train_routes.dart';
import 'package:opennutritracker/features/train/presentation/workout_format.dart';
import 'package:opennutritracker/features/train/presentation/workout_still.dart';

/// The workout in progress: log sets as you train. Minimise leaves it
/// running; Finish saves it and opens the summary.
class WorkoutScreen extends StatefulWidget {
  const WorkoutScreen({super.key});

  @override
  State<WorkoutScreen> createState() => _WorkoutScreenState();
}

class _WorkoutScreenState extends State<WorkoutScreen> {
  final ActiveWorkoutCubit _cubit = locator<ActiveWorkoutCubit>();
  final TrainRepository _repo = locator<TrainRepository>();

  /// Finished workouts, read once: they do not change while training.
  late final List<Workout> _history = _repo.finishedWorkouts();

  SetFigure? _lastTime(Workout w, WorkoutExercise e, WorkoutSet s) {
    final group = s.isWarmup ? e.warmups : e.workingSlots;
    return WorkoutMath.lastTime(
      e.exerciseId,
      _history,
      warmup: s.isWarmup,
      index: group.indexWhere((x) => x.id == s.id),
      except: w.id,
    );
  }

  // ---- Actions -----------------------------------------------------------

  Future<void> _rename() async {
    final w = _cubit.state.workout;
    if (w == null) return;
    final c = TextEditingController(text: w.name);
    await showKSheet<void>(
      context: context,
      title: 'Rename workout',
      builder: (ctx) => KField(
        controller: c,
        autofocus: true,
        semanticsId: 'workout-name-field',
        textInputAction: TextInputAction.done,
        onSubmitted: (v) {
          _cubit.rename(v);
          Navigator.of(ctx).pop();
        },
      ),
      primary: Builder(
        builder: (ctx) => KButton(
          'Save name',
          block: true,
          semanticsId: 'workout-name-save',
          onPressed: () {
            _cubit.rename(c.text);
            Navigator.of(ctx).pop();
          },
        ),
      ),
    );
    c.dispose();
  }

  Future<void> _finish() async {
    final w = _cubit.state.workout;
    if (w == null) return;
    final all = w.exercises.expand((e) => e.sets).toList();
    // A set with a clip is kept even when unchecked.
    final unchecked = all.where((s) => !s.done && s.clipId == null).length;
    final done = all.length - unchecked;
    if (unchecked > 0 || done == 0) {
      final ok = await showKSheet<bool>(
        context: context,
        title: done == 0 ? 'Nothing to save' : 'Finish workout?',
        builder: (ctx) => Padding(
          padding: const EdgeInsets.only(bottom: KSpace.s2),
          child: Text(
            done == 0
                ? 'No sets are checked, so this workout will not be saved.'
                : '$unchecked ${unchecked == 1 ? 'set is' : 'sets are'} '
                      'not checked and will not be saved.',
            style: KType.body.copyWith(color: ctx.k.ink2),
          ),
        ),
        primary: Builder(
          builder: (ctx) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (done == 0)
                KButton.danger(
                  'Discard workout',
                  block: true,
                  semanticsId: 'workout-discard',
                  onPressed: () => Navigator.of(ctx).pop(true),
                )
              else
                KButton(
                  'Finish workout',
                  block: true,
                  semanticsId: 'workout-finish-confirm',
                  onPressed: () => Navigator.of(ctx).pop(true),
                ),
              const SizedBox(height: KSpace.s2),
              KButton.neutral(
                'Keep training',
                block: true,
                semanticsId: 'workout-keep-training',
                onPressed: () => Navigator.of(ctx).pop(false),
              ),
            ],
          ),
        ),
      );
      if (ok != true || !mounted) return;
      if (done == 0) {
        await _cubit.discard();
        if (mounted) Navigator.of(context).maybePop();
        return;
      }
    }
    HapticFeedback.mediumImpact();
    final finished = await _cubit.finish();
    if (!mounted || finished == null) return;
    TrainRoutes.summary(context, finished.id, replace: true, saved: true);
  }

  Future<void> _addExercise() async {
    final e = await TrainRoutes.exercises(context, pick: true);
    if (e != null) await _cubit.addExercise(e);
  }

  Future<void> _options(Workout w, WorkoutExercise e, int index) async {
    await showKSheet<void>(
      context: context,
      title: e.exerciseName,
      subtitle: w.exercises.length > 1
          ? 'To reorder, hold an exercise and drag it.'
          : null,
      builder: (ctx) => KList(
        children: [
          KRow(
            lead: const KLeadIcon(KIcons.arrowsLeftRight),
            title: 'Swap exercise',
            chevron: true,
            semanticsId: 'exercise-swap',
            onTap: () {
              Navigator.of(ctx).pop();
              _swap(e);
            },
          ),
          KRow(
            lead: const KLeadIcon(KIcons.trash),
            title: 'Remove exercise',
            titleStyle: KType.body.copyWith(color: ctx.k.over),
            semanticsId: 'exercise-remove',
            onTap: () {
              Navigator.of(ctx).pop();
              _removeExercise(e, index);
            },
          ),
        ],
      ),
    );
  }

  /// Machine taken: pick the planned exercise, one of its substitutes, or
  /// any other exercise.
  Future<void> _swap(WorkoutExercise e) async {
    final planned = _cubit.plannedFor(e);
    final options = [
      for (final o in planned?.options ?? const <ExerciseRef>[])
        if (o.exerciseId != e.exerciseId) o,
    ];
    final done = e.sets.where((s) => s.done).length;
    final picked = await showKSheet<Object>(
      context: context,
      title: 'Swap ${e.exerciseName}',
      subtitle: done == 0
          ? 'Its sets move to the exercise you pick.'
          : 'The $done ${done == 1 ? 'set' : 'sets'} you did stay. The '
                'rest move to the exercise you pick.',
      builder: (ctx) => KList(
        children: [
          for (final o in options)
            KRow(
              lead: WorkoutStill(o.exerciseId),
              title: o.exerciseName,
              sub: o.exerciseId == planned?.exerciseId
                  ? 'Planned'
                  : 'Substitute',
              semanticsId: 'swap-to-${o.exerciseId}',
              onTap: () => Navigator.of(ctx).pop(o),
            ),
          KRow(
            lead: const KLeadIcon(KIcons.magnifyingGlass),
            title: 'Another exercise',
            chevron: true,
            semanticsId: 'swap-to-other',
            onTap: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (!mounted || picked == null) return;
    ExerciseRef? to;
    if (picked is ExerciseRef) {
      to = picked;
    } else {
      final ex = await TrainRoutes.exercises(context, pick: true);
      if (ex == null || !mounted) return;
      to = ExerciseRef(exerciseId: ex.id, exerciseName: ex.displayName);
    }
    HapticFeedback.selectionClick();
    final before = await _cubit.swapExercise(e.id, to);
    if (before == null || !mounted) return;
    showKToast(
      context,
      'Swapped to ${to.exerciseName}',
      actionLabel: 'Undo',
      onAction: () => _cubit.restore(before),
    );
  }

  List<ReorderEntry> _reorderEntries(Workout w) => [
    for (final e in w.exercises)
      ReorderEntry(
        exerciseId: e.exerciseId,
        title: e.exerciseName,
        detail: _setsDetail(e),
      ),
  ];

  static String _setsDetail(WorkoutExercise e) {
    final n = e.workingSlots.length;
    final done = e.sets.where((s) => s.done && !s.isWarmup).length;
    final sets = '$n ${n == 1 ? 'set' : 'sets'}';
    return done == 0 ? sets : '$done of $sets done';
  }

  Future<void> _removeExercise(WorkoutExercise e, int index) async {
    await _cubit.removeExercise(e.id);
    if (!mounted) return;
    showKToast(
      context,
      'Removed ${e.exerciseName}',
      actionLabel: 'Undo',
      onAction: () => _restoreExercise(e, index),
    );
  }

  /// The cubit only appends, so Undo adds the exercise again, replays its
  /// sets and moves it back.
  Future<void> _restoreExercise(WorkoutExercise e, int index) async {
    final ex =
        await _repo.exerciseById(e.exerciseId) ??
        Exercise(
          id: e.exerciseId,
          name: e.exerciseName,
          bodyPart: '',
          equipment: '',
        );
    await _cubit.addExercise(ex, sets: 0);
    final list = _cubit.state.workout!.exercises;
    final added = list.last;
    await _restoreSets(added.id, e.sets);
    if (index < list.length - 1) {
      await _cubit.moveExercise(list.length - 1, index);
    }
  }

  Future<void> _restoreSets(String weId, List<WorkoutSet> sets) async {
    final wasResting = _cubit.state.restEndsAt != null;
    for (final s in sets) {
      await _cubit.addSet(weId, warmup: s.isWarmup);
      final ex = _cubit.state.workout!.exercises.firstWhere(
        (x) => x.id == weId,
      );
      final group = s.isWarmup ? ex.warmups : ex.workingSlots;
      final fresh = group.last;
      if (s.weightKg != null || s.reps != null) {
        await _cubit.updateSet(
          weId,
          fresh.id,
          weightKg: s.weightKg,
          reps: s.reps,
        );
      }
      if (s.clipId != null) await _cubit.attachClip(weId, fresh.id, s.clipId);
      if (s.done) await _cubit.toggleDone(weId, fresh.id);
    }
    if (!wasResting) _cubit.skipRest();
  }

  void _removeSet(WorkoutExercise e, WorkoutSet s) {
    _cubit.removeSet(e.id, s.id);
    showKToast(
      context,
      s.isWarmup ? 'Warm-up set removed' : 'Set removed',
      actionLabel: 'Undo',
      onAction: () => _restoreSets(e.id, [s]),
    );
  }

  void _toggle(Workout w, WorkoutExercise e, WorkoutSet s) {
    if (!s.done) {
      final last = _lastTime(w, e, s);
      final hasWeight = s.weightKg != null || last != null;
      final hasReps = s.reps != null || last != null;
      if (!hasWeight || !hasReps) {
        showKToast(context, 'Enter kg and reps first');
        return;
      }
    }
    _cubit.toggleDone(e.id, s.id);
  }

  /// Records a clip for the set, or plays the one it has.
  void _onClip(Workout w, WorkoutExercise e, WorkoutSet s, String name) {
    final clip = s.clipId == null ? null : _repo.clip(s.clipId!);
    final title = '${e.exerciseName}, ${name.toLowerCase()}';
    if (clip != null) {
      ClipRoutes.play(context, clip.id, title: title);
      return;
    }
    final figures = s.weightKg != null && s.reps != null
        ? ', ${KFormat.set(s.weightKg!, s.reps!)}'
        : '';
    ClipRoutes.record(
      context,
      ClipTarget(
        workoutId: w.id,
        workoutExerciseId: e.id,
        setId: s.id,
        exerciseId: e.exerciseId,
        title: title,
        detail: '$name$figures',
      ),
    );
  }

  // ---- Build -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
      child: BlocBuilder<ActiveWorkoutCubit, ActiveWorkoutState>(
        bloc: _cubit,
        buildWhen: (a, b) => a.workout != b.workout,
        builder: (context, state) {
          final w = state.workout;
          return KPage(
            topBar: KTopBar(
              backIcon: KIcons.caretDown,
              backLabel: 'Minimise',
              onBack: () => Navigator.of(context).maybePop(),
              action: w == null
                  ? null
                  : Transform.translate(
                      offset: const Offset(-KSpace.s5, 0),
                      child: KButton(
                        'Finish',
                        small: true,
                        semanticsId: 'workout-finish',
                        onPressed: _finish,
                      ),
                    ),
            ),
            children: [
              if (w != null) _Header(w: w, onRename: _rename, cubit: _cubit),
              if (w != null && w.exercises.isEmpty)
                const KEmptyState(
                  title: 'Add the first exercise.',
                  text: 'Pick it from the library, then log your sets.',
                ),
              if (w != null && w.exercises.isNotEmpty)
                KCascade(
                  gap: KLayout.section,
                  children: [
                    for (var i = 0; i < w.exercises.length; i++)
                      _ExerciseBlock(
                        key: ValueKey(w.exercises[i].id),
                        workout: w,
                        exercise: w.exercises[i],
                        onOpen: () => TrainRoutes.exercise(
                          context,
                          w.exercises[i].exerciseId,
                        ),
                        onOptions: () => _options(w, w.exercises[i], i),
                        index: i,
                        reorderEntries: _reorderEntries(w),
                        onReorder: (from, to) {
                          if (from == to) return;
                          _cubit.moveExercise(from, to);
                        },
                        onSwap:
                            _cubit.plannedFor(w.exercises[i]) == null ||
                                _cubit
                                        .plannedFor(w.exercises[i])!
                                        .options
                                        .length <
                                    2
                            ? null
                            : () => _swap(w.exercises[i]),
                        lastTime: (s) => _lastTime(w, w.exercises[i], s),
                        onToggle: (s) => _toggle(w, w.exercises[i], s),
                        onRemoveSet: (s) => _removeSet(w.exercises[i], s),
                        onClip: (s, name) =>
                            _onClip(w, w.exercises[i], s, name),
                        cubit: _cubit,
                        repo: _repo,
                      ),
                  ],
                ),
              if (w != null)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    KButton.tonal(
                      'Add exercise',
                      icon: KIcons.plus,
                      block: true,
                      semanticsId: 'workout-add-exercise',
                      onPressed: _addExercise,
                    ),
                    const SizedBox(height: KSpace.s4),
                    Text(
                      'Exercise images © Gym visual',
                      style: KType.caption.copyWith(color: context.k.ink2),
                    ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final Workout w;
  final VoidCallback onRename;
  final ActiveWorkoutCubit cubit;

  const _Header({required this.w, required this.onRename, required this.cubit});

  @override
  Widget build(BuildContext context) {
    final n = w.exercises.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          identifier: 'workout-rename',
          label: 'Rename workout, ${w.name}',
          excludeSemantics: true,
          child: KPressable(
            onTap: onRename,
            child: Align(
              alignment: Alignment.centerLeft,
              child: KScreenTitle(
                w.name,
                label: n == 0
                    ? 'No exercises yet'
                    : '$n ${n == 1 ? 'exercise' : 'exercises'}',
              ),
            ),
          ),
        ),
        const SizedBox(height: KSpace.s4),
        BlocBuilder<ActiveWorkoutCubit, ActiveWorkoutState>(
          bloc: cubit,
          builder: (context, s) => KStat(
            label: 'Workout time',
            value: WorkoutFormat.clock(DateTime.now().difference(w.startedAt)),
            style: KType.numXl,
          ),
        ),
        BlocBuilder<ActiveWorkoutCubit, ActiveWorkoutState>(
          bloc: cubit,
          buildWhen: (a, b) =>
              (a.restLeft == null) != (b.restLeft == null) ||
              (b.restLeft != null) ||
              a.restEndsAt != b.restEndsAt,
          builder: (context, s) {
            final left = s.restLeft;
            return AnimatedSize(
              duration: context.reduceMotion ? Duration.zero : KMotion.sheet,
              curve: KMotion.growCurve,
              alignment: Alignment.topCenter,
              child: left == null
                  ? const SizedBox(width: double.infinity)
                  : Padding(
                      padding: const EdgeInsets.only(top: KSpace.s4),
                      child: _RestRow(left: left, cubit: cubit),
                    ),
            );
          },
        ),
      ],
    );
  }
}

class _RestRow extends StatelessWidget {
  final Duration left;
  final ActiveWorkoutCubit cubit;

  const _RestRow({required this.left, required this.cubit});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final line = BorderSide(color: k.line, width: KLayout.hairline);
    return Container(
      constraints: const BoxConstraints(minHeight: KSize.tapMin),
      decoration: BoxDecoration(
        border: Border(top: line, bottom: line),
      ),
      child: Row(
        children: [
          Icon(KIcons.timer, size: 20, color: k.ink),
          const SizedBox(width: KSpace.s2),
          Text('Rest', style: KType.callout.copyWith(color: k.ink)),
          const SizedBox(width: KSpace.s2),
          Semantics(
            label: 'Rest ${left.inSeconds} seconds left',
            excludeSemantics: true,
            child: Text(
              WorkoutFormat.clock(left),
              style: KType.numSm.copyWith(color: k.ink),
            ),
          ),
          const Spacer(),
          KButton.ghost(
            '+30 s',
            small: true,
            semanticsId: 'rest-add',
            onPressed: () => cubit.addRest(const Duration(seconds: 30)),
          ),
          Transform.translate(
            offset: const Offset(KSpace.s3, 0),
            child: KButton.ghost(
              'Skip',
              small: true,
              semanticsId: 'rest-skip',
              onPressed: cubit.skipRest,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExerciseBlock extends StatelessWidget {
  final Workout workout;
  final WorkoutExercise exercise;
  final VoidCallback onOpen;
  final VoidCallback onOptions;
  final int index;
  final List<ReorderEntry> reorderEntries;
  final void Function(int from, int to) onReorder;

  /// Null when the exercise has no substitutes (Swap is still in options).
  final VoidCallback? onSwap;
  final SetFigure? Function(WorkoutSet) lastTime;
  final void Function(WorkoutSet) onToggle;
  final void Function(WorkoutSet) onRemoveSet;
  final void Function(WorkoutSet, String) onClip;
  final ActiveWorkoutCubit cubit;
  final TrainRepository repo;

  const _ExerciseBlock({
    super.key,
    required this.workout,
    required this.exercise,
    required this.onOpen,
    required this.onOptions,
    required this.index,
    required this.reorderEntries,
    required this.onReorder,
    required this.onSwap,
    required this.lastTime,
    required this.onToggle,
    required this.onRemoveSet,
    required this.onClip,
    required this.cubit,
    required this.repo,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final e = exercise;
    final ordered = [...e.warmups, ...e.workingSlots];
    var n = 0;
    final rows = <Widget>[];
    for (final s in ordered) {
      if (!s.isWarmup) n++;
      final last = lastTime(s);
      final name = s.isWarmup ? 'Warm-up set' : 'Set $n';
      final clip = s.clipId == null ? null : repo.clip(s.clipId!);
      rows.add(
        Dismissible(
          key: ValueKey('set-${s.id}'),
          direction: DismissDirection.endToStart,
          onDismissed: (_) => onRemoveSet(s),
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: KSpace.s4),
            decoration: BoxDecoration(
              color: k.overSoft,
              borderRadius: BorderRadius.circular(KRadius.md),
            ),
            child: Icon(KIcons.trash, color: k.over),
          ),
          child: Container(
            color: k.bg,
            child: KSetRow(
              label: s.isWarmup ? 'W' : '$n',
              warmup: s.isWarmup,
              done: s.done,
              lastWeight: last?.weightKg,
              lastReps: last?.reps,
              weight: s.weightKg,
              reps: s.reps,
              semanticsLabel: name,
              semanticsId: 'set-${s.id}',
              onWeightChanged: (v) {
                if (v != null) cubit.updateSet(e.id, s.id, weightKg: v);
              },
              onRepsChanged: (v) {
                if (v != null) cubit.updateSet(e.id, s.id, reps: v);
              },
              onToggle: () => onToggle(s),
              clip: ClipBusy(
                clipId: clip?.id,
                builder: (busy) => KClip(
                  busy: busy,
                  seconds: clip == null
                      ? null
                      : (clip.durationMs / 1000).round(),
                  label: clip == null
                      ? 'Record ${e.exerciseName}, ${name.toLowerCase()}'
                      : 'Play clip, ${KClip.format((clip.durationMs / 1000).round())}',
                  semanticsId: 'set-${s.id}-clip',
                  image: clip == null ? null : ClipThumb(clip.id),
                  onTap: () => onClip(s, name),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExerciseReorderHold(
          index: index,
          entries: reorderEntries,
          onReorder: onReorder,
          child: Row(
            children: [
              if (reorderEntries.length > 1)
                Semantics(
                  label: 'Hold to reorder',
                  child: Padding(
                    padding: const EdgeInsets.only(right: KSpace.s2),
                    child: Icon(
                      KIcons.dotsSixVertical,
                      size: 20,
                      color: k.ink3,
                    ),
                  ),
                ),
              Expanded(
                child: Semantics(
                  button: true,
                  identifier: 'exercise-open-${e.id}',
                  label: '${e.exerciseName}: history and how to do it',
                  excludeSemantics: true,
                  child: KPressable(
                    onTap: onOpen,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: KSize.tapMin,
                      ),
                      child: Row(
                        children: [
                          WorkoutStill(e.exerciseId),
                          const SizedBox(width: KSpace.s3),
                          Flexible(
                            child: Text(
                              e.exerciseName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KType.headline.copyWith(color: k.ink),
                            ),
                          ),
                          const SizedBox(width: KSpace.s3),
                          Icon(KIcons.caretRight, size: 16, color: k.ink),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (onSwap != null)
                KIconButton(
                  icon: KIcons.arrowsLeftRight,
                  label: 'Swap ${e.exerciseName}',
                  small: true,
                  semanticsId: 'exercise-swap-${e.id}',
                  onPressed: onSwap,
                ),
              Transform.translate(
                offset: const Offset(KSpace.s2, 0),
                child: KIconButton(
                  icon: KIcons.dotsThree,
                  label: '${e.exerciseName} options',
                  small: true,
                  semanticsId: 'exercise-options-${e.id}',
                  onPressed: onOptions,
                ),
              ),
            ],
          ),
        ),
        Container(
          margin: const EdgeInsets.only(top: KSpace.s2, bottom: KSpace.s2),
          height: KLayout.hairline,
          color: k.line,
        ),
        KSetTable(children: rows),
        const SizedBox(height: KSpace.s2),
        Row(
          children: [
            KButton.ghost(
              'Add set',
              icon: KIcons.plus,
              small: true,
              semanticsId: 'add-set-${e.id}',
              onPressed: () => cubit.addSet(e.id),
            ),
            KButton.ghost(
              'Add warm-up',
              icon: KIcons.plus,
              small: true,
              semanticsId: 'add-warmup-${e.id}',
              onPressed: () => cubit.addSet(e.id, warmup: true),
            ),
          ],
        ),
      ],
    );
  }
}
