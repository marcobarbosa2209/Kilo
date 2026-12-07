import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/clips/presentation/clip_routes.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/domain/workout_math.dart';
import 'package:opennutritracker/features/train/presentation/exercise_media.dart';

/// Where the exercise GIFs come from (pinned commit of the dataset).
const exerciseGifBase =
    'https://raw.githubusercontent.com/hasaneyldrm/exercises-dataset/'
    '7455efae41b330c265e7cd4b78dfa848e7ce5ebd/videos/';

/// GIFs are downloaded once and kept (no expiry).
final CacheManager exerciseGifCache = CacheManager(
  Config(
    'kiloExerciseGifs',
    stalePeriod: const Duration(days: 36500),
    maxNrOfCacheObjects: 2000,
  ),
);

/// One exercise: the movement, what it trains, his history with it and how
/// to do it.
class ExerciseScreen extends StatefulWidget {
  final String exerciseId;

  const ExerciseScreen({super.key, required this.exerciseId});

  @override
  State<ExerciseScreen> createState() => _ExerciseScreenState();
}

enum _Tab { history, howTo }

class _ExerciseScreenState extends State<ExerciseScreen> {
  final TrainRepository _repo = locator<TrainRepository>();
  StreamSubscription<void>? _sub;
  Exercise? _exercise;
  List<ExerciseSession> _sessions = const []; // newest first
  bool _fav = false;
  bool _loading = true;
  bool _failed = false;
  _Tab _tab = _Tab.history;
  KPlotMode _mode = KPlotMode.weight;
  int? _selected; // index into the chart columns (oldest first)

  @override
  void initState() {
    super.initState();
    _sub = _repo.changes.listen((_) => _load(quiet: true));
    _load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      await LocalPhoto.warmUp();
      final e = await _repo.exerciseById(widget.exerciseId);
      if (e == null) throw StateError('exercise not found');
      final sessions = WorkoutMath.sessionsOf(e.id, _repo.finishedWorkouts());
      if (!mounted) return;
      setState(() {
        _exercise = e;
        _sessions = sessions;
        _fav = _repo.isFavourite(e.id);
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      if (quiet && _exercise != null) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _toggleFav() async {
    final e = _exercise;
    if (e == null) return;
    final before = _fav;
    setState(() => _fav = !before);
    try {
      await _repo.toggleFavourite(e.id);
    } catch (_) {
      if (!mounted) return;
      setState(() => _fav = before);
      showKToast(context, 'Favourite not saved. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _exercise;
    return KPage(
      topBar: KTopBar(
        action: e == null
            ? null
            : KIconButton(
                icon: _fav ? KIconsFill.star : KIcons.star,
                label: _fav ? 'Remove from favourites' : 'Add to favourites',
                semanticsId: 'exercise-favourite',
                onPressed: _toggleFav,
              ),
      ),
      children: [
        if (_failed)
          KErrorState(
            title: 'Could not load this exercise',
            text: 'It did not open. Try again.',
            onRetry: _load,
          )
        else
          KLoadSwitch(
            loading: _loading || e == null,
            skeleton: const _ExerciseSkeleton(),
            child: e == null ? const SizedBox.shrink() : _content(e),
          ),
      ],
    );
  }

  Widget _content(Exercise e) {
    return Semantics(
      identifier: 'exercise-screen',
      explicitChildNodes: true,
      child: KCascade(
        gap: KSpace.s6,
        revealKey: e.id,
        children: [
          KScreenTitle(e.displayName),
          _TopBlock(exercise: e),
          KSegmented<_Tab>(
            semanticsId: 'exercise-tabs',
            options: const [(_Tab.history, 'History'), (_Tab.howTo, 'How to')],
            selected: _tab,
            onChanged: (t) => setState(() => _tab = t),
          ),
          if (_tab == _Tab.history) _history(e) else _howTo(e),
        ],
      ),
    );
  }

  // ---- History -----------------------------------------------------------

  Widget _history(Exercise e) {
    final k = context.k;
    final withSets = [
      for (final s in _sessions)
        if (s.topSet != null) s,
    ];
    if (_sessions.isEmpty || withSets.isEmpty) {
      return const KEmptyState(
        title: 'No workouts with this exercise yet',
        text:
            'Log a set of it in a workout and your top set and a chart of '
            'every set show up here.',
      );
    }
    final chart = WorkoutMath.chartSessions(e.id, _repo.finishedWorkouts());
    final selected = (_selected ?? chart.length - 1).clamp(0, chart.length - 1);
    final columns = _columnsOf(chart);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _topSet(withSets),
        const SizedBox(height: KSpace.s8),
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  chart.length == 1
                      ? 'Last workout'
                      : 'Last ${chart.length} workouts',
                  style: KType.headline.copyWith(color: k.ink),
                ),
              ),
            ),
            SizedBox(
              width: 170,
              child: KSegmented<KPlotMode>(
                semanticsId: 'exercise-plot-mode',
                options: const [
                  (KPlotMode.weight, 'Weight'),
                  (KPlotMode.reps, 'Reps'),
                ],
                selected: _mode,
                onChanged: (m) => setState(() => _mode = m),
              ),
            ),
          ],
        ),
        const SizedBox(height: KSpace.s2),
        Divider(
          height: KLayout.hairline,
          thickness: KLayout.hairline,
          color: k.line,
        ),
        const SizedBox(height: KSpace.s2),
        KPlot(
          semanticsId: 'exercise-plot',
          columns: columns,
          mode: _mode,
          selected: selected,
          onSelect: (i) => setState(() => _selected = i),
        ),
        const SizedBox(height: KSpace.s3),
        _SessionPanel(session: chart[selected], repo: _repo),
        const SizedBox(height: KSpace.s3),
        Text(
          'Every dot is one set. Warm-up sets are listed with the workout but '
          'not plotted. Tap a workout, or drag across the chart, to see its '
          'sets.',
          style: KType.callout.copyWith(color: k.ink2),
        ),
        const SizedBox(height: KSpace.s8),
        const KSectionHead('Workouts', rule: false),
        KList(
          topRule: true,
          children: [
            for (final s in withSets.take(3))
              KRow(
                title: _dayLong(s.workout.startedAt),
                sub: _counts(s),
                trailing: KRowValue(
                  KFormat.set(s.topSet!.weightKg, s.topSet!.reps),
                ),
              ),
          ],
        ),
      ],
    );
  }

  List<KPlotColumn> _columnsOf(List<ExerciseSession> chart) {
    final out = <KPlotColumn>[];
    DateTime? prev;
    for (final s in chart) {
      final d = s.workout.startedAt;
      final newMonth = prev == null || prev.month != d.month;
      out.add(
        KPlotColumn(
          label: newMonth ? DateFormat('d MMM').format(d) : '${d.day}',
          weights: [for (final f in s.workingSets) f.weightKg],
          reps: [for (final f in s.workingSets) f.reps],
        ),
      );
      prev = d;
    }
    return out;
  }

  Widget _topSet(List<ExerciseSession> withSets) {
    final latest = withSets.first;
    final top = latest.topSet!;
    final prev = withSets.length > 1 ? withSets[1] : null;
    final today = _sameDay(latest.workout.startedAt, DateTime.now());
    var sub = '${top.reps} ${top.reps == 1 ? 'rep' : 'reps'}';
    if (prev != null) {
      final diff = top.weightKg - prev.topSet!.weightKg;
      final when = _dayShort(prev.workout.startedAt);
      if (diff > 0) {
        sub += ', ${KFormat.kg(diff)} more than $when';
      } else if (diff < 0) {
        sub += ', ${KFormat.kg(-diff)} less than $when';
      } else {
        sub += ', same weight as $when';
      }
    }
    return KStat(
      label: today
          ? 'Top set, today'
          : 'Top set, ${DateFormat('d MMM').format(latest.workout.startedAt)}',
      value: KFormat.decimal(top.weightKg),
      unit: 'kg',
      sub: sub,
      style: KType.numXl,
    );
  }

  String _counts(ExerciseSession s) {
    final n = s.workingSets.length;
    final w = s.warmups.where((x) => x.done).length;
    final sets = '$n ${n == 1 ? 'set' : 'sets'}';
    return w == 0 ? sets : '$sets, $w ${w == 1 ? 'warm-up' : 'warm-ups'}';
  }

  // ---- How to ------------------------------------------------------------

  Widget _howTo(Exercise e) {
    final k = context.k;
    if (e.isOwn) {
      final notes = e.notes?.trim() ?? '';
      return Text(
        notes.isEmpty ? 'No notes for this exercise yet.' : notes,
        style: KType.body.copyWith(color: notes.isEmpty ? k.ink2 : k.ink),
      );
    }
    if (e.steps.isEmpty) {
      return Text(
        'No steps for this exercise.',
        style: KType.body.copyWith(color: k.ink2),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < e.steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: KSpace.s4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: KSpace.s6,
                  child: Text(
                    '${i + 1}',
                    style: KType.numSm.copyWith(color: k.ink2),
                  ),
                ),
                Expanded(
                  child: Text(
                    e.steps[i],
                    style: KType.body.copyWith(color: k.ink),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "Thursday 26 Nov", "Today, Thursday 26 Nov".
String _dayLong(DateTime d) {
  final s = DateFormat('EEEE d MMM').format(d);
  return _sameDay(d, DateTime.now()) ? 'Today, $s' : s;
}

/// "Monday" in the last week, else "9 Nov".
String _dayShort(DateTime d) {
  final days = DateTime.now().difference(d).inDays;
  return days < 7
      ? DateFormat('EEEE').format(d)
      : DateFormat('d MMM').format(d);
}

// ---- Top block --------------------------------------------------------------

class _TopBlock extends StatelessWidget {
  final Exercise exercise;

  const _TopBlock({required this.exercise});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final e = exercise;
    final lines = <(String, String)>[
      if (e.target != null && e.target!.isNotEmpty)
        ('Main muscle', Exercise.capitalise(e.target!)),
      if (e.secondaryMuscles.isNotEmpty)
        ('Also works', Exercise.capitalise(e.secondaryMuscles.join(', '))),
      if (e.equipment.isNotEmpty)
        ('Equipment', Exercise.capitalise(e.equipment)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KExerciseMedia(media: ExerciseGif(exercise: e)),
            const SizedBox(width: KSpace.s4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (label, value) in lines)
                    Padding(
                      padding: const EdgeInsets.only(bottom: KSpace.s4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: KType.callout.copyWith(color: k.ink2),
                          ),
                          Text(
                            value,
                            style: KType.bodyStrong.copyWith(color: k.ink),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (!e.isOwn) ...[
          const SizedBox(height: KSpace.s2),
          Text('© Gym visual', style: KType.caption.copyWith(color: k.ink2)),
        ],
      ],
    );
  }
}

/// The exercise animation: the still first, swapped for the GIF once it is
/// on disk. A failed or skipped download leaves the still. Under Reduce
/// Motion the GIF is not fetched at all.
class ExerciseGif extends StatefulWidget {
  final Exercise exercise;

  const ExerciseGif({super.key, required this.exercise});

  @override
  State<ExerciseGif> createState() => _ExerciseGifState();
}

class _ExerciseGifState extends State<ExerciseGif> {
  File? _file;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final gif = widget.exercise.gif;
    if (_started || gif == null || context.reduceMotion) return;
    _started = true;
    exerciseGifCache
        .getSingleFile('$exerciseGifBase$gif')
        .then((f) {
          if (mounted) setState(() => _file = f);
        })
        .catchError((_) {
          // Stay on the still.
        });
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final still = exerciseStill(widget.exercise);
    const side = KLayout.exerciseMediaMax;
    final file = _file;
    final Widget child = file != null && !context.reduceMotion
        ? Image.file(
            file,
            fit: BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => _still(still, k),
          )
        : _still(still, k);
    return Semantics(
      label: 'Animation of ${widget.exercise.displayName}',
      image: true,
      child: SizedBox.square(dimension: side, child: child),
    );
  }

  Widget _still(ImageProvider? still, KiloColors k) => still == null
      ? Icon(KIcons.barbell, size: 48, color: k.ink3)
      : Image(
          image: still,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) =>
              Icon(KIcons.barbell, size: 48, color: k.ink3),
        );
}

// ---- Selected workout panel -------------------------------------------------

class _SessionPanel extends StatelessWidget {
  final ExerciseSession session;
  final TrainRepository repo;

  const _SessionPanel({required this.session, required this.repo});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final done = [
      for (final s in session.exercise.sets)
        if (s.done && s.weightKg != null && s.reps != null) s,
    ];
    final warm = done.where((s) => s.isWarmup).toList();
    final work = done.where((s) => !s.isWarmup).toList();
    final cells = <Widget>[
      for (final s in warm)
        _SetCell(label: 'Warm-up', set: s, muted: true, repo: repo),
      for (var i = 0; i < work.length; i++)
        _SetCell(label: 'Set ${i + 1}', set: work[i], repo: repo),
    ];
    final d = session.workout.startedAt;
    final counts =
        '${work.length} ${work.length == 1 ? 'set' : 'sets'}'
        '${warm.isEmpty ? '' : ', ${warm.length} warm-up'}';
    return Semantics(
      identifier: 'exercise-session-panel',
      container: true,
      child: KWell(
        padding: const EdgeInsets.all(KSpace.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _dayLong(d),
                    style: KType.headline.copyWith(color: k.ink),
                  ),
                ),
                Text(counts, style: KType.callout.copyWith(color: k.ink2)),
              ],
            ),
            const SizedBox(height: KSpace.s3),
            for (var i = 0; i < cells.length; i += 4)
              Padding(
                padding: const EdgeInsets.only(bottom: KSpace.s3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var j = i; j < i + 4; j++)
                      Expanded(
                        child: j < cells.length ? cells[j] : const SizedBox(),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SetCell extends StatelessWidget {
  final String label;
  final WorkoutSet set;
  final bool muted;
  final TrainRepository repo;

  const _SetCell({
    required this.label,
    required this.set,
    required this.repo,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final clip = set.clipId == null ? null : repo.clip(set.clipId!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: KType.callout.copyWith(color: k.ink2)),
        Text(
          KFormat.set(set.weightKg!, set.reps!),
          style: KType.numMd.copyWith(
            fontSize: 20,
            height: 1.2,
            color: muted ? k.ink2 : k.ink,
          ),
        ),
        if (set.clipId != null) ...[
          const SizedBox(height: KSpace.s1),
          Semantics(
            label: 'Clip of $label',
            button: true,
            identifier: 'clip-${set.clipId}',
            onTap: () => ClipRoutes.play(context, set.clipId!, title: label),
            child: GestureDetector(
              onTap: () => ClipRoutes.play(context, set.clipId!, title: label),
              child: Container(
                width: KSize.tapMin,
                padding: const EdgeInsets.symmetric(vertical: KSpace.s1),
                decoration: BoxDecoration(
                  color: k.ink,
                  borderRadius: BorderRadius.circular(KRadius.sm),
                ),
                child: Column(
                  children: [
                    Icon(KIconsFill.play, size: 20, color: k.bg),
                    if (clip != null)
                      Text(
                        _duration(clip.durationMs),
                        style: KType.numXs.copyWith(color: k.bg),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  static String _duration(int ms) {
    final s = (ms / 1000).round();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
}

// ---- Skeleton ---------------------------------------------------------------

class _ExerciseSkeleton extends StatelessWidget {
  const _ExerciseSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const KSkeleton.line(width: 220, height: 28),
        const SizedBox(height: KSpace.s6),
        Row(
          children: [
            const KSkeleton(
              width: KLayout.exerciseMediaMax + KSpace.s6,
              height: KLayout.exerciseMediaMax + KSpace.s6,
              radius: KRadius.lg,
            ),
            const SizedBox(width: KSpace.s4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  KSkeleton.line(width: 70),
                  SizedBox(height: KSpace.s2),
                  KSkeleton.line(width: 90, height: 18),
                  SizedBox(height: KSpace.s6),
                  KSkeleton.line(width: 70),
                  SizedBox(height: KSpace.s2),
                  KSkeleton.line(width: 100, height: 18),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: KSpace.s6),
        const KSkeleton(height: KSize.controlHSm, radius: KRadius.md),
        const SizedBox(height: KSpace.s8),
        const KSkeleton.line(width: 120),
        const SizedBox(height: KSpace.s2),
        const KSkeleton.line(width: 160, height: 56),
      ],
    );
  }
}
