import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/features/train/presentation/workout_still.dart';

/// One exercise as the reorder layer shows it.
class ReorderEntry {
  final String exerciseId;
  final String title;
  final String detail;

  const ReorderEntry({
    required this.exerciseId,
    required this.title,
    required this.detail,
  });
}

/// Kilo: hold an exercise (a quarter of a second) and every exercise folds
/// into one compact row; drag the held one to its place and let go. VoiceOver
/// gets Move up / Move down actions instead.
class ExerciseReorderHold extends StatefulWidget {
  final int index;
  final List<ReorderEntry> entries;
  final void Function(int from, int to) onReorder;
  final Widget child;

  const ExerciseReorderHold({
    super.key,
    required this.index,
    required this.entries,
    required this.onReorder,
    required this.child,
  });

  static const holdDelay = Duration(milliseconds: 250);

  @override
  State<ExerciseReorderHold> createState() => _ExerciseReorderHoldState();
}

class _ExerciseReorderHoldState extends State<ExerciseReorderHold> {
  OverlayEntry? _entry;
  final _finger = ValueNotifier<double>(0);
  final _layer = GlobalKey<_ReorderLayerState>();

  @override
  void dispose() {
    _entry?.remove();
    _finger.dispose();
    super.dispose();
  }

  void _start(LongPressStartDetails d) {
    if (widget.entries.length < 2 || _entry != null) return;
    HapticFeedback.mediumImpact();
    _finger.value = d.globalPosition.dy;
    _entry = OverlayEntry(
      builder: (_) => _ReorderLayer(
        key: _layer,
        entries: widget.entries,
        held: widget.index,
        finger: _finger,
        theme: Theme.of(context),
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_entry!);
  }

  void _move(LongPressMoveUpdateDetails d) =>
      _finger.value = d.globalPosition.dy;

  Future<void> _end() async {
    final entry = _entry;
    if (entry == null) return;
    final target = _layer.currentState?.target ?? widget.index;
    if (target != widget.index) {
      HapticFeedback.lightImpact();
      widget.onReorder(widget.index, target);
    }
    await _layer.currentState?.close();
    entry.remove();
    if (identical(_entry, entry)) _entry = null;
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.entries.length;
    final i = widget.index;
    return Semantics(
      customSemanticsActions: {
        if (i > 0)
          const CustomSemanticsAction(label: 'Move up'): () =>
              widget.onReorder(i, i - 1),
        if (i < n - 1)
          const CustomSemanticsAction(label: 'Move down'): () =>
              widget.onReorder(i, i + 1),
      },
      child: RawGestureDetector(
        gestures: {
          LongPressGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(
                  duration: ExerciseReorderHold.holdDelay,
                ),
                (r) => r
                  ..onLongPressStart = _start
                  ..onLongPressMoveUpdate = _move
                  ..onLongPressEnd = ((_) => _end())
                  ..onLongPressCancel = _end,
              ),
        },
        child: widget.child,
      ),
    );
  }
}

class _ReorderLayer extends StatefulWidget {
  final List<ReorderEntry> entries;
  final int held;
  final ValueNotifier<double> finger;
  final ThemeData theme;

  const _ReorderLayer({
    super.key,
    required this.entries,
    required this.held,
    required this.finger,
    required this.theme,
  });

  @override
  State<_ReorderLayer> createState() => _ReorderLayerState();
}

class _ReorderLayerState extends State<_ReorderLayer>
    with SingleTickerProviderStateMixin {
  static const _rowH = 64.0;

  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
  );

  double? _top;
  late int target = widget.held;

  @override
  void initState() {
    super.initState();
    widget.finger.addListener(_onMove);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _fade.value = 1;
    } else if (_fade.value == 0) {
      _fade.forward();
    }
  }

  @override
  void dispose() {
    widget.finger.removeListener(_onMove);
    _fade.dispose();
    super.dispose();
  }

  Future<void> close() async {
    if (!mounted) return;
    if (context.reduceMotion) return;
    await _fade.reverse();
  }

  void _onMove() {
    final top = _top;
    if (top == null) return;
    final n = widget.entries.length;
    final y = widget.finger.value - _rowH / 2 - top;
    final t = (y / _rowH).round().clamp(0, n - 1);
    if (t != target) {
      HapticFeedback.selectionClick();
      target = t;
    }
    setState(() {});
  }

  /// Where row [i] (original order) sits while [held] is over [target].
  int _slot(int i) {
    final d = widget.held;
    final rank = i < d ? i : i - 1;
    return rank < target ? rank : rank + 1;
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: widget.theme,
      child: Builder(builder: _build),
    );
  }

  Widget _build(BuildContext context) {
    final k = context.k;
    final pad = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    final n = widget.entries.length;
    final listH = n * _rowH;
    final minTop = pad.top + KSpace.s16;
    final maxTop = size.height - pad.bottom - KSpace.s6 - listH;
    // Open with the held row under the finger, as far as the screen allows.
    _top ??= (widget.finger.value - widget.held * _rowH - _rowH / 2).clamp(
      minTop,
      maxTop < minTop ? minTop : maxTop,
    );
    final top = _top!;
    final dur = context.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final heldTop = (widget.finger.value - _rowH / 2).clamp(
      top,
      top + (n - 1) * _rowH,
    );

    Widget row(int i, {bool held = false}) {
      final e = widget.entries[i];
      return Container(
        height: _rowH,
        padding: const EdgeInsets.symmetric(horizontal: KSpace.s3),
        decoration: BoxDecoration(
          color: held ? k.bgRaised : k.bg,
          borderRadius: held ? BorderRadius.circular(KRadius.md) : null,
          boxShadow: held ? context.shadowFloat : null,
          border: held
              ? null
              : Border(
                  bottom: BorderSide(color: k.line, width: KLayout.hairline),
                ),
        ),
        child: Row(
          children: [
            WorkoutStill(e.exerciseId),
            const SizedBox(width: KSpace.s3),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KType.body.copyWith(color: k.ink),
                  ),
                  Text(e.detail, style: KType.label.copyWith(color: k.ink2)),
                ],
              ),
            ),
            Icon(KIcons.dotsSixVertical, color: held ? k.ink : k.ink3),
          ],
        ),
      );
    }

    return FadeTransition(
      opacity: _fade,
      child: Material(
        color: k.bg,
        child: Stack(
          children: [
            Positioned(
              left: KLayout.margin,
              right: KLayout.margin,
              top: top - KSpace.s10,
              child: Text(
                'Drag to reorder',
                style: KType.label.copyWith(color: k.ink2),
              ),
            ),
            for (var i = 0; i < n; i++)
              if (i != widget.held)
                AnimatedPositioned(
                  duration: dur,
                  curve: Curves.easeOutCubic,
                  left: KLayout.margin,
                  right: KLayout.margin,
                  top: top + _slot(i) * _rowH,
                  child: row(i),
                ),
            Positioned(
              left: KLayout.margin - KSpace.s1,
              right: KLayout.margin - KSpace.s1,
              top: heldTop,
              child: row(widget.held, held: true),
            ),
          ],
        ),
      ),
    );
  }
}
