import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/presentation/train_routes.dart';
import 'package:opennutritracker/features/train/presentation/train_ui.dart';

class _Item {
  final int uid;
  final RoutineExercise value;

  const _Item(this.uid, this.value);

  _Item withValue(RoutineExercise v) => _Item(uid, v);
}

/// Kilo: create or edit a routine: name, ordered exercises, sets and
/// warm-up sets per exercise.
class RoutineEditScreen extends StatefulWidget {
  /// The routine to edit, or null for a new one.
  final Routine? routine;

  const RoutineEditScreen({super.key, this.routine});

  @override
  State<RoutineEditScreen> createState() => _RoutineEditScreenState();
}

class _RoutineEditScreenState extends State<RoutineEditScreen> {
  static const _defaultSets = 3;

  final _repo = locator<TrainRepository>();
  late final TextEditingController _name = TextEditingController(
    text: widget.routine?.name ?? '',
  );
  late List<_Item> _items;
  late final List<RoutineExercise> _initial;
  final _exercises = <String, Exercise?>{};
  int _nextUid = 0;
  int? _expanded;
  bool _saving = false;
  bool _leaving = false;

  bool get _isNew => widget.routine == null;

  @override
  void initState() {
    super.initState();
    _initial = widget.routine?.exercises ?? const [];
    _items = [for (final e in _initial) _Item(_nextUid++, e)];
    _loadStills();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _loadStills() async {
    for (final e in _initial) {
      final ex = await _repo.exerciseById(e.exerciseId);
      if (!mounted) return;
      setState(() => _exercises[e.exerciseId] = ex);
    }
  }

  bool get _dirty {
    final current = [for (final i in _items) i.value];
    if (_name.text.trim() != (widget.routine?.name ?? '')) return true;
    if (current.length != _initial.length) return true;
    for (var i = 0; i < current.length; i++) {
      if (current[i] != _initial[i]) return true;
    }
    return false;
  }

  bool get _valid => _name.text.trim().isNotEmpty && _items.isNotEmpty;

  void _update(int uid, RoutineExercise Function(RoutineExercise) f) {
    setState(() {
      _items = [
        for (final i in _items) i.uid == uid ? i.withValue(f(i.value)) : i,
      ];
    });
  }

  void _remove(_Item item) {
    setState(() {
      _items = [
        for (final i in _items)
          if (i.uid != item.uid) i,
      ];
      if (_expanded == item.uid) _expanded = null;
    });
  }

  Future<void> _add() async {
    final picked = await TrainRoutes.exercises(context, pick: true);
    if (picked == null || !mounted) return;
    final uid = _nextUid++;
    setState(() {
      _exercises[picked.id] = picked;
      _items = [
        ..._items,
        _Item(
          uid,
          RoutineExercise(
            exerciseId: picked.id,
            exerciseName: picked.displayName,
            sets: _defaultSets,
          ),
        ),
      ];
      _expanded = uid;
    });
  }

  Future<void> _addSubstitute(_Item item) async {
    final picked = await TrainRoutes.exercises(context, pick: true);
    if (picked == null || !mounted) return;
    final current = item.value;
    if (current.covers(picked.id)) {
      showKToast(context, '${picked.displayName} is already in this slot');
      return;
    }
    _exercises[picked.id] = picked;
    _update(
      item.uid,
      (e) => e.copyWith(
        substitutes: [
          ...e.substitutes,
          ExerciseRef(exerciseId: picked.id, exerciseName: picked.displayName),
        ],
      ),
    );
  }

  void _removeSubstitute(_Item item, ExerciseRef sub) => _update(
    item.uid,
    (e) => e.copyWith(
      substitutes: [
        for (final x in e.substitutes)
          if (x != sub) x,
      ],
    ),
  );

  void _reorder(int oldIndex, int newIndex) {
    setState(() {
      final list = [..._items];
      list.insert(newIndex, list.removeAt(oldIndex));
      _items = list;
    });
  }

  Future<void> _save() async {
    if (!_valid || _saving) return;
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final toastContext = navigator.context;
    try {
      final existing = widget.routine;
      final routines = _repo.routines();
      final order =
          existing?.order ??
          (routines.isEmpty
              ? 0
              : routines.map((r) => r.order).reduce((a, b) => a > b ? a : b) +
                    1);
      await _repo.saveRoutine(
        Routine(
          id: existing?.id ?? IdGenerator.getUniqueID(),
          name: _name.text.trim(),
          order: order,
          exercises: [for (final i in _items) i.value],
        ),
      );
      if (!mounted) return;
      setState(() => _leaving = true);
      navigator.pop();
      // The navigator's context outlives the popped screen.
      // ignore: use_build_context_synchronously
      showKToast(toastContext, 'Routine saved');
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      // The navigator's context outlives the popped screen.
      // ignore: use_build_context_synchronously
      showKToast(context, 'Routine could not be saved. Try again.');
    }
  }

  Future<void> _delete() async {
    final routine = widget.routine;
    if (routine == null) return;
    final navigator = Navigator.of(context);
    final toastContext = navigator.context;
    final confirmed = await showKSheet<bool>(
      context: context,
      title: 'Delete routine',
      subtitle:
          '${routine.name} is removed from your routines. Workouts you '
          'finished stay in History.',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: KSpace.s2),
          KButton.neutral(
            'Keep routine',
            block: true,
            semanticsId: 'routine-delete-cancel',
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ],
      ),
      primary: Builder(
        builder: (ctx) => KButton.danger(
          'Delete routine',
          block: true,
          icon: KIcons.trash,
          semanticsId: 'routine-delete-confirm',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _leaving = true);
    navigator.pop();
    try {
      await _repo.deleteRoutine(routine.id);
      // The navigator's context outlives the popped screen.
      // ignore: use_build_context_synchronously
      showKToast(
        // ignore: use_build_context_synchronously
        toastContext,
        'Routine deleted',
        actionLabel: 'Undo',
        onAction: () => _repo.restoreRoutine(routine.id),
      );
    } catch (_) {
      // The navigator's context outlives the popped screen.
      // ignore: use_build_context_synchronously
      showKToast(toastContext, 'Routine could not be deleted. Try again.');
    }
  }

  Future<void> _confirmDiscard() async {
    final discard = await showKSheet<bool>(
      context: context,
      title: 'Discard changes',
      subtitle: 'Your changes to this routine have not been saved.',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: KSpace.s2),
          KButton.neutral(
            'Keep editing',
            block: true,
            semanticsId: 'routine-discard-cancel',
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ],
      ),
      primary: Builder(
        builder: (ctx) => KButton.danger(
          'Discard changes',
          block: true,
          semanticsId: 'routine-discard-confirm',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ),
    );
    if (discard == true && mounted) {
      setState(() => _leaving = true);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return PopScope(
      canPop: _leaving || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: KPage(
        topBar: const KTopBar(),
        actionBar: KActionBar(
          children: [
            KButton(
              'Save routine',
              block: true,
              semanticsId: 'routine-save',
              onPressed: _valid && !_saving ? _save : null,
            ),
          ],
        ),
        children: [
          KScreenTitle(_isNew ? 'New routine' : 'Edit routine'),
          KField(
            label: 'Name',
            controller: _name,
            hint: 'Push',
            semanticsId: 'routine-name',
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const KSectionHead('Exercises'),
              if (_items.isEmpty)
                const KEmptyState(
                  title: 'No exercises yet',
                  text: 'Add at least one exercise to save this routine.',
                )
              else
                ReorderableListView(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  onReorderItem: _reorder,
                  proxyDecorator: (child, index, animation) =>
                      Material(color: k.bg, elevation: 0, child: child),
                  children: [
                    for (var i = 0; i < _items.length; i++)
                      _ExerciseRow(
                        key: ValueKey(_items[i].uid),
                        index: i,
                        item: _items[i],
                        exercise: _exercises[_items[i].value.exerciseId],
                        expanded: _expanded == _items[i].uid,
                        onToggle: () => setState(
                          () => _expanded = _expanded == _items[i].uid
                              ? null
                              : _items[i].uid,
                        ),
                        onSets: (v) =>
                            _update(_items[i].uid, (e) => e.copyWith(sets: v)),
                        onWarmups: (v) => _update(
                          _items[i].uid,
                          (e) => e.copyWith(warmupSets: v),
                        ),
                        onRemove: () => _remove(_items[i]),
                        onAddSubstitute: () => _addSubstitute(_items[i]),
                        onRemoveSubstitute: (sub) =>
                            _removeSubstitute(_items[i], sub),
                      ),
                  ],
                ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KButton.tonal(
                'Add exercise',
                icon: KIcons.plus,
                block: true,
                semanticsId: 'routine-add-exercise',
                onPressed: _add,
              ),
              const SizedBox(height: KSpace.s5),
              Text(
                'Exercise images © Gym visual',
                style: KType.caption.copyWith(color: k.ink2),
              ),
            ],
          ),
          if (!_isNew)
            Align(
              alignment: Alignment.centerLeft,
              child: _QuietDanger(
                label: 'Delete routine',
                semanticsId: 'routine-delete',
                onTap: _delete,
              ),
            ),
        ],
      ),
    );
  }
}

class _ExerciseRow extends StatelessWidget {
  final int index;
  final _Item item;
  final Exercise? exercise;
  final bool expanded;
  final VoidCallback onToggle;
  final ValueChanged<int> onSets;
  final ValueChanged<int> onWarmups;
  final VoidCallback onRemove;
  final VoidCallback onAddSubstitute;
  final ValueChanged<ExerciseRef> onRemoveSubstitute;

  const _ExerciseRow({
    super.key,
    required this.index,
    required this.item,
    required this.exercise,
    required this.expanded,
    required this.onToggle,
    required this.onSets,
    required this.onWarmups,
    required this.onRemove,
    required this.onAddSubstitute,
    required this.onRemoveSubstitute,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final e = item.value;
    final line = TrainUi.setsLine(
      e.sets,
      e.warmupSets,
    ).replaceFirst(' and ', ', ');
    final duration = context.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 200);
    return Container(
      decoration: BoxDecoration(
        color: k.bg,
        border: Border(
          bottom: BorderSide(color: k.line, width: KLayout.hairline),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Semantics(
                  label: 'Reorder ${e.exerciseName}',
                  child: SizedBox(
                    width: KSize.tapMin,
                    height: KSize.tapMin,
                    child: Icon(KIcons.dotsSixVertical, color: k.ink3),
                  ),
                ),
              ),
              Expanded(
                child: Semantics(
                  button: true,
                  identifier: 'routine-row-${e.exerciseId}',
                  label: expanded
                      ? '${e.exerciseName}, $line. Close'
                      : '${e.exerciseName}, ${e.sets} sets. Edit sets',
                  excludeSemantics: true,
                  child: KPressable(
                    onTap: onToggle,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: KLayout.rowMin,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Row(
                          children: [
                            KExerciseThumb(image: TrainUi.still(exercise)),
                            const SizedBox(width: KSpace.s3),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    e.exerciseName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: KType.body.copyWith(color: k.ink),
                                  ),
                                  Text(
                                    line,
                                    style: KType.label.copyWith(color: k.ink2),
                                  ),
                                  if (e.substitutes.isNotEmpty)
                                    Text(
                                      'Or ${e.substitutes.map((x) => x.exerciseName).join(', ')}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: KType.label.copyWith(
                                        color: k.ink2,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Icon(
                              expanded ? KIcons.caretUp : KIcons.caretDown,
                              size: 24,
                              color: k.ink2,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: duration,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: expanded
                ? Padding(
                    padding: const EdgeInsets.only(
                      left: KSize.tapMin,
                      bottom: KSpace.s3,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _StepperLine(
                          label: 'Sets',
                          stepper: KStepper(
                            value: e.sets,
                            min: 1,
                            max: 10,
                            noun: 'sets',
                            semanticsId: 'routine-sets-${e.exerciseId}',
                            onChanged: (v) => onSets(v.round()),
                          ),
                        ),
                        const SizedBox(height: KSpace.s2),
                        _StepperLine(
                          label: 'Warm-up sets',
                          stepper: KStepper(
                            value: e.warmupSets,
                            min: 0,
                            max: 5,
                            noun: 'warm-up sets',
                            semanticsId: 'routine-warmups-${e.exerciseId}',
                            onChanged: (v) => onWarmups(v.round()),
                          ),
                        ),
                        const SizedBox(height: KSpace.s3),
                        Text(
                          'Substitutes',
                          style: KType.bodyStrong.copyWith(color: k.ink),
                        ),
                        Text(
                          'For when the machine is taken. Swap to one '
                          'during the workout.',
                          style: KType.label.copyWith(color: k.ink2),
                        ),
                        for (final sub in e.substitutes)
                          ConstrainedBox(
                            constraints: const BoxConstraints(
                              minHeight: KSize.tapMin,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  KIcons.arrowsLeftRight,
                                  size: 20,
                                  color: k.ink2,
                                ),
                                const SizedBox(width: KSpace.s3),
                                Expanded(
                                  child: Text(
                                    sub.exerciseName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: KType.body.copyWith(color: k.ink),
                                  ),
                                ),
                                KIconButton(
                                  icon: KIcons.x,
                                  label:
                                      'Remove substitute ${sub.exerciseName}',
                                  small: true,
                                  semanticsId:
                                      'routine-sub-remove-${e.exerciseId}-${sub.exerciseId}',
                                  onPressed: () => onRemoveSubstitute(sub),
                                ),
                              ],
                            ),
                          ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Transform.translate(
                            offset: const Offset(-KSpace.s3, 0),
                            child: KButton.ghost(
                              'Add substitute',
                              icon: KIcons.plus,
                              small: true,
                              semanticsId: 'routine-sub-add-${e.exerciseId}',
                              onPressed: onAddSubstitute,
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: _QuietDanger(
                            label: 'Remove ${e.exerciseName}',
                            icon: KIcons.trash,
                            semanticsId: 'routine-remove-${e.exerciseId}',
                            onTap: onRemove,
                          ),
                        ),
                      ],
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _StepperLine extends StatelessWidget {
  final String label;
  final Widget stepper;

  const _StepperLine({required this.label, required this.stepper});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: KType.body.copyWith(color: context.k.ink)),
        ),
        stepper,
      ],
    );
  }
}

/// A quiet destructive text button: `over` text with an optional icon and no
/// fill. The design system has no variant for it yet.
class _QuietDanger extends StatelessWidget {
  final String label;
  final IconData icon;
  final String semanticsId;
  final VoidCallback onTap;

  const _QuietDanger({
    required this.label,
    required this.semanticsId,
    required this.onTap,
    this.icon = KIcons.trash,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Semantics(
      button: true,
      identifier: semanticsId,
      label: label,
      excludeSemantics: true,
      child: KPressable(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: KSize.tapMin),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: k.over),
              const SizedBox(width: KSpace.s2),
              Flexible(
                child: Text(
                  label,
                  style: KType.bodyStrong.copyWith(color: k.over),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
