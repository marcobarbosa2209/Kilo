import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';

/// Paints dashed horizontal lines; shared by both charts.
void _dashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
  const dash = 4.0;
  const gap = 4.0;
  var x = a.dx;
  while (x < b.dx) {
    canvas.drawLine(
      Offset(x, a.dy),
      Offset(math.min(x + dash, b.dx), a.dy),
      paint,
    );
    x += dash + gap;
  }
}

TextPainter _label(String s, Color color) => TextPainter(
  text: TextSpan(
    text: s,
    style: KType.caption.copyWith(color: color, height: 1),
  ),
  textDirection: TextDirection.ltr,
  maxLines: 1,
)..layout();

/// Where each bar goes, computed apart from painting so it can be tested.
class KBarLayout {
  static const double labelHeight = 20;
  static const double topPad = 16;

  final List<Rect> bars;
  final double? goalY;
  final double scaleMax;

  KBarLayout._(this.bars, this.goalY, this.scaleMax);

  factory KBarLayout.compute(List<double?> values, double? goal, Size size) {
    final plotH = math.max(1.0, size.height - labelHeight - topPad);
    var maxV = goal ?? 0;
    for (final v in values) {
      if (v != null && v > maxV) maxV = v;
    }
    if (maxV <= 0) maxV = 1;
    final n = math.max(1, values.length);
    final slot = size.width / n;
    final barW = math.max(2.0, math.min(slot * 0.62, 28.0));
    double y(double v) => topPad + plotH * (1 - v / maxV);
    final bars = <Rect>[];
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      // A future or empty bar is a short stub in the track colour.
      final h = v == null || v <= 0 ? 4.0 : topPad + plotH - y(v);
      final left = slot * i + (slot - barW) / 2;
      bars.add(Rect.fromLTWH(left, topPad + plotH - h, barW, h));
    }
    return KBarLayout._(bars, goal == null ? null : y(goal), maxV);
  }
}

/// Bars for a count per day or week. Accent bars, `over` past the goal,
/// `track` for an empty or future slot (null or 0). A dashed goal line with
/// a small label at its right end. Only the first and last x labels.
class KBarChart extends StatelessWidget {
  /// One value per bar. Null is a future bar.
  final List<double?> values;
  final double? goal;
  final String? goalLabel;
  final String firstLabel;
  final String lastLabel;

  /// Says what the chart shows, in words, for screen readers.
  final String semanticsLabel;
  final String? semanticsId;
  final double height;

  const KBarChart({
    super.key,
    required this.values,
    required this.firstLabel,
    required this.lastLabel,
    required this.semanticsLabel,
    this.goal,
    this.goalLabel,
    this.semanticsId,
    this.height = 160,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Semantics(
      identifier: semanticsId,
      label: semanticsLabel,
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _BarPainter(
            values,
            goal,
            goalLabel,
            firstLabel,
            lastLabel,
            k,
          ),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  final List<double?> values;
  final double? goal;
  final String? goalLabel;
  final String first;
  final String last;
  final KiloColors k;

  _BarPainter(
    this.values,
    this.goal,
    this.goalLabel,
    this.first,
    this.last,
    this.k,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final l = KBarLayout.compute(values, goal, size);
    for (var i = 0; i < l.bars.length; i++) {
      final v = values[i];
      final empty = v == null || v <= 0;
      final over = !empty && goal != null && v > goal!;
      final color = empty ? k.track : (over ? k.over : k.accent);
      canvas.drawRRect(
        RRect.fromRectAndRadius(l.bars[i], const Radius.circular(KSpace.s1)),
        Paint()..color = color,
      );
    }
    if (l.goalY != null) {
      _dashedLine(
        canvas,
        Offset(0, l.goalY!),
        Offset(size.width, l.goalY!),
        Paint()
          ..color = k.ink3
          ..strokeWidth = KLayout.hairline,
      );
      if (goalLabel != null) {
        final tp = _label(goalLabel!, k.ink3);
        tp.paint(
          canvas,
          Offset(size.width - tp.width, l.goalY! - tp.height - KSpace.s1),
        );
      }
    }
    final y = size.height - KBarLayout.labelHeight + KSpace.s2;
    _label(first, k.ink2).paint(canvas, Offset(0, y));
    final lp = _label(last, k.ink2);
    lp.paint(canvas, Offset(size.width - lp.width, y));
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.values != values ||
      old.goal != goal ||
      old.goalLabel != goalLabel ||
      old.first != first ||
      old.last != last ||
      old.k != k;
}

/// Positions of a line's points, computed apart from painting.
class KLineLayout {
  static const double labelHeight = 20;
  static const double padV = 12;
  static const double padH = 6;

  final List<Offset> points;
  final double? goalY;

  KLineLayout._(this.points, this.goalY);

  /// [xs] are 0..1 positions along the width; evenly spaced when null.
  factory KLineLayout.compute(
    List<double> values,
    List<double>? xs,
    double? goal,
    Size size,
  ) {
    final plotH = math.max(1.0, size.height - labelHeight - 2 * padV);
    final w = math.max(1.0, size.width - 2 * padH);
    var lo = values.isEmpty ? 0.0 : values.reduce(math.min);
    var hi = values.isEmpty ? 1.0 : values.reduce(math.max);
    if (goal != null) {
      lo = math.min(lo, goal);
      hi = math.max(hi, goal);
    }
    if (hi - lo < 1) {
      lo -= 0.5;
      hi += 0.5;
    }
    double y(double v) => padV + plotH * (1 - (v - lo) / (hi - lo));
    final pts = <Offset>[
      for (var i = 0; i < values.length; i++)
        Offset(
          padH +
              w *
                  (xs != null
                      ? xs[i]
                      : (values.length == 1 ? 1.0 : i / (values.length - 1))),
          y(values[i]),
        ),
    ];
    return KLineLayout._(pts, goal == null ? null : y(goal));
  }
}

/// A value over time: one accent line ending in a dot on the latest point,
/// first and last x labels only, optional dashed goal line.
class KLineChart extends StatelessWidget {
  final List<double> values;
  final List<double>? xs;
  final double? goal;
  final String? goalLabel;
  final String firstLabel;
  final String lastLabel;
  final String semanticsLabel;
  final String? semanticsId;
  final double height;

  const KLineChart({
    super.key,
    required this.values,
    required this.firstLabel,
    required this.lastLabel,
    required this.semanticsLabel,
    this.xs,
    this.goal,
    this.goalLabel,
    this.semanticsId,
    this.height = 160,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Semantics(
      identifier: semanticsId,
      label: semanticsLabel,
      image: true,
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(
          painter: _LinePainter(
            values,
            xs,
            goal,
            goalLabel,
            firstLabel,
            lastLabel,
            k,
          ),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  final List<double> values;
  final List<double>? xs;
  final double? goal;
  final String? goalLabel;
  final String first;
  final String last;
  final KiloColors k;

  _LinePainter(
    this.values,
    this.xs,
    this.goal,
    this.goalLabel,
    this.first,
    this.last,
    this.k,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final l = KLineLayout.compute(values, xs, goal, size);
    if (l.goalY != null) {
      _dashedLine(
        canvas,
        Offset(0, l.goalY!),
        Offset(size.width, l.goalY!),
        Paint()
          ..color = k.ink3
          ..strokeWidth = KLayout.hairline,
      );
      if (goalLabel != null) {
        final tp = _label(goalLabel!, k.ink3);
        tp.paint(
          canvas,
          Offset(size.width - tp.width, l.goalY! - tp.height - KSpace.s1),
        );
      }
    }
    if (l.points.length > 1) {
      final path = Path()..moveTo(l.points.first.dx, l.points.first.dy);
      for (final p in l.points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = k.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
    if (l.points.isNotEmpty) {
      canvas.drawCircle(l.points.last, 5, Paint()..color = k.accent);
    }
    final y = size.height - KLineLayout.labelHeight + KSpace.s2;
    _label(first, k.ink2).paint(canvas, Offset(0, y));
    final lp = _label(last, k.ink2);
    lp.paint(canvas, Offset(size.width - lp.width, y));
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.values != values ||
      old.xs != xs ||
      old.goal != goal ||
      old.goalLabel != goalLabel ||
      old.first != first ||
      old.last != last ||
      old.k != k;
}
