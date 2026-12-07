import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/design/kilo.dart';

Widget _row({
  bool warmup = false,
  bool done = false,
  double? weight,
  int? reps,
  double? lastWeight = 60,
  int? lastReps = 8,
}) => MaterialApp(
  theme: buildKiloTheme(Brightness.light),
  home: Scaffold(
    body: KSetTable(
      children: [
        KSetRow(
          label: warmup ? 'W' : '1',
          warmup: warmup,
          done: done,
          weight: weight,
          reps: reps,
          lastWeight: lastWeight,
          lastReps: lastReps,
          onToggle: () {},
          clip: const KClip(label: 'Record'),
          semanticsLabel: warmup ? 'Warm-up set' : 'Set 1',
          semanticsId: 'set-a',
        ),
      ],
    ),
  ),
);

Color? _rowTint(WidgetTester t) {
  final c = t.widget<AnimatedContainer>(find.byType(AnimatedContainer).first);
  return (c.decoration as BoxDecoration).color;
}

void main() {
  testWidgets('empty row shows last time as placeholders', (t) async {
    await t.pumpWidget(_row());
    expect(find.text('60 x 8'), findsOneWidget);
    final fields = t.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields[0].decoration!.hintText, '60');
    expect(fields[1].decoration!.hintText, '8');
    expect(_rowTint(t), Colors.transparent);
    expect(find.textContaining('+'), findsNothing);
  });

  testWidgets('done row tints accent-soft and shows the values', (t) async {
    await t.pumpWidget(_row(done: true, weight: 60, reps: 8));
    expect(_rowTint(t), KiloColors.light.accentSoft);
    final fields = t.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields[0].controller!.text, '60');
    expect(fields[1].controller!.text, '8');
  });

  testWidgets('done warm-up tints sunken with an ink check', (t) async {
    await t.pumpWidget(_row(warmup: true, done: true, weight: 40, reps: 10));
    expect(_rowTint(t), KiloColors.light.bgSunken);
    final inkChecks = t
        .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
        .where(
          (c) =>
              (c.decoration as BoxDecoration?)?.color == KiloColors.light.ink,
        );
    expect(inkChecks, hasLength(1));
    expect(find.text('W'), findsOneWidget);
  });

  testWidgets('delta shows when today beats last time', (t) async {
    await t.pumpWidget(_row(done: true, weight: 62.5, reps: 8));
    expect(find.textContaining('+2.5', findRichText: true), findsOneWidget);
  });

  test('delta rules', () {
    expect(KSetRow.deltaText(62.5, 60, false), '+2.5');
    expect(KSetRow.deltaText(60, 60, false), isNull);
    expect(KSetRow.deltaText(55, 60, false), isNull);
    expect(KSetRow.deltaText(80, 60, true), isNull);
    expect(KSetRow.deltaText(null, 60, false), isNull);
  });
}
