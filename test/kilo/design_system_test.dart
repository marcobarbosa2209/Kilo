import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/design/kilo.dart';

Widget _app(Widget child, {Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: buildKiloTheme(brightness),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  group('KFormat', () {
    test('thousands take a comma, a space before the unit', () {
      expect(KFormat.kcal(2200), '2,200 kcal');
      expect(KFormat.grams(165.4), '165 g');
    });

    test('kilograms keep one decimal only when there is one', () {
      expect(KFormat.kg(62.5), '62.5 kg');
      expect(KFormat.kg(60), '60 kg');
    });

    test('a set reads weight then reps', () {
      expect(KFormat.set(62.5, 8), '62.5 x 8');
    });

    test('water in litres', () {
      expect(KFormat.litres(1250), '1.25');
      expect(KFormat.litres(2500), '2.5');
    });
  });

  group('tokens', () {
    test('accent is the design blue in both themes', () {
      expect(KiloColors.light.accent, const Color(0xFF2449DE));
      expect(KiloColors.dark.accent, const Color(0xFF6380F6));
    });

    test('numbers use Archivo Narrow with tabular figures', () {
      expect(KType.numHero.fontFamily, 'Archivo Narrow');
      expect(KType.numHero.fontSize, 76);
      expect(
        KType.numSm.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
    });

    test('the theme exposes the Kilo colours', () {
      final theme = buildKiloTheme(Brightness.dark);
      expect(theme.extension<KiloColors>(), KiloColors.dark);
      expect(theme.scaffoldBackgroundColor, KiloColors.dark.bg);
    });
  });

  group('selection is ink, never blue', () {
    testWidgets('selected segment fills with ink', (tester) async {
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 300,
            child: KSegmented<int>(
              options: const [(0, 'Percent'), (1, 'Grams')],
              selected: 1,
              onChanged: (_) {},
            ),
          ),
        ),
      );
      final boxes = tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .map((c) => (c.decoration as BoxDecoration?)?.color)
          .toList();
      expect(boxes, contains(KiloColors.light.ink));
      expect(boxes, isNot(contains(KiloColors.light.accent)));
    });

    testWidgets('switch on is ink', (tester) async {
      await tester.pumpWidget(_app(KSwitch(value: true, onChanged: (_) {})));
      final track = tester.widget<AnimatedContainer>(
        find.byType(AnimatedContainer).first,
      );
      expect((track.decoration as BoxDecoration).color, KiloColors.light.ink);
    });
  });

  testWidgets('a disabled button is not blue', (tester) async {
    await tester.pumpWidget(_app(const KButton('Save food', onPressed: null)));
    final box = tester.widget<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );
    expect((box.decoration as BoxDecoration).color, KiloColors.light.track);
  });

  testWidgets('the ring turns over at the goal', (tester) async {
    await tester.pumpWidget(_app(const KRing(fraction: 1.2)));
    await tester.pumpAndSettle();
    expect(find.byType(KRing), findsOneWidget);
  });
}
