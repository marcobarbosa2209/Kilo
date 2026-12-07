import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/k_format.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';

enum KMacro { carbs, protein, fat }

extension KMacroColor on KMacro {
  Color color(KiloColors k) => switch (this) {
    KMacro.carbs => k.macroCarbs,
    KMacro.protein => k.macroProtein,
    KMacro.fat => k.macroFat,
  };

  String get label => switch (this) {
    KMacro.carbs => 'Carbs',
    KMacro.protein => 'Protein',
    KMacro.fat => 'Fat',
  };
}

/// Progress toward a goal as a closed loop. Large (112, stroke 12) on Today;
/// 64 in widgets; 36 in the calendar. At 100 % and beyond it turns `over`.
class KRing extends StatelessWidget {
  final double fraction;
  final double size;
  final double stroke;
  final KMacro? macro;
  final String? value;
  final String? unit;
  final String? semanticsLabel;

  const KRing({
    super.key,
    required this.fraction,
    this.size = KLayout.ringLg,
    this.stroke = KSize.ringStroke,
    this.macro,
    this.value,
    this.unit,
    this.semanticsLabel,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final over = macro == null && fraction >= 1;
    final color = over ? k.over : (macro?.color(k) ?? k.accent);
    final target = fraction.clamp(0.0, 1.0);
    return Semantics(
      label: semanticsLabel,
      excludeSemantics: semanticsLabel != null,
      child: SizedBox.square(
        dimension: size,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: target),
          duration: context.reduceMotion ? Duration.zero : KMotion.grow,
          curve: KMotion.growCurve,
          builder: (context, t, child) => CustomPaint(
            painter: _RingPainter(t, stroke, k.track, color),
            child: child,
          ),
          child: value == null
              ? null
              : Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        value!,
                        style: KType.numMd.copyWith(
                          height: 26 / 24,
                          color: k.ink,
                        ),
                      ),
                      if (unit != null)
                        Text(
                          unit!,
                          style: KType.caption.copyWith(color: k.ink2),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double t;
  final double stroke;
  final Color track;
  final Color fill;

  _RingPainter(this.t, this.stroke, this.track, this.fill);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = (size.shortestSide - stroke) / 2;
    final c = rect.center;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawCircle(c, r, p..color = track);
    if (t <= 0) return;
    p
      ..color = fill
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * t,
      false,
      p,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.t != t || old.fill != fill || old.track != track;
}

/// One macro (or nutrient) per line: name, bar, eaten over goal.
class KMacroBar extends StatelessWidget {
  final String name;
  final double eaten;
  final double goal;
  final String unit;
  final KMacro? macro;

  const KMacroBar({
    super.key,
    required this.name,
    required this.eaten,
    required this.goal,
    this.unit = 'g',
    this.macro,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final over = goal > 0 && eaten > goal;
    final color = over ? k.over : (macro?.color(k) ?? k.accent);
    final frac = goal <= 0 ? 0.0 : (eaten / goal).clamp(0.0, 1.0);
    String fmt(double v) => v < 10 && v != v.roundToDouble()
        ? KFormat.decimal(v)
        : KFormat.integer(v);
    return Semantics(
      label: '$name ${fmt(eaten)} of ${fmt(goal)} $unit${over ? ', over' : ''}',
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Row(
          children: [
            SizedBox(
              width: 62,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KType.callout.copyWith(color: k.ink),
              ),
            ),
            const SizedBox(width: KSpace.s3),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(KRadius.full),
                child: Container(
                  height: KSize.barH,
                  color: k.track,
                  alignment: Alignment.centerLeft,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: frac),
                    duration: context.reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 500),
                    curve: KMotion.growCurve,
                    builder: (_, v, _) => FractionallySizedBox(
                      widthFactor: v,
                      child: Container(
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(KRadius.full),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: KSpace.s3),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 96),
              child: KOver(
                value: fmt(eaten),
                of: '${fmt(goal)} $unit',
                over: over,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "121 / 220 g": a tracked figure in num-sm, then the reference in label.
class KOver extends StatelessWidget {
  final String value;
  final String of;
  final bool over;
  final bool muted;
  final TextAlign align;

  const KOver({
    super.key,
    required this.value,
    required this.of,
    this.over = false,
    this.muted = false,
    this.align = TextAlign.right,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: value,
            style: muted
                ? KType.label.copyWith(color: k.ink2)
                : KType.numSm.copyWith(color: over ? k.over : k.ink),
          ),
          TextSpan(
            text: ' / $of',
            style: KType.label.copyWith(color: k.ink2),
          ),
        ],
      ),
      textAlign: align,
      maxLines: 1,
    );
  }
}

/// The 8 px macro swatch with its number, used in meal headers.
class KSwatch extends StatelessWidget {
  final KMacro macro;
  final String value;

  const KSwatch({super.key, required this.macro, required this.value});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: macro.color(k),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(value, style: KType.numXs.copyWith(color: k.ink2)),
      ],
    );
  }
}

/// A number with its label above and its context below. [hero] uses
/// num-hero: exactly one per screen.
class KStat extends StatelessWidget {
  final String label;
  final String value;
  final String? unit;
  final String? sub;
  final bool over;
  final TextStyle? style;

  const KStat({
    super.key,
    required this.label,
    required this.value,
    this.unit,
    this.sub,
    this.over = false,
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final numStyle = (style ?? KType.numHero).copyWith(
      color: over ? k.over : k.ink,
    );
    return Semantics(
      label:
          '$label $value${unit != null ? ' $unit' : ''}${sub != null ? ', $sub' : ''}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: KType.callout.copyWith(color: k.ink2)),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: value, style: numStyle),
                if (unit != null)
                  TextSpan(
                    text: ' $unit',
                    style: KType.callout.copyWith(
                      color: k.ink2,
                      letterSpacing: 0,
                    ),
                  ),
              ],
            ),
            maxLines: 1,
          ),
          if (sub != null)
            Text(sub!, style: KType.callout.copyWith(color: k.ink2)),
        ],
      ),
    );
  }
}

/// Today's water as segments of 250 ml.
class KWaterBar extends StatelessWidget {
  final int ml;
  final int goalMl;
  final int segmentMl;

  const KWaterBar({
    super.key,
    required this.ml,
    required this.goalMl,
    this.segmentMl = 250,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final count = math.max(1, (goalMl / segmentMl).round());
    final on = (ml / segmentMl).floor();
    return Semantics(
      label: '${KFormat.litres(ml)} of ${KFormat.litres(goalMl)} litres',
      excludeSemantics: true,
      child: SizedBox(
        height: 20,
        child: Row(
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: AnimatedContainer(
                  duration: context.reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  decoration: BoxDecoration(
                    color: i < on ? k.accent : k.track,
                    borderRadius: BorderRadius.circular(KRadius.xs),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One day: date in a 36 px circle (ink when selected) and a 16 px mark of
/// how much of the calorie goal was eaten. Shared by WeekStrip and Calendar.
class KDayCell extends StatelessWidget {
  final DateTime day;
  final double fraction;
  final bool selected;
  final bool future;
  final bool showWeekday;
  final VoidCallback? onTap;

  const KDayCell({
    super.key,
    required this.day,
    required this.fraction,
    this.selected = false,
    this.future = false,
    this.showWeekday = true,
    this.onTap,
  });

  static const _dow = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _dowLong = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final over = fraction > 1;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${_dowLong[day.weekday - 1]} ${day.day}${over ? ', over goal' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: KSize.tapMin),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showWeekday) ...[
                  Text(
                    _dow[day.weekday - 1],
                    style: KType.caption.copyWith(color: k.ink3),
                  ),
                  const SizedBox(height: 4),
                ],
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? k.ink : Colors.transparent,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${day.day}',
                    style: KType.numSm.copyWith(
                      height: 1,
                      color: selected ? k.bg : (future ? k.ink3 : k.ink),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(KRadius.full),
                  child: Container(
                    width: 16,
                    height: 3,
                    color: k.track,
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: future ? 0 : fraction.clamp(0.0, 1.0),
                      heightFactor: 1,
                      child: Container(color: over ? k.over : k.accent),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The current week under the Today title, Monday first.
class KWeekStrip extends StatelessWidget {
  final DateTime selected;
  final DateTime today;
  final double Function(DateTime day) fractionOf;
  final ValueChanged<DateTime> onSelect;

  const KWeekStrip({
    super.key,
    required this.selected,
    required this.today,
    required this.fractionOf,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final monday = DateUtils.dateOnly(
      selected,
    ).subtract(Duration(days: selected.weekday - 1));
    return Semantics(
      identifier: 'today-week-strip',
      container: true,
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Expanded(
              child: Builder(
                builder: (_) {
                  final d = monday.add(Duration(days: i));
                  return KDayCell(
                    day: d,
                    fraction: fractionOf(d),
                    selected: DateUtils.isSameDay(d, selected),
                    future: d.isAfter(DateUtils.dateOnly(today)),
                    onTap: () => onSelect(d),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// A month of days in seven columns, Monday first. Weekday letters sit once
/// above the grid.
class KCalendar extends StatelessWidget {
  final DateTime month;
  final DateTime selected;
  final DateTime today;
  final double Function(DateTime day) fractionOf;
  final ValueChanged<DateTime> onSelect;

  const KCalendar({
    super.key,
    required this.month,
    required this.selected,
    required this.today,
    required this.fractionOf,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final first = DateTime(month.year, month.month);
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final lead = first.weekday - 1;
    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (var d = 1; d <= days; d++)
        Builder(
          builder: (_) {
            final day = DateTime(month.year, month.month, d);
            return KDayCell(
              day: day,
              fraction: fractionOf(day),
              selected: DateUtils.isSameDay(day, selected),
              future: day.isAfter(DateUtils.dateOnly(today)),
              showWeekday: false,
              onTap: () => onSelect(day),
            );
          },
        ),
    ];
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 7) {
      final row = cells.sublist(i, math.min(i + 7, cells.length));
      while (row.length < 7) {
        row.add(const SizedBox.shrink());
      }
      rows.add(Row(children: [for (final c in row) Expanded(child: c)]));
      rows.add(const SizedBox(height: KSpace.s1));
    }
    return Column(
      children: [
        Row(
          children: [
            for (final l in KDayCell._dow)
              Expanded(
                child: Center(
                  child: Text(l, style: KType.caption.copyWith(color: k.ink3)),
                ),
              ),
          ],
        ),
        const SizedBox(height: KSpace.s2),
        ...rows,
      ],
    );
  }
}
