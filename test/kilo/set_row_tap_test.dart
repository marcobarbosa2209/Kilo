import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/design/kilo.dart';

void main() {
  testWidgets('tapping the check inside a Dismissible toggles', (t) async {
    var toggles = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: buildKiloTheme(Brightness.light),
        home: Scaffold(
          body: Dismissible(
            key: const ValueKey('s'),
            direction: DismissDirection.endToStart,
            child: KSetRow(
              label: '1',
              warmup: false,
              done: false,
              lastWeight: 60,
              lastReps: 8,
              semanticsLabel: 'Set 1',
              semanticsId: 'set-1',
              onToggle: () => toggles++,
              clip: const SizedBox(),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.bySemanticsIdentifier('set-1-done'));
    await t.pump();
    expect(toggles, 1);
  });
}
