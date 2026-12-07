// Round trip against the LOCAL Supabase stack (backend/, `supabase start`).
// Skipped automatically when http://127.0.0.1:55421 is unreachable. The keys
// below are the Supabase CLI's well-known local demo keys, not secrets.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_nutriments_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_slot_dbo.dart';
import 'package:opennutritracker/core/data/dbo/profile_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/saved_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/tracked_day_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_gender_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_pal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_weight_goal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/water_intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/weight_log_dbo.dart';
import 'package:opennutritracker/features/sync/data/hive_sync_adapters.dart';
import 'package:opennutritracker/features/sync/data/supabase_sync_remote.dart';
import 'package:opennutritracker/features/sync/data/sync_engine.dart';
import 'package:opennutritracker/features/sync/domain/sync_models.dart';
import 'package:opennutritracker/features/train/data/train_dbo.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_test_setup.dart';

const _url = 'http://127.0.0.1:55421';
// Local stack keys come from `supabase status` (never commit them):
//   flutter test test/kilo/sync_local_stack_test.dart --dart-define=KILO_TEST_ANON_KEY=... --dart-define=KILO_TEST_SERVICE_KEY=...
const _anon = String.fromEnvironment('KILO_TEST_ANON_KEY');
const _service = String.fromEnvironment('KILO_TEST_SERVICE_KEY');

const _routineId = 'aaaaaaaa-0000-4000-8000-000000000001';
const _workoutId = 'aaaaaaaa-0000-4000-8000-000000000002';
const _intakeId = 'aaaaaaaa-0000-4000-8000-000000000003';
const _intakeId2 = 'aaaaaaaa-0000-4000-8000-000000000004';

class _TrainHive extends FakeHiveDBProvider {
  final Box<RoutineDBO> routines;
  final Box<WorkoutDBO> workouts;
  final Box<CustomExerciseDBO> exercises;
  final Box<ClipDBO> clips;

  _TrainHive({
    required this.routines,
    required this.workouts,
    required this.exercises,
    required this.clips,
    super.activeProfileId,
    super.profileBox,
    super.appConfigBox,
    super.configBox,
    super.userBox,
    super.intakeBox,
    super.trackedDayBox,
    super.weightLogBox,
    super.waterIntakeBox,
    super.customMealBox,
    super.recipeBox,
    super.savedMealBox,
  });

  @override
  Box<RoutineDBO> get routineBox => routines;
  @override
  Box<WorkoutDBO> get workoutBox => workouts;
  @override
  Box<CustomExerciseDBO> get customExerciseBox => exercises;
  @override
  Box<ClipDBO> get clipBox => clips;
}

Future<_TrainHive> _device(String tag, String profileId) async {
  Future<Box<T>> open<T>(String n) => Hive.openBox<T>('${tag}_$n');
  return _TrainHive(
    activeProfileId: profileId,
    profileBox: await open<ProfileDBO>('profile'),
    appConfigBox: await open<ConfigDBO>('app'),
    configBox: await open<ConfigDBO>('config'),
    userBox: await open<UserDBO>('user'),
    intakeBox: await open<IntakeDBO>('intake'),
    trackedDayBox: await open<TrackedDayDBO>('day'),
    weightLogBox: await open<WeightLogDBO>('weight'),
    waterIntakeBox: await open<WaterIntakeDBO>('water'),
    customMealBox: await open<MealDBO>('custom'),
    recipeBox: await open<RecipeDBO>('recipe'),
    savedMealBox: await open<SavedMealDBO>('saved'),
    routines: await open<RoutineDBO>('routine'),
    workouts: await open<WorkoutDBO>('workout'),
    exercises: await open<CustomExerciseDBO>('exercise'),
    clips: await open<ClipDBO>('clip'),
  );
}

MealDBO _meal() => MealDBO(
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
);

Future<bool> _reachable() async {
  try {
    final s = await Socket.connect(
      '127.0.0.1',
      55421,
      timeout: const Duration(seconds: 2),
    );
    s.destroy();
    return true;
  } catch (_) {
    return false;
  }
}

Future<Map<String, dynamic>> _admin(
  String method,
  String path, [
  Map<String, dynamic>? body,
]) async {
  final c = HttpClient();
  final req = await c.openUrl(method, Uri.parse('$_url$path'));
  req.headers
    ..set('apikey', _service)
    ..set('Authorization', 'Bearer $_service')
    ..contentType = ContentType.json;
  if (body != null) req.write(jsonEncode(body));
  final res = await req.close();
  final text = await res.transform(utf8.decoder).join();
  c.close();
  return text.isEmpty ? {} : jsonDecode(text) as Map<String, dynamic>;
}

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  // flutter_test blocks real HTTP by default.
  HttpOverrides.global = null;
  final up = await _reachable();

  group(
    'sync against the local Supabase stack',
    skip: up ? false : 'local Supabase is not running on 127.0.0.1:55421',
    () {
      late Directory dir;
      late SupabaseClient clientA, clientB, clientOther;
      late String uidA, uidOther;
      late _TrainHive a, b;
      late SyncEngine engineA, engineB;

      Future<SyncReport> syncA() =>
          engineA.syncAll(HiveSyncAdapters.forActiveProfile(a));
      Future<SyncReport> syncB() =>
          engineB.syncAll(HiveSyncAdapters.forActiveProfile(b));

      Future<SupabaseClient> signedIn(String email) async {
        final c = SupabaseClient(_url, _anon);
        await c.auth.signInWithPassword(email: email, password: 'pw-123456');
        return c;
      }

      setUpAll(() async {
        dir = await Directory.systemTemp.createTemp('kilo_sync_');
        Hive.init(dir.path);
        registerHiveAdaptersOnce();
        final stamp = DateTime.now().microsecondsSinceEpoch;
        final emailA = 'sync-a-$stamp@example.test';
        final emailO = 'sync-o-$stamp@example.test';
        uidA =
            (await _admin('POST', '/auth/v1/admin/users', {
                  'email': emailA,
                  'password': 'pw-123456',
                  'email_confirm': true,
                }))['id']
                as String;
        uidOther =
            (await _admin('POST', '/auth/v1/admin/users', {
                  'email': emailO,
                  'password': 'pw-123456',
                  'email_confirm': true,
                }))['id']
                as String;
        clientA = await signedIn(emailA);
        clientB = await signedIn(emailA); // the same account, other phone
        clientOther = await signedIn(emailO);
        engineA = SyncEngine(
          SupabaseSyncRemote(clientA),
          MemorySyncStateStore(),
        );
        engineB = SyncEngine(
          SupabaseSyncRemote(clientB),
          MemorySyncStateStore(),
        );
        a = await _device('a', 'local-a');
        b = await _device('b', 'local-b');
      });

      tearDownAll(() async {
        await _admin('DELETE', '/auth/v1/admin/users/$uidA');
        await _admin('DELETE', '/auth/v1/admin/users/$uidOther');
        await Hive.close();
        await dir.delete(recursive: true);
      });

      test('phone A pushes profile, slots, routine, workout, intake, '
          'weight, day, custom food', () async {
        final t = DateTime.now();
        await a.profileBox.put(
          'local-a',
          ProfileDBO(id: 'local-a', name: 'Alex', createdAt: t, boxSuffix: ''),
        );
        await a.userBox.put(
          'UserKey',
          UserDBO(
            birthday: DateTime(1990, 5, 3),
            heightCM: 180,
            weightKG: 82.5,
            gender: UserGenderDBO.male,
            goal: UserWeightGoalDBO.loseWeight,
            pal: UserPALDBO.values.first,
          ),
        );
        final cfg = ConfigDBO.empty()
          ..mealSlots = [
            MealSlotDBO(
              id: 'slot-b',
              name: 'Breakfast',
              order: 0,
              shareOfDayPct: 25,
              legacyType: IntakeTypeDBO.breakfast,
            ),
            MealSlotDBO(
              id: 'slot-d',
              name: 'Dinner',
              order: 1,
              shareOfDayPct: 30,
              legacyType: IntakeTypeDBO.dinner,
            ),
          ];
        await a.appConfigBox.put('ConfigKey', cfg);
        await a.routines.put(
          _routineId,
          RoutineDBO(
            id: _routineId,
            name: 'Push',
            order: 0,
            createdAt: t,
            updatedAt: t,
            exercises: [
              RoutineExerciseDBO(
                exerciseId: '0025',
                exerciseName: 'Bench press',
                sets: 3,
                warmupSets: 1,
              ),
            ],
          ),
        );
        await a.workouts.put(
          _workoutId,
          WorkoutDBO(
            id: _workoutId,
            routineId: _routineId,
            name: 'Push',
            startedAt: t,
            finishedAt: t.add(const Duration(hours: 1)),
            updatedAt: t,
            exercises: [
              WorkoutExerciseDBO(
                id: 'we1',
                exerciseId: '0025',
                exerciseName: 'Bench press',
                sets: [
                  SetDBO(
                    id: 's1',
                    isWarmup: true,
                    weightKg: 40,
                    reps: 8,
                    done: true,
                  ),
                  SetDBO(
                    id: 's2',
                    isWarmup: false,
                    weightKg: 82.5,
                    reps: 5,
                    done: true,
                  ),
                ],
              ),
            ],
          ),
        );
        await a.intakeBox.add(
          IntakeDBO(
            id: _intakeId,
            unit: 'g',
            amount: 60,
            type: IntakeTypeDBO.breakfast,
            meal: _meal(),
            dateTime: t,
            mealSlotId: 'slot-b',
          ),
        );
        await a.intakeBox.add(
          IntakeDBO(
            id: _intakeId2,
            unit: 'g',
            amount: 100,
            type: IntakeTypeDBO.dinner,
            meal: _meal(),
            dateTime: t,
            mealSlotId: 'slot-d',
          ),
        );
        final day =
            '${t.year}-${t.month.toString().padLeft(2, '0')}-'
            '${t.day.toString().padLeft(2, '0')}';
        await a.weightLogBox.put(
          day,
          WeightLogDBO(date: DateTime(t.year, t.month, t.day), weightKg: 82.1),
        );
        await a.trackedDayBox.put(
          day,
          TrackedDayDBO(
            day: DateTime(t.year, t.month, t.day),
            calorieGoal: 2200,
            caloriesTracked: 0,
            note: 'Felt strong',
          ),
        );
        await a.waterIntakeBox.put(
          'w1',
          WaterIntakeDBO(id: 'w1', dateTime: t, amountMl: 750),
        );
        await a.customMealBox.add(_meal());

        final r = await syncA();
        expect(r.errors, isEmpty, reason: '${r.errors}');
        expect(r.pushed, equals(10));

        for (final e in {
          'profiles': 1,
          'meal_slots': 2,
          'routines': 1,
          'workouts': 1,
          'intakes': 2,
          'weights': 1,
          'days': 1,
          'custom_foods': 1,
        }.entries) {
          final rows = await clientA.schema('kilo').from(e.key).select();
          expect(rows.length, e.value, reason: e.key);
        }
        // A second run has nothing left to push.
        expect((await syncA()).pushed, 0);
      });

      test('row level security hides everything from another user', () async {
        for (final t in [
          'profiles',
          'meal_slots',
          'routines',
          'workouts',
          'intakes',
          'weights',
          'days',
          'custom_foods',
        ]) {
          expect(
            await clientOther.schema('kilo').from(t).select(),
            isEmpty,
            reason: t,
          );
        }
        // Writing as the other user into A's identity is refused ...
        await expectLater(
          clientOther.schema('kilo').from('routines').upsert({
            'id': 'bbbbbbbb-0000-4000-8000-000000000001',
            'user_id': uidA,
            'profile_id': SyncMappers0.primary,
            'name': 'hijack',
            'sort': 0,
            'exercises': [],
            'created_at': DateTime.now().toUtc().toIso8601String(),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }),
          throwsA(isA<PostgrestException>()),
        );
        // ... and so is changing or deleting A's rows.
        await clientOther
            .schema('kilo')
            .from('routines')
            .update({'name': 'hijack'})
            .eq('id', _routineId);
        await clientOther
            .schema('kilo')
            .from('routines')
            .delete()
            .eq('id', _routineId);
        final mine = await clientA
            .schema('kilo')
            .from('routines')
            .select()
            .eq('id', _routineId);
        expect(mine.single['name'], 'Push');
      });

      test('a fresh phone B restores everything', () async {
        await b.profileBox.put(
          'local-b',
          ProfileDBO(
            id: 'local-b',
            name: '',
            createdAt: DateTime.now(),
            boxSuffix: '',
          ),
        );
        final r = await syncB();
        expect(r.errors, isEmpty, reason: '${r.errors}');
        expect(r.pushed, 0, reason: 'a fresh install must not overwrite');
        expect(b.userBox.get('UserKey')!.heightCM, 180);
        expect(b.profileBox.get('local-b')!.name, 'Alex');
        expect(b.appConfigBox.get('ConfigKey')!.mealSlots!.map((s) => s.name), [
          'Breakfast',
          'Dinner',
        ]);
        expect(b.routines.get(_routineId)!.exercises.single.warmupSets, 1);
        final w = b.workouts.get(_workoutId)!;
        expect(w.exercises.single.sets.map((s) => s.weightKg), [40, 82.5]);
        expect(w.exercises.single.sets.first.isWarmup, isTrue);
        expect(b.intakeBox.length, 2);
        expect(b.intakeBox.values.first.meal.name, 'Oats');
        expect(b.weightLogBox.values.single.weightKg, 82.1);
        final day = b.trackedDayBox.values.single;
        expect(day.calorieGoal, 2200);
        expect(day.note, 'Felt strong');
        expect(day.caloriesTracked, closeTo(380 * 1.6, 0.5));
        expect(
          b.waterIntakeBox.values.fold<int>(0, (s, e) => s + e.amountMl),
          750,
        );
        expect(b.customMealBox.length, 1);
        // Nothing left to push after the restore.
        expect((await syncB()).pushed, 0);
      });

      test('last write wins and deletions travel both ways', () async {
        // B renames the routine; A pulls it.
        final r = b.routines.get(_routineId)!;
        await b.routines.put(
          _routineId,
          RoutineDBO(
            id: r.id,
            name: 'Push day',
            order: r.order,
            exercises: r.exercises,
            createdAt: r.createdAt,
            updatedAt: DateTime.now().add(const Duration(seconds: 5)),
          ),
        );
        // A deletes (soft) the workout and removes one intake.
        final w = a.workouts.get(_workoutId)!;
        w
          ..deletedAt = DateTime.now().add(const Duration(seconds: 6))
          ..updatedAt = DateTime.now().add(const Duration(seconds: 6));
        await w.save();
        await a.intakeBox.values.firstWhere((i) => i.id == _intakeId2).delete();

        expect((await syncB()).errors, isEmpty);
        final ra = await syncA();
        expect(ra.errors, isEmpty, reason: '${ra.errors}');
        expect(a.routines.get(_routineId)!.name, 'Push day');

        final rb = await syncB();
        expect(rb.errors, isEmpty, reason: '${rb.errors}');
        expect(b.workouts.get(_workoutId)!.deletedAt, isNotNull);
        expect(b.intakeBox.values.map((i) => i.id), [_intakeId]);
      });
    },
  );
}

/// The primary profile's sync id, for the hijack attempt above.
abstract final class SyncMappers0 {
  static final primary = derivedUuid('profile', 'primary');
}
