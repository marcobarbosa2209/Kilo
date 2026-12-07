import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/domain/workout_math.dart';
import 'package:opennutritracker/features/train/presentation/bloc/active_workout_cubit.dart';
import 'package:opennutritracker/features/train/presentation/train_routes.dart';
import 'package:opennutritracker/features/train/presentation/train_ui.dart';

class _TrainData {
  final List<Routine> routines;
  final List<Workout> finished;
  final int exerciseCount;

  const _TrainData(this.routines, this.finished, this.exerciseCount);
}

/// Kilo: the Train tab. Start a workout, routines, history, the exercise
/// library and cardio.
class TrainPage extends StatefulWidget {
  const TrainPage({super.key});

  @override
  State<TrainPage> createState() => _TrainPageState();
}

class _TrainPageState extends State<TrainPage> {
  static const _historyCount = 3;

  final _repo = locator<TrainRepository>();
  final _active = locator<ActiveWorkoutCubit>();
  StreamSubscription<void>? _sub;
  _TrainData? _data;
  bool _error = false;
  int _reveal = 0;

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
      final library = await _repo.allExercises();
      final data = _TrainData(
        _repo.routines(),
        _repo.finishedWorkouts(),
        library.length,
      );
      if (!mounted) return;
      setState(() {
        _data = data;
        _error = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = true);
    }
  }

  void _retry() {
    setState(() {
      _error = false;
      _data = null;
      _reveal++;
    });
    _load();
  }

  Future<void> _startEmpty() async {
    await _active.start();
    if (mounted) await TrainRoutes.workout(context);
  }

  @override
  Widget build(BuildContext context) {
    final title = Text(
      'Train',
      style: KType.titleLg.copyWith(color: context.k.ink),
    );
    final data = _data;
    final Widget body;
    if (data != null) {
      body = KCascade(
        key: ValueKey(_reveal),
        gap: KLayout.section,
        children: _sections(data),
      );
    } else if (_error) {
      body = KErrorState(
        title: 'Training could not be loaded',
        text:
            'Your routines and workouts are on this phone and were not '
            'changed. Try again; if it keeps failing, restart Kilo.',
        onRetry: _retry,
      );
    } else {
      body = const SizedBox.shrink();
    }
    return KPage(
      children: [
        title,
        _StartButton(onStart: _startEmpty, cubit: _active),
        KLoadSwitch(
          loading: _data == null && !_error,
          skeleton: const _TrainSkeleton(),
          child: body,
        ),
      ],
    );
  }

  List<Widget> _sections(_TrainData d) {
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KSectionHead(
            'Routines',
            trailing: Transform.translate(
              offset: const Offset(KSpace.s3, 0),
              child: KButton.ghost(
                'New',
                icon: KIcons.plus,
                small: true,
                semanticsId: 'train-new-routine',
                onPressed: () => TrainRoutes.routineEdit(context),
              ),
            ),
          ),
          if (d.routines.isEmpty)
            KEmptyState(
              title: 'No routines yet',
              text:
                  'A routine lists the exercises and sets of a session, so '
                  'you can start it in one tap.',
              button: KButton.tonal(
                'Create routine',
                icon: KIcons.plus,
                semanticsId: 'train-create-routine',
                onPressed: () => TrainRoutes.routineEdit(context),
              ),
            )
          else
            KList(
              children: [
                for (final r in d.routines) _routineRow(r, d.finished),
              ],
            ),
        ],
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const KSectionHead('History'),
          if (d.finished.isEmpty)
            const KEmptyState(
              title: 'No workouts yet',
              text: 'Finished workouts appear here with the weight lifted.',
            )
          else
            KList(
              children: [
                for (final w in d.finished.take(_historyCount))
                  KRow(
                    title: w.name,
                    sub: TrainUi.dayAndDuration(w),
                    trailing: KRowValue(
                      KFormat.integer(WorkoutMath.workoutVolume(w)),
                      unit: 'kg',
                    ),
                    semanticsId: 'train-history-${w.id}',
                    onTap: () => TrainRoutes.summary(context, w.id),
                  ),
              ],
            ),
        ],
      ),
      KList(
        topRule: true,
        children: [
          KRow(
            lead: const KLeadIcon(KIcons.books),
            title: 'Exercise library',
            sub: '${KFormat.integer(d.exerciseCount)} exercises',
            chevron: true,
            semanticsId: 'train-library',
            onTap: () => TrainRoutes.exercises(context),
          ),
          KRow(
            lead: const KLeadIcon(KIcons.personSimpleRun),
            title: 'Log cardio',
            sub: 'Running, cycling, rowing and more',
            chevron: true,
            semanticsId: 'train-cardio',
            onTap: () => TrainRoutes.cardio(context),
          ),
        ],
      ),
    ];
  }

  Widget _routineRow(Routine r, List<Workout> finished) {
    final last = TrainUi.workoutsOf(r.id, finished).firstOrNull;
    final n = r.exercises.length;
    final count = '$n ${n == 1 ? 'exercise' : 'exercises'}';
    return KRow(
      title: r.name,
      sub: last == null
          ? count
          : '$count. Last time ${TrainUi.shortDay(last.startedAt)}',
      chevron: true,
      semanticsId: 'train-routine-${r.id}',
      onTap: () => TrainRoutes.routine(context, r.id),
    );
  }
}

/// "Start empty workout", or "Resume workout" with its name and time while
/// one is in progress. The one primary button of the screen.
class _StartButton extends StatelessWidget {
  final VoidCallback onStart;
  final ActiveWorkoutCubit cubit;

  const _StartButton({required this.onStart, required this.cubit});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ActiveWorkoutCubit, ActiveWorkoutState>(
      bloc: cubit,
      builder: (context, state) {
        final w = state.workout;
        if (w == null) {
          return KButton(
            'Start empty workout',
            icon: KIcons.plus,
            block: true,
            semanticsId: 'train-start-empty',
            onPressed: onStart,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KButton(
              'Resume workout',
              icon: KIcons.play,
              block: true,
              semanticsId: 'train-resume',
              onPressed: () => TrainRoutes.workout(context),
            ),
            const SizedBox(height: KSpace.s2),
            Text(
              '${w.name}, ${TrainUi.elapsed(w.duration)}',
              style: KType.callout.copyWith(color: context.k.ink2),
            ),
          ],
        );
      },
    );
  }
}

class _TrainSkeleton extends StatelessWidget {
  const _TrainSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const KSkeleton.line(width: 90, height: 20),
        const SizedBox(height: KSpace.s4),
        for (var i = 0; i < 3; i++)
          const KSkeletonRow(lead: false, titleWidth: 120),
        const SizedBox(height: KLayout.section),
        const KSkeleton.line(width: 80, height: 20),
        const SizedBox(height: KSpace.s4),
        for (var i = 0; i < 3; i++)
          const KSkeletonRow(lead: false, titleWidth: 140),
      ],
    );
  }
}
