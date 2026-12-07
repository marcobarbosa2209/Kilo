import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/log_food/domain/salt_sodium.dart';

void main() {
  test('1 g of salt is 400 mg of sodium', () {
    expect(saltToSodiumMgPer100(1), closeTo(400, 1e-9));
    expect(saltToSodiumMgPer100(0), 0);
  });

  test('sodium to salt is the inverse', () {
    expect(sodiumMgPer100ToSalt(400), closeTo(1, 1e-9));
    for (final salt in [0.02, 0.5, 1.3, 12.0]) {
      expect(
        sodiumMgPer100ToSalt(saltToSodiumMgPer100(salt)),
        closeTo(salt, 1e-9),
      );
    }
  });
}
