import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/label_scan/domain/label_frame.dart';
import 'package:opennutritracker/features/label_scan/domain/label_result.dart';

const _per100 =
    '{"basis":"per_100g","serving_size_g":null,"energy_kcal":389,'
    '"fat_g":7,"saturated_fat_g":1.3,"carbs_g":66,"sugars_g":1.1,'
    '"fibre_g":10,"protein_g":13.5,"salt_g":0.02,"sodium_mg":null}';

void main() {
  _frameTests();
  test('bare JSON per 100 g', () {
    final r = parseLabelReply(_per100);
    expect(r.kcal, 389);
    expect(r.proteinG, 13.5);
    expect(r.perServing, isFalse);
    expect(r.saltG, 0.02);
    expect(r.sodiumMgPer100, closeTo(8, 0.001));
    expect(r.energyFromKj, isFalse);
  });

  test('fenced JSON', () {
    final r = parseLabelReply('```json\n$_per100\n```');
    expect(r.kcal, 389);
  });

  test('extra prose around the object', () {
    final r = parseLabelReply(
      'Here is the label {as requested}:\n$_per100\nHope that helps {x}.',
    );
    expect(r.fatG, 7);
  });

  test('nulls stay null', () {
    final r = parseLabelReply(
      '{"basis":"per_100g","energy_kcal":120,"fat_g":null,"protein_g":5}',
    );
    expect(r.kcal, 120);
    expect(r.fatG, isNull);
    expect(r.carbsG, isNull);
    expect(r.valueCount, 2);
  });

  test('kJ only is converted to kcal', () {
    final r = parseLabelReply(
      '{"basis":"per_100g","energy_kj":1674,"protein_g":5}',
    );
    expect(r.kcal, closeTo(400.1, 0.1));
    expect(r.energyFromKj, isTrue);
  });

  test('model-reported kJ conversion is surfaced', () {
    final r = parseLabelReply(
      '{"basis":"per_100g","energy_kcal":400,"energy_from_kj":true}',
    );
    expect(r.energyFromKj, isTrue);
  });

  test('per serving with serving size scales to per 100 g', () {
    final r = parseLabelReply(
      '{"basis":"per_serving","serving_size_g":40,"energy_kcal":160,'
      '"fat_g":4,"carbs_g":24,"protein_g":6,"salt_g":0.5}',
    );
    expect(r.perServing, isFalse);
    expect(r.scaledFromServing, isTrue);
    expect(r.servingG, 40);
    expect(r.kcal, 400);
    expect(r.fatG, 10);
    expect(r.saltG, closeTo(1.25, 1e-9));
  });

  test('per serving without serving size stays per serving', () {
    final r = parseLabelReply(
      '{"basis":"per_serving","serving_size_g":null,"energy_kcal":250,'
      '"fat_g":12}',
    );
    expect(r.perServing, isTrue);
    expect(r.kcal, 250);
    expect(r.sodiumMgPer100, isNull);
  });

  test('sodium converts to salt (salt = sodium x 2.5)', () {
    final r = parseLabelReply(
      '{"basis":"per_100g","energy_kcal":100,"sodium_mg":400}',
    );
    expect(r.saltG, closeTo(1.0, 1e-9));
    expect(r.sodiumMgPer100, closeTo(400, 1e-9));
  });

  test('salt wins when both are given', () {
    final r = parseLabelReply(
      '{"basis":"per_100g","energy_kcal":100,"salt_g":2,"sodium_mg":10}',
    );
    expect(r.saltG, 2);
  });

  test('out of range values are dropped, others kept', () {
    final r = parseLabelReply(
      '{"basis":"per_100g","energy_kcal":2000,"fat_g":150,"protein_g":10,'
      '"carbs_g":-3}',
    );
    expect(r.kcal, isNull);
    expect(r.fatG, isNull);
    expect(r.carbsG, isNull);
    expect(r.proteinG, 10);
    expect(r.dropped, containsAll(['energy_kcal', 'fat_g', 'carbs_g']));
  });

  test('numbers written as strings and traces', () {
    final r = parseLabelReply(
      '{"basis":"per_100g","energy_kcal":"250 kcal","fat_g":"12,5 g",'
      '"sugars_g":"<0.5"}',
    );
    expect(r.kcal, 250);
    expect(r.fatG, 12.5);
    expect(r.sugarsG, 0);
  });

  test('garbage throws', () {
    expect(
      () => parseLabelReply('sorry, cannot read'),
      throwsA(isA<LabelParseException>()),
    );
    expect(() => parseLabelReply(''), throwsA(isA<LabelParseException>()));
    expect(
      () => parseLabelReply('{broken'),
      throwsA(isA<LabelParseException>()),
    );
    expect(
      () => parseLabelReply('[1,2,3]'),
      throwsA(isA<LabelParseException>()),
    );
  });

  test('all nulls (not a label) throws', () {
    expect(
      () => parseLabelReply('{"basis":"per_100g","energy_kcal":null}'),
      throwsA(isA<LabelParseException>()),
    );
  });
}

void _frameTests() {
  test('coverCrop matches what a cover-fitted frame shows', () {
    // Portrait 3:4 photo into a 4:5 frame: full width, a band of the height.
    final a = coverCrop(frameAspect: 0.8, imageAspect: 0.75);
    expect(a.width, 1);
    expect(a.height, closeTo(0.75 / 0.8, 1e-9));
    expect(a.top, closeTo((1 - a.height) / 2, 1e-9));
    // A landscape photo is cut at the sides instead.
    final b = coverCrop(frameAspect: 0.8, imageAspect: 1.6);
    expect(b.height, 1);
    expect(b.width, closeTo(0.5, 1e-9));
  });
}
