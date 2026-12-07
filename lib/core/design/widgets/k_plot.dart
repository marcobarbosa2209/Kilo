import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/k_format.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';

enum KPlotMode { weight, reps }

/// One workout in the per-set plot: its working sets in the order done.
/// Warm-ups never come here.
class KPlotColumn {
  final String label;
  final List<double> weights;
  final List<int> reps;

  const KPlotColumn({
    required this.label,
    required this.weights,
    required this.reps,
  });

  int get count => weights.length;

  List<double> values(KPlotMode mode) =>
      mode == KPlotMode.weight ? weights : [for (final r in reps) r.toDouble()];

  /// Index of the top set: heaviest, ties to most reps, then the earliest.
  int? get topIndex {
    int? best;
    for (var i = 0; i < count; i++) {
      if (best == null ||
          weights[i] > weights[best] ||
          (weights[i] == weights[best] && reps[i] > reps[best])) {
        best = i;
      }
    }
    return best;
  }
}

/// Where everything goes, computed apart from painting so it can be tested.
class KPlotLayout {
  static const double minColumn = 44;
  static const double axisWidth = 40;
  static const double dateHeight = 28;
  static const double dotRadius = 4;
  static const double dotGap = 10;
  static const double padV = 12;

  final List<KPlotColumn> columns;
  final KPlotMode mode;
  final Size size;

  /// Column width: at least [minColumn], wider to fill [size].
  final double columnWidth;
  final double plotHeight;

  /// Dot centres per column, in set order, left to right.
  final List<List<Offset>> dots;
  final List<double> ticks;
  final double lo;
  final double hi;

  KPlotLayout._(
    this.columns,
    this.mode,
    this.size,
    this.columnWidth,
    this.plotHeight,
    this.dots,
    this.ticks,
    this.lo,
    this.hi,
  );

  factory KPlotLayout.compute(
    List<KPlotColumn> columns,
    KPlotMode mode,
    Size size,
  ) {
    final all = [for (final c in columns) ...c.values(mode)];
    var min = all.isEmpty ? 0.0 : all.reduce(math.min);
    var max = all.isEmpty ? 1.0 : all.reduce(math.max);
    if (max - min < 1) {
      min -= 1;
      max += 1;
    }
    final ticks = _ticks(min, max, mode);
    final lo = ticks.first;
    final hi = ticks.last;
    final plotHeight = math.max(1.0, size.height - dateHeight);
    final innerH = math.max(1.0, plotHeight - 2 * padV);
    final colW = columns.isEmpty
        ? minColumn
        : math.max(minColumn, (size.width - axisWidth) / columns.length);
    double y(double v) => padV + innerH * (1 - (v - lo) / (hi - lo));
    final dots = <List<Offset>>[];
    for (var c = 0; c < columns.length; c++) {
      final vs = columns[c].values(mode);
      final n = vs.length;
      final gap = n <= 1 ? 0.0 : math.min(dotGap, (colW - 16) / (n - 1));
      final cx = axisWidth + colW * c + colW / 2;
      final x0 = cx - gap * (n - 1) / 2;
      dots.add([for (var i = 0; i < n; i++) Offset(x0 + gap * i, y(vs[i]))]);
    }
    return KPlotLayout._(
      columns,
      mode,
      size,
      colW,
      plotHeight,
      dots,
      ticks,
      lo,
      hi,
    );
  }

  double get contentWidth => axisWidth + columnWidth * columns.length;

  double yOf(double v) {
    final innerH = math.max(1.0, plotHeight - 2 * padV);
    return padV + innerH * (1 - (v - lo) / (hi - lo));
  }

  /// The column under [dx], or null when outside the columns.
  int? columnAt(double dx) {
    if (columns.isEmpty) return null;
    final i = ((dx - axisWidth) / columnWidth).floor();
    return i.clamp(0, columns.length - 1);
  }

  static List<double> _ticks(double min, double max, KPlotMode mode) {
    final raw = (max - min) / 4;
    const steps = [1.0, 2.0, 2.5, 5.0, 10.0, 20.0, 25.0, 50.0, 100.0];
    var step = steps.last;
    for (final s in steps) {
      if (s >= raw) {
        step = s;
        break;
      }
    }
    final lo = (min / step).floor() * step;
    final hi = (max / step).ceil() * step;
    return [for (var v = lo; v <= hi + step / 1000; v += step) v];
  }
}

/// The per-set plot: one column per workout, one dot per working set, in
/// the order done. In Weight mode a thin accent line runs through each
/// workout's top set. Tap or drag to select a workout.
class KPlot extends StatelessWidget {
  final List<KPlotColumn> columns;
  final KPlotMode mode;
  final int? selected;
  final ValueChanged<int> onSelect;
  final double height;
  final String? semanticsId;

  const KPlot({
    super.key,
    required this.columns,
    required this.mode,
    required this.selected,
    required this.onSelect,
    this.height = 240,
    this.semanticsId,
  });

  String get _semantics {
    final unit = mode == KPlotMode.weight ? 'weight in kg' : 'reps';
    final parts = [
      for (final c in columns)
        '${c.label}: ${c.count} ${c.count == 1 ? 'set' : 'sets'}',
    ];
    return 'Chart of the last ${columns.length} workouts, $unit per set. '
        '${parts.join('. ')}.';
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Semantics(
      identifier: semanticsId,
      label: _semantics,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, c) {
            final layout = KPlotLayout.compute(
              columns,
              mode,
              Size(c.maxWidth, height),
            );
            final width = math.max(c.maxWidth, layout.contentWidth);
            Widget plot = SizedBox(
              width: width,
              height: height,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) {
                  final i = layout.columnAt(d.localPosition.dx);
                  if (i != null) onSelect(i);
                },
                onHorizontalDragUpdate: (d) {
                  final i = layout.columnAt(d.localPosition.dx);
                  if (i != null && i != selected) onSelect(i);
                },
                child: CustomPaint(painter: _PlotPainter(layout, selected, k)),
              ),
            );
            if (width > c.maxWidth) {
              plot = SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: plot,
              );
            }
            return plot;
          },
        ),
      ),
    );
  }
}

class _PlotPainter extends CustomPainter {
  final KPlotLayout layout;
  final int? selected;
  final KiloColors k;

  _PlotPainter(this.layout, this.selected, this.k);

  void _text(
    Canvas canvas,
    String s,
    Offset at, {
    required Color color,
    bool bold = false,
    bool rightAlign = false,
    bool centre = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: KType.numXs.copyWith(
          fontSize: 13,
          height: 1,
          color: color,
          fontWeight: bold ? FontWeight.w800 : null,
          fontVariations: bold ? const [FontVariation('wght', 800)] : null,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    var dx = at.dx;
    if (rightAlign) dx -= tp.width;
    if (centre) dx -= tp.width / 2;
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final w = l.columnWidth;
    if (selected != null && selected! < l.columns.length) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            KPlotLayout.axisWidth + w * selected!,
            0,
            w,
            size.height,
          ),
          const Radius.circular(KRadius.sm),
        ),
        Paint()..color = k.bgSunken,
      );
    }
    final grid = Paint()
      ..color = k.line
      ..strokeWidth = KLayout.hairline;
    for (final t in l.ticks) {
      final y = l.yOf(t);
      canvas.drawLine(
        Offset(KPlotLayout.axisWidth - KSpace.s1, y),
        Offset(l.contentWidth, y),
        grid,
      );
      _text(
        canvas,
        KFormat.decimal(t),
        Offset(KPlotLayout.axisWidth - KSpace.s2 - KSpace.s1, y),
        color: k.ink2,
        rightAlign: true,
      );
    }
    if (l.mode == KPlotMode.weight) {
      final line = Paint()
        ..color = k.accent
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;
      final path = Path();
      var started = false;
      for (var c = 0; c < l.columns.length; c++) {
        final i = l.columns[c].topIndex;
        if (i == null) continue;
        final p = l.dots[c][i];
        if (started) {
          path.lineTo(p.dx, p.dy);
        } else {
          path.moveTo(p.dx, p.dy);
          started = true;
        }
      }
      canvas.drawPath(path, line);
    }
    for (var c = 0; c < l.columns.length; c++) {
      final on = c == selected;
      final paint = Paint()..color = on ? k.ink : k.accent;
      for (final p in l.dots[c]) {
        canvas.drawCircle(p, KPlotLayout.dotRadius, paint);
      }
      _text(
        canvas,
        l.columns[c].label,
        Offset(
          KPlotLayout.axisWidth + w * c + w / 2,
          size.height - KPlotLayout.dateHeight / 2,
        ),
        color: on ? k.ink : k.ink2,
        bold: on,
        centre: true,
      );
    }
  }

  @override
  bool shouldRepaint(_PlotPainter old) =>
      old.layout.columns != layout.columns ||
      old.layout.mode != layout.mode ||
      old.layout.size != layout.size ||
      old.selected != selected ||
      old.k != k;
}
