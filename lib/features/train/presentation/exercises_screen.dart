import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/presentation/exercise_media.dart';
import 'package:opennutritracker/features/train/presentation/train_routes.dart';

/// The exercise library: the bundled dataset plus his own, searchable and
/// filtered by body part. With [pickMode] a tap pops the exercise.
class ExercisesScreen extends StatefulWidget {
  final bool pickMode;

  const ExercisesScreen({super.key, this.pickMode = false});

  @override
  State<ExercisesScreen> createState() => _ExercisesScreenState();
}

class _ExercisesScreenState extends State<ExercisesScreen> {
  static const _favourites = '__favourites';

  final TrainRepository _repo = locator<TrainRepository>();
  StreamSubscription<void>? _sub;
  List<Exercise> _all = const [];
  Set<String> _favs = {};
  bool _loading = true;
  bool _failed = false;
  String _query = '';

  /// null = All, [_favourites], or a body part as stored.
  String? _filter;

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
      final all = await _repo.allExercises();
      if (!mounted) return;
      setState(() {
        _all = all;
        _favs = _repo.favourites();
        if (_favs.isEmpty && _filter == _favourites) _filter = null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  List<Exercise> get _visible {
    final q = _query.trim().toLowerCase();
    return [
      for (final e in _all)
        if ((_filter == null ||
                (_filter == _favourites
                    ? _favs.contains(e.id)
                    : e.bodyPart == _filter)) &&
            (q.isEmpty ||
                e.name.toLowerCase().contains(q) ||
                (e.target ?? '').toLowerCase().contains(q) ||
                e.equipment.toLowerCase().contains(q)))
          e,
    ];
  }

  Future<void> _create() async {
    final made = await TrainRoutes.createExercise(context);
    if (made != null && mounted && widget.pickMode) {
      Navigator.of(context).pop(made);
    }
  }

  void _open(Exercise e) {
    if (widget.pickMode) {
      Navigator.of(context).pop(e);
    } else {
      TrainRoutes.exercise(context, e.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final top = MediaQuery.paddingOf(context).top;
    final rows = (_loading || _failed) ? const <Exercise>[] : _visible;
    final header = <Widget>[
      const KTopBar(),
      const SizedBox(height: KLayout.topBarToTitle),
      KScreenTitle(
        'Exercises',
        label: _loading || _failed
            ? null
            : '${KFormat.integer(rows.length)} '
                  '${rows.length == 1 ? 'exercise' : 'exercises'}',
      ),
      const SizedBox(height: KSpace.s6),
      KField(
        label: 'Search',
        hint: 'Search exercises',
        leadingIcon: KIcons.magnifyingGlass,
        semanticsId: 'exercises-search',
        onChanged: (v) => setState(() => _query = v),
      ),
      const SizedBox(height: KSpace.s3),
      KChipRow(
        chips: [
          KChip(
            label: 'All',
            selected: _filter == null,
            onChanged: (_) => setState(() => _filter = null),
          ),
          if (_favs.isNotEmpty)
            KChip(
              label: 'Favourites',
              selected: _filter == _favourites,
              onChanged: (_) => setState(() => _filter = _favourites),
            ),
          for (final part in exerciseBodyParts)
            KChip(
              label: Exercise.capitalise(part),
              selected: _filter == part,
              onChanged: (_) => setState(() => _filter = part),
            ),
        ],
      ),
      const SizedBox(height: KSpace.s4),
    ];
    return Scaffold(
      backgroundColor: k.bg,
      body: Semantics(
        identifier: 'exercises-screen',
        explicitChildNodes: true,
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                KLayout.margin,
                top < KLayout.statusBar ? KLayout.statusBar : top,
                KLayout.margin,
                0,
              ),
              sliver: SliverList(delegate: SliverChildListDelegate(header)),
            ),
            if (_loading)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: KLayout.margin),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) => KSkeletonRow(titleWidth: 140 + (i % 3) * 30),
                    childCount: 8,
                  ),
                ),
              )
            else if (_failed)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: KLayout.margin),
                sliver: SliverToBoxAdapter(
                  child: KErrorState(
                    title: 'Could not load the exercises',
                    text: 'The exercise list did not open. Try again.',
                    onRetry: _load,
                  ),
                ),
              )
            else if (rows.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: KLayout.margin),
                sliver: SliverToBoxAdapter(
                  child: KEmptyState(
                    title: 'No exercises found',
                    text:
                        'Nothing matches that search. Try another word, or '
                        'add it as your own exercise.',
                    button: KButton.tonal(
                      'Create exercise',
                      onPressed: _create,
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: KLayout.margin),
                sliver: SliverList.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) => _Row(
                    exercise: rows[i],
                    first: i == 0,
                    onTap: () => _open(rows[i]),
                  ),
                ),
              ),
            if (!_loading && !_failed)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  KLayout.margin,
                  KSpace.s4,
                  KLayout.margin,
                  KSpace.s10,
                ),
                sliver: SliverToBoxAdapter(
                  child: KCascade(
                    gap: KSpace.s4,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (rows.isNotEmpty)
                        KButton.ghost(
                          'Create exercise',
                          icon: KIcons.plus,
                          semanticsId: 'exercises-create',
                          onPressed: _create,
                        ),
                      Text(
                        'Exercise images © Gym visual',
                        style: KType.caption.copyWith(color: k.ink2),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final Exercise exercise;
  final bool first;
  final VoidCallback onTap;

  const _Row({
    required this.exercise,
    required this.first,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: k.line, width: KLayout.hairline),
        ),
      ),
      child: KRow(
        lead: KExerciseThumb(image: exerciseStill(exercise)),
        title: exercise.displayName,
        sub: exerciseSub(exercise),
        semanticsId: 'exercise-row-${exercise.id}',
        onTap: onTap,
      ),
    );
  }
}
