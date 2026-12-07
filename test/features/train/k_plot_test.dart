import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/design/kilo.dart';

void main() {
  const cols = [
    KPlotColumn(label: '5 Nov', weights: [55, 55, 52.5], reps: [8, 8, 10]),
    KPlotColumn(label: '9', weights: [57.5, 57.5, 55, 55], reps: [8, 7, 8, 8]),
    KPlotColumn(label: '12', weights: [60], reps: [5]),
  ];

  test('one column per workout, one dot per working set, in order', () {
    final l = KPlotLayout.compute(cols, KPlotMode.weight, const Size(350, 240));
    expect(l.dots.length, 3);
    expect([for (final d in l.dots) d.length], [3, 4, 1]);
    for (var c = 0; c < 3; c++) {
      final xs = [for (final p in l.dots[c]) p.dx];
      expect(xs, orderedEquals([...xs]..sort()));
      for (final p in l.dots[c]) {
        expect(p.dx, greaterThan(KPlotLayout.axisWidth + l.columnWidth * c));
        expect(p.dx, lessThan(KPlotLayout.axisWidth + l.columnWidth * (c + 1)));
      }
    }
  });

  test('columns are at least 44 wide and heavier sets sit higher', () {
    final l = KPlotLayout.compute(cols, KPlotMode.weight, const Size(100, 240));
    expect(l.columnWidth, greaterThanOrEqualTo(44));
    expect(l.dots[2][0].dy, lessThan(l.dots[0][2].dy));
    expect(cols[0].topIndex, 0);
  });

  test('reps mode plots reps; a tap maps to its column', () {
    final l = KPlotLayout.compute(cols, KPlotMode.reps, const Size(350, 240));
    expect(l.dots[0][2].dy, lessThan(l.dots[0][0].dy));
    expect(l.columnAt(KPlotLayout.axisWidth + 1), 0);
    expect(l.columnAt(KPlotLayout.axisWidth + l.columnWidth * 2 + 1), 2);
  });

  testWidgets('KPlot selects on tap and describes itself', (tester) async {
    int? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildKiloTheme(Brightness.light),
        home: Scaffold(
          body: KPlot(
            columns: cols,
            mode: KPlotMode.weight,
            selected: 2,
            onSelect: (i) => picked = i,
          ),
        ),
      ),
    );
    await tester.tapAt(
      tester.getTopLeft(find.byType(KPlot)) +
          const Offset(KPlotLayout.axisWidth + 5, 50),
    );
    expect(picked, 0);
    expect(
      find.bySemanticsLabel(RegExp('Chart of the last 3 workouts')),
      findsOneWidget,
    );
  });
}
