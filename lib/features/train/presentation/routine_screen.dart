import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/presentation/bloc/active_workout_cubit.dart';
import 'package:opennutritracker/features/train/presentation/train_routes.dart';
import 'package:opennutritracker/features/train/presentation/train_ui.dart';

class _RoutineData {
  final Routine routine;
  final List<Workout> finished;
  final Map<String, Exercise?> exercises;

  const _RoutineData(this.routine, this.finished, this.exercises);
}

/// Kilo: one routine before starting it: its exercises with what was done
/// last time.
class RoutineScreen extends StatefulWidget {
  final String routineId;

  const RoutineScreen({super.key, required this.routineId});

  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends State<RoutineScreen> {
  final _repo = locator<TrainRepository>();
  StreamSubscription<void>? _sub;
  _RoutineData? _data;
  bool _error = false;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _sub = _repo.changes.listen((_) => _load());
    _load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final routine = _repo
          .routines()
          .where((r) => r.id == widget.routineId)
          .firstOrNull;
      if (routine == null) {
        // Deleted from the editor: nothing left to show.
        if (mounted) Navigator.of(context).maybePop();
        return;
      }
      final exercises = <String, Exercise?>{
        for (final e in routine.exercises)
          e.exerciseId: await _repo.exerciseById(e.exerciseId),
      };
      if (!mounted) return;
      setState(() {
        _data = _RoutineData(routine, _repo.finishedWorkouts(), exercises);
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _start(Routine routine) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      await locator<ActiveWorkoutCubit>().start(routine: routine);
      if (mounted) await TrainRoutes.workout(context);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final routine = data?.routine;
    final last = data == null
        ? null
        : TrainUi.workoutsOf(data.routine.id, data.finished).firstOrNull;
    return KPage(
      topBar: KTopBar(
        action: routine == null
            ? null
            : KButton.ghost(
                'Edit',
                semanticsId: 'routine-edit',
                onPressed: () =>
                    TrainRoutes.routineEdit(context, routine: routine),
              ),
      ),
      actionBar: routine == null
          ? null
          : KActionBar(
              children: [
                KButton(
                  'Start workout',
                  icon: KIcons.play,
                  block: true,
                  semanticsId: 'routine-start',
                  onPressed: _starting ? null : () => _start(routine),
                ),
              ],
            ),
      children: [
        if (routine != null)
          KScreenTitle(
            routine.name,
            label: last == null
                ? null
                : 'Last time ${TrainUi.dayAndDuration(last)}',
          )
        else
          const KSkeleton.line(width: 120, height: 26),
        if (_error && data == null)
          KErrorState(
            title: 'This routine could not be loaded',
            text:
                'Your routine is on this phone and was not changed. '
                'Try again.',
            onRetry: () {
              setState(() => _error = false);
              _load();
            },
          )
        else
          KLoadSwitch(
            loading: data == null,
            skeleton: Column(
              children: [
                for (var i = 0; i < 4; i++) const KSkeletonRow(titleWidth: 180),
              ],
            ),
            child: data == null
                ? const SizedBox.shrink()
                : KCascade(gap: KSpace.s5, children: _content(data)),
          ),
      ],
    );
  }

  List<Widget> _content(_RoutineData d) {
    final k = context.k;
    if (d.routine.exercises.isEmpty) {
      return [
        KEmptyState(
          title: 'No exercises yet',
          text: 'Add the exercises of this routine to start it.',
          button: KButton.tonal(
            'Add exercise',
            icon: KIcons.plus,
            onPressed: () =>
                TrainRoutes.routineEdit(context, routine: d.routine),
          ),
        ),
      ];
    }
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const KSectionHead('Exercises'),
          KList(
            children: [
              for (final re in d.routine.exercises)
                KRow(
                  lead: KExerciseThumb(
                    image: TrainUi.still(d.exercises[re.exerciseId]),
                  ),
                  title: re.exerciseName,
                  titleMaxLines: 2,
                  subWidget: _subLine(re, d.finished),
                  semanticsId: 'routine-exercise-${re.exerciseId}',
                  onTap: () => TrainRoutes.exercise(context, re.exerciseId),
                ),
            ],
          ),
        ],
      ),
      Text(
        'Exercise images © Gym visual',
        style: KType.caption.copyWith(color: k.ink2),
      ),
    ];
  }

  Widget _subLine(RoutineExercise re, List<Workout> finished) {
    final k = context.k;
    final sets = TrainUi.lastSets(re.exerciseId, finished);
    final base = TrainUi.setsLine(re.sets, re.warmupSets);
    final label = KType.label.copyWith(color: k.ink2);
    final main = sets.isEmpty
        ? Text(base, style: label)
        : Text.rich(
            TextSpan(
              style: label,
              children: [
                TextSpan(text: '$base. Last time '),
                TextSpan(
                  text: [
                    for (final s in sets) KFormat.set(s.weightKg, s.reps),
                  ].join(', '),
                  style: KType.numXs.copyWith(color: k.ink3),
                ),
              ],
            ),
          );
    if (re.substitutes.isEmpty) return main;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        main,
        Text(
          'Or ${re.substitutes.map((x) => x.exerciseName).join(', ')}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: label,
        ),
      ],
    );
  }
}
