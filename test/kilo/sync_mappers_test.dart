import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_slot_dbo.dart';
import 'package:opennutritracker/core/data/dbo/profile_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_gender_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_pal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_weight_goal_dbo.dart';
import 'package:opennutritracker/features/sync/data/sync_mappers.dart';
import 'package:opennutritracker/features/train/data/train_dbo.dart';

const _pid = '11111111-1111-4111-8111-111111111111';
const _id = '22222222-2222-4222-8222-222222222222';

MealDBO _meal({String? localImagePath}) => MealDBO(
  code: '123',
  name: 'Oats',
  brands: null,
  thumbnailImageUrl: null,
  mainImageUrl: null,
  url: null,
  mealQuantity: '100',
  mealUnit: 'g',
  servingQuantity: null,
  servingUnit: 'g',
  servingSize: null,
  nutriments: MealNutrimentsDBO(
    energyKcal100: 380,
    carbohydrates100: 60,
    fat100: 7,
    proteins100: 13,
    sugars100: 1,
    saturatedFat100: 1,
    fiber100: 10,
  ),
  source: MealSourceDBO.custom,
  localImagePath: localImagePath,
);

/// Through JSON text, as the wire does it.
Map<String, dynamic> _wire(Map<String, dynamic> m) =>
    jsonDecode(jsonEncode(m)) as Map<String, dynamic>;

void main() {
  final t0 = DateTime.utc(2026, 11, 1, 8);
  final t1 = DateTime.utc(2026, 11, 20, 9, 30);

  test('routine round trip keeps exercises, order and timestamps', () {
    final d = RoutineDBO(
      id: _id,
      name: 'Push',
      order: 2,
      createdAt: t0,
      updatedAt: t1,
      exercises: [
        RoutineExerciseDBO(
          exerciseId: '0025',
          exerciseName: 'Bench press',
          sets: 3,
          warmupSets: 1,
          substituteIds: ['0047'],
          substituteNames: ['Dumbbell bench press'],
        ),
      ],
    );
    final row = SyncMappers.routineToRow(d, _pid)!;
    expect(row.updatedAt, t1);
    expect(row.data['profile_id'], _pid);
    final back = SyncMappers.routineFromRow({
      ..._wire(row.data),
      'created_at': t0.toIso8601String(),
      'updated_at': t1.toIso8601String(),
      'deleted_at': null,
    });
    expect(back.name, 'Push');
    expect(back.order, 2);
    expect(back.exercises.single.exerciseName, 'Bench press');
    expect(back.exercises.single.warmupSets, 1);
    expect(back.exercises.single.substituteIds, ['0047']);
    expect(back.exercises.single.substituteNames, ['Dumbbell bench press']);
    expect(back.updatedAt, t1);
    expect(back.deletedAt, isNull);
  });

  test('a non-uuid id is left out of sync', () {
    final d = RoutineDBO(
      id: 'abc',
      name: 'x',
      order: 0,
      exercises: [],
      createdAt: t0,
      updatedAt: t0,
    );
    expect(SyncMappers.routineToRow(d, _pid), isNull);
  });

  test('workout round trip keeps sets, warm-ups and clip ids', () {
    final d = WorkoutDBO(
      id: _id,
      routineId: null,
      name: 'Workout',
      startedAt: t0,
      finishedAt: t1,
      updatedAt: t1,
      exercises: [
        WorkoutExerciseDBO(
          id: 'we1',
          exerciseId: '0025',
          exerciseName: 'Bench press',
          sets: [
            SetDBO(id: 's1', isWarmup: true, weightKg: 40, reps: 8, done: true),
            SetDBO(
              id: 's2',
              isWarmup: false,
              weightKg: 82.5,
              reps: 5,
              done: true,
              completedAt: t1,
              clipId: 'c1',
            ),
          ],
        ),
      ],
    );
    final row = SyncMappers.workoutToRow(d, _pid)!;
    final back = SyncMappers.workoutFromRow({
      ..._wire(row.data),
      'created_at': t0.toIso8601String(),
      'updated_at': t1.toIso8601String(),
      'deleted_at': null,
    });
    expect(back.finishedAt!.toUtc(), t1);
    final sets = back.exercises.single.sets;
    expect(sets.map((s) => s.isWarmup), [true, false]);
    expect(sets[1].weightKg, 82.5);
    expect(sets[1].clipId, 'c1');
    expect(sets[1].completedAt!.toUtc(), t1);
  });

  test('a soft-deleted workout carries deleted_at', () {
    final d = WorkoutDBO(
      id: _id,
      name: 'W',
      startedAt: t0,
      updatedAt: t1,
      deletedAt: t1,
      exercises: [],
    );
    expect(SyncMappers.workoutToRow(d, _pid)!.deletedAt, t1);
  });

  test('intake round trip keeps the food snapshot, slot and time', () {
    final d = IntakeDBO(
      id: _id,
      unit: 'g',
      amount: 60,
      type: IntakeTypeDBO.breakfast,
      meal: _meal(),
      dateTime: DateTime.utc(2026, 11, 27, 7, 45),
      mealSlotId: 'slot-1',
    );
    final row = SyncMappers.intakeToRow(d, _pid)!;
    expect(row.data['meal_slot_id'], 'slot-1');
    expect(row.data['amount'], 60);
    expect(row.data['day'], '2026-11-27');
    final back = SyncMappers.intakeFromRow(_wire(row.data));
    expect(back.id, _id);
    expect(back.meal.name, 'Oats');
    expect(back.meal.nutriments.energyKcal100, 380);
    expect(back.dateTime.toUtc(), DateTime.utc(2026, 11, 27, 7, 45));
    expect(back.mealSlotId, 'slot-1');
  });

  test('custom food leaves the device photo path out and keeps it locally', () {
    final row = SyncMappers.customFoodToRow(
      _meal(localImagePath: 'photos/food/123.webp'),
    )!;
    expect(row.key, '123');
    expect((row.data['data'] as Map).containsKey('localImagePath'), isFalse);
    final back = SyncMappers.customFoodFromRow(
      _wire(row.data),
      localImagePath: 'photos/food/123.webp',
    );
    expect(back.name, 'Oats');
    expect(back.localImagePath, 'photos/food/123.webp');
  });

  test('meal slot maps order, share and macro goals', () {
    final s = MealSlotDBO(
      id: 'slot-1',
      name: 'Pre-workout',
      order: 2,
      shareOfDayPct: 10,
      legacyType: IntakeTypeDBO.lunch,
      proteinGoalG: 20,
    );
    final row = SyncMappers.mealSlotToRow(s, _pid);
    expect(row.match, {'id': 'slot-1', 'profile_id': _pid});
    final back = SyncMappers.mealSlotFromRow({
      ..._wire(row.data),
      'updated_at': t1.toIso8601String(),
    });
    expect(back.order, 2);
    expect(back.shareOfDayPct, 10);
    expect(back.proteinGoalG, 20);
    expect(back.carbsGoalG, isNull);
    expect(back.legacyType, IntakeTypeDBO.lunch);
  });

  test('weight and day rows have stable derived ids', () {
    final a = SyncMappers.weightToRow('2026-11-27', 81.4, _pid);
    final b = SyncMappers.weightToRow('2026-11-27', 81.0, _pid);
    expect(a.data['id'], b.data['id']);
    expect(a.hash, isNot(b.hash));
    final day = SyncMappers.dayToRow(
      '2026-11-27',
      _pid,
      calorieGoal: 2200,
      waterMl: 1500,
      note: 'Good day',
    );
    expect(day.data['water_ml'], 1500);
    expect(day.data['note'], 'Good day');
    expect(day.data['id'], isNot(a.data['id']));
  });

  test('user body stats round trip', () {
    final u = UserDBO(
      birthday: DateTime.utc(1990, 5, 3),
      heightCM: 180,
      weightKG: 82.5,
      gender: UserGenderDBO.male,
      goal: UserWeightGoalDBO.loseWeight,
      pal: UserPALDBO.values.first,
      targetWeightKg: 78,
      caloriesTaperEnabled: true,
    );
    final back = SyncMappers.userFromJson(_wire(SyncMappers.userToJson(u)));
    expect(back.heightCM, 180);
    expect(back.weightKG, 82.5);
    expect(back.goal, UserWeightGoalDBO.loseWeight);
    expect(back.pal, UserPALDBO.values.first);
    expect(back.targetWeightKg, 78);
    expect(back.caloriesTaperEnabled, isTrue);
    expect(back.caloriesProfile, isNull);
  });

  test('the first profile has the same sync id on every device', () {
    ProfileDBO p(String id, String suffix) =>
        ProfileDBO(id: id, name: '', createdAt: t0, boxSuffix: suffix);
    expect(
      SyncMappers.profileSyncId(p('aaa', '')),
      SyncMappers.profileSyncId(p('bbb', '')),
    );
    expect(SyncMappers.profileSyncId(p(_id, 'x1')), _id);
  });
}
