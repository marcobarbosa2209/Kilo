import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/features/progress/data/progress_photo_repository.dart';
import 'package:opennutritracker/features/progress/domain/progress_math.dart';
import 'package:opennutritracker/features/progress/presentation/log_weight_sheet.dart';
import 'package:opennutritracker/features/progress/presentation/photos_screen.dart';
import 'package:opennutritracker/features/progress/presentation/progress_ui.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/presentation/train_routes.dart';

/// Everything the tab reads, loaded once and re-aggregated per range.
class _ProgressData {
  final List<WeightLogEntity> weights;
  final List<TrackedDayEntity> days;
  final List<Workout> workouts;
  final double? targetKg;
  final DateTime? lastPhoto;

  const _ProgressData({
    required this.weights,
    required this.days,
    required this.workouts,
    required this.targetKg,
    required this.lastPhoto,
  });

  DateTime? get earliest {
    DateTime? e;
    void see(DateTime d) {
      if (e == null || d.isBefore(e!)) e = d;
    }

    for (final w in weights) {
      see(w.date);
    }
    for (final d in days) {
      if (d.hasConsumed) see(d.day);
    }
    for (final w in workouts) {
      see(w.startedAt);
    }
    return e;
  }
}

/// Kilo: the Progress tab. Weight, calories, macros and training over time.
class ProgressPage extends StatefulWidget {
  const ProgressPage({super.key});

  @override
  State<ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends State<ProgressPage> {
  final _subs = <StreamSubscription<void>>[];
  ProgressRange _range = ProgressRange.month;
  _ProgressData? _data;
  bool _error = false;
  int _reveal = 0;
  int _token = 0;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _subs.add(locator<TodayCubit>().stream.map((_) {}).listen(_changed));
    _subs.add(locator<TrainRepository>().changes.listen(_changed));
    _subs.add(locator<ProgressPhotoRepository>().changes.listen(_changed));
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  /// Data changed elsewhere: refresh quietly, without a skeleton.
  void _changed(void _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    final token = ++_token;
    try {
      await LocalPhoto.warmUp();
      final today = ProgressMath.dateOnly(DateTime.now());
      final weights = await locator<GetWeightLogUsecase>().getAllEntries();
      final days = await locator<GetTrackedDayUsecase>().getTrackedDaysByRange(
        DateTime(2000),
        today.add(const Duration(days: 1)),
      );
      final workouts = locator<TrainRepository>().finishedWorkouts();
      double? target;
      try {
        target = (await locator<GetUserUsecase>().getUserData()).targetWeightKg;
      } catch (_) {}
      final photo = locator<ProgressPhotoRepository>().latest();
      if (!mounted || token != _token) return;
      setState(() {
        _data = _ProgressData(
          weights: weights,
          days: days,
          workouts: workouts,
          targetKg: target,
          lastPhoto: photo?.takenOn,
        );
        _error = false;
      });
    } catch (_) {
      if (!mounted || token != _token) return;
      // A quiet refresh that fails keeps what is on screen.
      if (_data == null) setState(() => _error = true);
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

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final data = _data;
    final Widget body;
    if (_error) {
      body = KErrorState(
        title: 'Progress could not be loaded',
        text:
            'Your weight, food and workouts are on this phone and were not '
            'changed. Try again; if it keeps failing, restart Kilo.',
        onRetry: _retry,
      );
    } else if (data != null) {
      body = _Sections(
        key: ValueKey('sections-$_reveal'),
        data: data,
        range: _range,
        reveal: '$_reveal-${_range.name}',
      );
    } else {
      body = const SizedBox.shrink();
    }
    return Semantics(
      identifier: 'progress-page',
      container: true,
      child: KPage(
        children: [
          Text('Progress', style: KType.titleLg.copyWith(color: k.ink)),
          KSegmented<ProgressRange>(
            semanticsId: 'progress-range',
            options: [for (final r in ProgressRange.values) (r, r.label)],
            selected: _range,
            onChanged: (r) => setState(() => _range = r),
          ),
          KLoadSwitch(
            loading: data == null && !_error,
            skeleton: const _ProgressSkeleton(),
            child: body,
          ),
        ],
      ),
    );
  }
}

class _Sections extends StatelessWidget {
  final _ProgressData data;
  final ProgressRange range;
  final String reveal;

  const _Sections({
    super.key,
    required this.data,
    required this.range,
    required this.reveal,
  });

  @override
  Widget build(BuildContext context) {
    final today = ProgressMath.dateOnly(DateTime.now());
    final start = ProgressMath.rangeStart(range, today, data.earliest);
    return KCascade(
      revealKey: reveal,
      gap: KLayout.section,
      children: [
        _WeightSection(data: data, range: range, start: start, end: today),
        _CaloriesSection(data: data, range: range, start: start, end: today),
        _TrainingSection(data: data, range: range, start: start, end: today),
        _LinksSection(lastPhoto: data.lastPhoto),
      ],
    );
  }
}

String _rangeWords(ProgressRange r) => switch (r) {
  ProgressRange.week => 'in 7 days',
  ProgressRange.month => 'in 30 days',
  ProgressRange.quarter => 'in 90 days',
  ProgressRange.all => 'in total',
};

class _WeightSection extends StatelessWidget {
  final _ProgressData data;
  final ProgressRange range;
  final DateTime start;
  final DateTime end;

  const _WeightSection({
    required this.data,
    required this.range,
    required this.start,
    required this.end,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final w = ProgressMath.weight(data.weights, start, end);
    final latest = w.latest;
    final logButton = KButton.tonal(
      'Log',
      icon: KIcons.plus,
      small: true,
      semanticsId: 'progress-log-weight',
      onPressed: () => showLogWeightSheet(context),
    );
    if (latest == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const KSectionHead('Weight'),
          KEmptyState(
            title: 'No weight yet',
            text: 'Log your weight to see the trend.',
            button: KButton.tonal(
              'Log weight',
              icon: KIcons.plus,
              semanticsId: 'progress-log-weight-empty',
              onPressed: () => showLogWeightSheet(context),
            ),
          ),
        ],
      );
    }
    final change = w.change;
    final changeText = change == null
        ? 'Log again to see the change ${_rangeWords(range)}'
        : change.abs() < 0.05
        ? 'No change ${_rangeWords(range)}'
        : '${change < 0 ? 'Down' : 'Up'} ${KFormat.kg(change.abs())} '
              '${_rangeWords(range)}';
    final target = data.targetKg;
    final toGo = target == null ? null : latest.weightKg - target;
    final span = end.difference(start).inDays;
    final values = [for (final e in w.inRange) e.weightKg];
    final xs = [
      for (final e in w.inRange)
        span <= 0
            ? 1.0
            : ProgressMath.dateOnly(e.date).difference(start).inDays / span,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KSectionHead('Weight', trailing: logButton),
        const SizedBox(height: KSpace.s4),
        KStat(
          label: 'Latest',
          value: KFormat.decimal(latest.weightKg),
          unit: 'kg',
          sub: toGo == null
              ? changeText
              : toGo.abs() < 0.05
              ? 'At your goal of ${KFormat.kg(target!)}'
              : '${KFormat.kg(toGo.abs())} to your goal of '
                    '${KFormat.kg(target!)}',
        ),
        if (toGo != null)
          Text(changeText, style: KType.callout.copyWith(color: k.ink2)),
        const SizedBox(height: KSpace.s4),
        if (values.isEmpty)
          Text(
            'No weight logged ${_rangeWords(range)}.',
            style: KType.callout.copyWith(color: k.ink2),
          )
        else
          KLineChart(
            values: values,
            xs: xs,
            goal: target,
            goalLabel: target == null ? null : 'Goal ${KFormat.kg(target)}',
            firstLabel: ProgressUi.day(start),
            lastLabel: ProgressUi.day(end),
            semanticsId: 'progress-weight-chart',
            semanticsLabel:
                'Weight over ${_rangeWords(range).substring(3)}: '
                '${KFormat.kg(values.first)} to ${KFormat.kg(values.last)}, '
                '${values.length} ${values.length == 1 ? 'reading' : 'readings'}.',
          ),
      ],
    );
  }
}

class _CaloriesSection extends StatelessWidget {
  final _ProgressData data;
  final ProgressRange range;
  final DateTime start;
  final DateTime end;

  const _CaloriesSection({
    required this.data,
    required this.range,
    required this.start,
    required this.end,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final c = ProgressMath.calories(data.days, start, end);
    if (c.average == null) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KSectionHead('Calories'),
          KEmptyState(
            title: 'No food logged',
            text: 'Log meals and your daily average appears here.',
          ),
        ],
      );
    }
    final m = ProgressMath.macros(data.days, start, end);
    final goal = c.goal;
    final per = switch (c.bucketDays) {
      1 => 'day',
      7 => 'week',
      _ => 'month',
    };
    final first = c.buckets.first.start;
    final last = c.buckets.last.start;
    final macroRows = <Widget>[
      for (final (macro, eaten, g) in [
        (KMacro.carbs, m.carbs, m.carbsGoal),
        (KMacro.protein, m.protein, m.proteinGoal),
        (KMacro.fat, m.fat, m.fatGoal),
      ])
        if (eaten != null && g != null)
          KMacroBar(name: macro.label, eaten: eaten, goal: g, macro: macro),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const KSectionHead('Calories'),
        const SizedBox(height: KSpace.s4),
        KBarChart(
          values: [for (final b in c.buckets) b.value],
          goal: goal,
          goalLabel: goal == null ? null : 'Goal ${KFormat.integer(goal)}',
          firstLabel: ProgressUi.day(first),
          lastLabel: ProgressUi.day(last),
          semanticsId: 'progress-calories-chart',
          semanticsLabel:
              'Calories eaten per $per, ${c.buckets.length} bars. '
              'Average ${KFormat.kcal(c.average!)}'
              '${goal == null ? '' : ', goal ${KFormat.kcal(goal)}'}.',
        ),
        const SizedBox(height: KSpace.s4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: KStat(
                label: 'Average',
                value: KFormat.integer(c.average!),
                unit: 'kcal',
                style: KType.numLg,
                sub: goal == null
                    ? null
                    : 'per day, goal ${KFormat.integer(goal)}',
              ),
            ),
            Expanded(
              child: KStat(
                label: 'On goal',
                value: '${c.daysOnGoal}',
                unit:
                    'of ${c.trackedDays} '
                    '${c.trackedDays == 1 ? 'day' : 'days'}',
                style: KType.numLg,
              ),
            ),
          ],
        ),
        if (macroRows.isNotEmpty) ...[
          const SizedBox(height: KSpace.s6),
          Text(
            'Macros, average per day',
            style: KType.callout.copyWith(color: k.ink2),
          ),
          const SizedBox(height: KSpace.s3),
          for (var i = 0; i < macroRows.length; i++) ...[
            if (i > 0) const SizedBox(height: KSpace.s4),
            macroRows[i],
          ],
        ],
      ],
    );
  }
}

class _TrainingSection extends StatelessWidget {
  final _ProgressData data;
  final ProgressRange range;
  final DateTime start;
  final DateTime end;

  const _TrainingSection({
    required this.data,
    required this.range,
    required this.start,
    required this.end,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final t = ProgressMath.training(data.workouts, start, end);
    if (t.workouts == 0) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KSectionHead('Training'),
          KEmptyState(
            title: 'No workouts',
            text: 'Finished workouts add up to the weight lifted per week.',
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const KSectionHead('Training'),
        const SizedBox(height: KSpace.s4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: KStat(
                label: 'Workouts',
                value: '${t.workouts}',
                unit: _rangeWords(range),
                style: KType.numLg,
              ),
            ),
            Expanded(
              child: KStat(
                label: 'Lifted',
                value: KFormat.integer(t.volume),
                unit: 'kg',
                style: KType.numLg,
              ),
            ),
          ],
        ),
        const SizedBox(height: KSpace.s4),
        Text(
          'Weight lifted per week',
          style: KType.callout.copyWith(color: k.ink2),
        ),
        const SizedBox(height: KSpace.s2),
        KBarChart(
          values: [for (final b in t.weeks) b.value],
          firstLabel: ProgressUi.day(t.weeks.first.start),
          lastLabel: ProgressUi.day(t.weeks.last.start),
          semanticsId: 'progress-training-chart',
          semanticsLabel:
              'Weight lifted per week, ${t.weeks.length} weeks. '
              'Total ${KFormat.kg(t.volume)}.',
        ),
      ],
    );
  }
}

class _LinksSection extends StatelessWidget {
  final DateTime? lastPhoto;
  const _LinksSection({required this.lastPhoto});

  @override
  Widget build(BuildContext context) {
    return KList(
      topRule: true,
      children: [
        KRow(
          lead: const KLeadIcon(KIcons.images),
          title: 'Photos',
          sub: lastPhoto == null
              ? 'No photos yet'
              : 'Last added ${ProgressUi.day(lastPhoto!)}',
          chevron: true,
          semanticsId: 'progress-photos',
          onTap: () => PhotosScreen.open(context),
        ),
        KRow(
          lead: const KLeadIcon(KIcons.barbell),
          title: 'Exercises',
          sub: 'See each lift over time',
          chevron: true,
          semanticsId: 'progress-exercises',
          onTap: () => TrainRoutes.exercises(context),
        ),
      ],
    );
  }
}

class _ProgressSkeleton extends StatelessWidget {
  const _ProgressSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KSkeleton.line(width: 80, height: 20),
        SizedBox(height: KSpace.s4),
        KSkeleton.line(width: 60),
        SizedBox(height: KSpace.s2),
        KSkeleton(width: 160, height: 64),
        SizedBox(height: KSpace.s4),
        KSkeleton(height: 120, radius: KRadius.md),
        SizedBox(height: KLayout.section),
        KSkeleton.line(width: 90, height: 20),
        SizedBox(height: KSpace.s4),
        KSkeleton(height: 140, radius: KRadius.md),
        SizedBox(height: KLayout.section),
        KSkeleton.line(width: 90, height: 20),
        SizedBox(height: KSpace.s4),
        KSkeleton(height: 120, radius: KRadius.md),
      ],
    );
  }
}
