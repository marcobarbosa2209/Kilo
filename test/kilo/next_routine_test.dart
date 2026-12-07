import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/presentation/train_ui.dart';

Routine _r(String id, int order) =>
    Routine(id: id, name: id, order: order, exercises: const []);

Workout _w(String? routineId, int day, {bool done = true}) {
  final at = DateTime(2026, 11, day, 18);
  return Workout(
    id: 'w$day',
    routineId: routineId,
    name: 'w',
    startedAt: at,
    finishedAt: done ? at.add(const Duration(minutes: 50)) : null,
    exercises: const [],
  );
}

void main() {
  final routines = [_r('legs', 2), _r('push', 0), _r('pull', 1)];

  test('no routines gives null', () {
    expect(NextRoutine.pick(const [], [_w('push', 1)]), isNull);
  });

  test('no finished workouts gives the first routine in order', () {
    expect(NextRoutine.pick(routines, const [])!.id, 'push');
  });

  test('the routine after the most recently finished one', () {
    final done = [_w('push', 20), _w('pull', 22)];
    expect(NextRoutine.pick(routines, done)!.id, 'legs');
  });

  test('wraps around after the last routine', () {
    expect(NextRoutine.pick(routines, [_w('legs', 24)])!.id, 'push');
  });

  test('ignores empty workouts, deleted routines and unfinished ones', () {
    final done = [
      _w(null, 26),
      _w('gone', 25),
      _w('pull', 27, done: false),
      _w('push', 24),
    ];
    expect(NextRoutine.pick(routines, done)!.id, 'pull');
  });
}
