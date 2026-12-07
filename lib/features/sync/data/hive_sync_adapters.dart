import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/profile_dbo.dart';
import 'package:opennutritracker/core/data/dbo/tracked_day_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/dbo/water_intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/weight_log_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/sync/data/sync_mappers.dart';
import 'package:opennutritracker/features/sync/domain/sync_models.dart';

const _configKey = 'ConfigKey';
const _userKey = 'UserKey';

DateTime _date(Object? v) => DateTime.parse(v as String);

/// The adapters for what is in Hive right now: user-wide records, and the
/// active profile's records (the others sync while they are active).
abstract final class HiveSyncAdapters {
  static List<SyncAdapter> forActiveProfile(HiveDBProvider hive) {
    final active = hive.profileBox.get(hive.activeProfileId);
    final pid = active == null
        ? SyncMappers.primaryProfileId
        : SyncMappers.profileSyncId(active);
    return [
      ProfilesAdapter(hive),
      MealSlotsAdapter(hive),
      CustomFoodsAdapter(hive),
      SavedMealsAdapter(hive),
      RecipesAdapter(hive),
      CustomExercisesAdapter(hive, pid),
      RoutinesAdapter(hive, pid),
      WorkoutsAdapter(hive, pid),
      ClipsAdapter(hive, pid),
      IntakesAdapter(hive, pid),
      WeightsAdapter(hive, pid),
      DaysAdapter(hive, pid),
    ];
  }
}

class ProfilesAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  ProfilesAdapter(this.hive);

  @override
  String get table => 'profiles';
  @override
  String get onConflict => 'user_id,id';
  @override
  String get scope => '';
  @override
  bool get filterByProfile => false;

  Future<T> _withBoxes<T>(
    ProfileDBO p,
    Future<T> Function(Box<UserDBO> user, Box<ConfigDBO> config) body,
  ) async {
    if (p.id == hive.activeProfileId) {
      return body(hive.userBox, hive.configBox);
    }
    final user = await hive.openScopedBox<UserDBO>(
      HiveDBProvider.userBoxName,
      p.boxSuffix,
    );
    final config = await hive.openScopedBox<ConfigDBO>(
      HiveDBProvider.configBoxName,
      p.boxSuffix,
    );
    try {
      return await body(user, config);
    } finally {
      await hive.closeScopedBox<UserDBO>(
        HiveDBProvider.userBoxName,
        p.boxSuffix,
      );
      await hive.closeScopedBox<ConfigDBO>(
        HiveDBProvider.configBoxName,
        p.boxSuffix,
      );
    }
  }

  Map<String, dynamic> _settings(ProfileDBO p, ConfigDBO? c) {
    final app = hive.appConfigBox.get(_configKey);
    return {
      'userKcalAdjustment': c?.userKcalAdjustment,
      'userCarbGoalPct': c?.userCarbGoalPct,
      'userProteinGoalPct': c?.userProteinGoalPct,
      'userFatGoalPct': c?.userFatGoalPct,
      'mealKcalSharesPct': c?.mealKcalSharesPct,
      'dailyWaterGoalMl': c?.dailyWaterGoalMl,
      if (p.boxSuffix.isEmpty && app != null) ...{
        'macroGoalMode': app.macroGoalMode,
        'carbsGoalG': app.carbsGoalG,
        'proteinGoalG': app.proteinGoalG,
        'fatGoalG': app.fatGoalG,
      },
    };
  }

  @override
  Future<List<SyncRow>> readLocal() async {
    final rows = <SyncRow>[];
    for (final p in hive.profileBox.values.toList()) {
      final blob = await _withBoxes(p, (users, configs) async {
        final u = users.get(_userKey);
        if (u == null) return null;
        return (
          SyncMappers.userToJson(u),
          _settings(p, configs.get(_configKey)),
        );
      });
      // A profile nobody has set up yet has nothing to back up, and must
      // not win against a backup when restoring.
      if (blob == null) continue;
      rows.add(SyncMappers.profileToRow(p, user: blob.$1, settings: blob.$2));
    }
    return rows;
  }

  ProfileDBO? _localFor(Map<String, dynamic> r) {
    final data = Map<String, dynamic>.from(r['data'] as Map);
    final all = hive.profileBox.values;
    if (r['id'] == SyncMappers.primaryProfileId) {
      return all.where((p) => p.boxSuffix.isEmpty).firstOrNull;
    }
    final localId = data['localId'] as String?;
    return all
        .where(
          (p) => p.id == localId || SyncMappers.profileSyncId(p) == r['id'],
        )
        .firstOrNull;
  }

  @override
  String? keyOfRow(Map<String, dynamic> row) {
    final local = _localFor(row);
    if (local != null) return local.id;
    final data = Map<String, dynamic>.from(row['data'] as Map);
    return data['localId'] as String? ?? row['id'] as String;
  }

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    if (r['deleted_at'] != null) return;
    final data = Map<String, dynamic>.from(r['data'] as Map);
    var local = _localFor(r);
    if (local == null) {
      final suffix = data['boxSuffix'] as String? ?? '';
      if (suffix.isEmpty) return;
      local = ProfileDBO(
        id: data['localId'] as String? ?? r['id'] as String,
        name: r['name'] as String,
        createdAt: _date(data['createdAt'] ?? r['created_at']).toLocal(),
        boxSuffix: suffix,
      );
      await hive.profileBox.put(local.id, local);
    } else if (local.name != r['name']) {
      local.name = r['name'] as String;
      await local.save();
    }
    final user = data['user'];
    final settings = data['settings'];
    await _withBoxes(local, (users, configs) async {
      if (user is Map) {
        await users.put(
          _userKey,
          SyncMappers.userFromJson(Map<String, dynamic>.from(user)),
        );
      }
      if (settings is Map) {
        final s = Map<String, dynamic>.from(settings);
        final c = configs.get(_configKey) ?? ConfigDBO.empty();
        c.userKcalAdjustment = (s['userKcalAdjustment'] as num?)?.toDouble();
        c.userCarbGoalPct = (s['userCarbGoalPct'] as num?)?.toDouble();
        c.userProteinGoalPct = (s['userProteinGoalPct'] as num?)?.toDouble();
        c.userFatGoalPct = (s['userFatGoalPct'] as num?)?.toDouble();
        c.mealKcalSharesPct = (s['mealKcalSharesPct'] as Map?)
            ?.cast<String, int>();
        c.dailyWaterGoalMl = (s['dailyWaterGoalMl'] as num?)?.toInt();
        await configs.put(_configKey, c);
        if (local!.boxSuffix.isEmpty && s.containsKey('macroGoalMode')) {
          final app = hive.appConfigBox.get(_configKey) ?? ConfigDBO.empty();
          app.macroGoalMode = s['macroGoalMode'] as String?;
          app.carbsGoalG = (s['carbsGoalG'] as num?)?.toDouble();
          app.proteinGoalG = (s['proteinGoalG'] as num?)?.toDouble();
          app.fatGoalG = (s['fatGoalG'] as num?)?.toDouble();
          await hive.appConfigBox.put(_configKey, app);
        }
      }
    });
  }
}

class MealSlotsAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  MealSlotsAdapter(this.hive);

  @override
  String get table => 'meal_slots';
  @override
  String get onConflict => 'user_id,profile_id,id';
  @override
  String get scope => SyncMappers.primaryProfileId;
  @override
  bool get filterByProfile => true;

  @override
  Future<List<SyncRow>> readLocal() async => [
    for (final s in hive.appConfigBox.get(_configKey)?.mealSlots ?? const [])
      SyncMappers.mealSlotToRow(s, scope),
  ];

  @override
  String? keyOfRow(Map<String, dynamic> row) => row['id'] as String;

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    final c = hive.appConfigBox.get(_configKey) ?? ConfigDBO.empty();
    final slots = [...?c.mealSlots];
    final i = slots.indexWhere((s) => s.id == r['id']);
    if (r['deleted_at'] != null) {
      if (i >= 0) slots.removeAt(i);
    } else {
      final slot = SyncMappers.mealSlotFromRow(
        r,
        legacyType: i >= 0 ? slots[i].legacyType : null,
      );
      if (i >= 0) {
        slots[i] = slot;
      } else {
        slots.add(slot);
      }
    }
    slots.sort((a, b) => a.order.compareTo(b.order));
    c.mealSlots = slots;
    await hive.appConfigBox.put(_configKey, c);
  }
}

class CustomFoodsAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  CustomFoodsAdapter(this.hive);

  @override
  String get table => 'custom_foods';
  @override
  String get onConflict => 'user_id,id';
  @override
  String get scope => '';
  @override
  bool get filterByProfile => false;

  @override
  Future<List<SyncRow>> readLocal() async => [
    for (final m in hive.customMealBox.values) ?SyncMappers.customFoodToRow(m),
  ];

  @override
  String? keyOfRow(Map<String, dynamic> row) => row['id'] as String;

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    final box = hive.customMealBox;
    final existing = box.values
        .where((m) => SyncMappers.customFoodKey(m) == r['id'])
        .firstOrNull;
    if (r['deleted_at'] != null) {
      await existing?.delete();
      return;
    }
    final meal = SyncMappers.customFoodFromRow(
      r,
      localImagePath: existing?.localImagePath,
    );
    if (existing != null) {
      await box.put(existing.key, meal);
    } else {
      await box.add(meal);
    }
  }
}

class SavedMealsAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  SavedMealsAdapter(this.hive);

  @override
  String get table => 'saved_meals';
  @override
  String get onConflict => 'user_id,id';
  @override
  String get scope => '';
  @override
  bool get filterByProfile => false;

  @override
  Future<List<SyncRow>> readLocal() async => [
    for (final m in hive.savedMealBox.values) ?SyncMappers.savedMealToRow(m),
  ];

  @override
  String? keyOfRow(Map<String, dynamic> row) => row['id'] as String;

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    final box = hive.savedMealBox;
    final existing = box.values.where((m) => m.id == r['id']).firstOrNull;
    final meal = SyncMappers.savedMealFromRow(r);
    if (existing != null) {
      await box.put(existing.key, meal);
    } else {
      await box.add(meal);
    }
  }
}

class RecipesAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  RecipesAdapter(this.hive);

  @override
  String get table => 'recipes';
  @override
  String get onConflict => 'user_id,id';
  @override
  String get scope => '';
  @override
  bool get filterByProfile => false;

  @override
  Future<List<SyncRow>> readLocal() async => [
    for (final m in hive.recipeBox.values) ?SyncMappers.recipeToRow(m),
  ];

  @override
  String? keyOfRow(Map<String, dynamic> row) => row['id'] as String;

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    final box = hive.recipeBox;
    final existing = box.values.where((m) => m.id == r['id']).firstOrNull;
    if (r['deleted_at'] != null) {
      await existing?.delete();
      return;
    }
    final recipe = SyncMappers.recipeFromRow(r, imagePath: existing?.imagePath);
    if (existing != null) {
      await box.put(existing.key, recipe);
    } else {
      await box.add(recipe);
    }
  }
}

class CustomExercisesAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  @override
  final String scope;
  CustomExercisesAdapter(this.hive, this.scope);

  @override
  String get table => 'custom_exercises';
  @override
  String get onConflict => 'user_id,id';
  @override
  bool get filterByProfile => true;

  @override
  Future<List<SyncRow>> readLocal() async => [
    for (final d in hive.customExerciseBox.values)
      SyncMappers.customExerciseToRow(d, scope),
  ];

  @override
  String? keyOfRow(Map<String, dynamic> row) => row['id'] as String;

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    final id = r['id'] as String;
    final existing = hive.customExerciseBox.get(id);
    await hive.customExerciseBox.put(
      id,
      SyncMappers.customExerciseFromRow(
        r,
        localImagePath: existing?.localImagePath,
      ),
    );
  }
}

class RoutinesAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  @override
  final String scope;
  RoutinesAdapter(this.hive, this.scope);

  @override
  String get table => 'routines';
  @override
  String get onConflict => 'user_id,id';
  @override
  bool get filterByProfile => true;

  @override
  Future<List<SyncRow>> readLocal() async => [
    for (final d in hive.routineBox.values) ?SyncMappers.routineToRow(d, scope),
  ];

  @override
  String? keyOfRow(Map<String, dynamic> row) => row['id'] as String;

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    final routine = SyncMappers.routineFromRow(r);
    await hive.routineBox.put(routine.id, routine);
  }
}

class WorkoutsAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  @override
  final String scope;
  WorkoutsAdapter(this.hive, this.scope);

  @override
  String get table => 'workouts';
  @override
  String get onConflict => 'user_id,id';
  @override
  bool get filterByProfile => true;

  @override
  Future<List<SyncRow>> readLocal() async => [
    for (final d in hive.workoutBox.values) ?SyncMappers.workoutToRow(d, scope),
  ];

  @override
  String? keyOfRow(Map<String, dynamic> row) => row['id'] as String;

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    final workout = SyncMappers.workoutFromRow(r);
    await hive.workoutBox.put(workout.id, workout);
  }
}

/// Clip metadata. The files go to Storage separately, and only when "Back
/// up clips" is on. The table has no profile column, so the pull is not
/// narrowed; a clip is applied only when its workout is in this profile.
class ClipsAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  @override
  final String scope;
  ClipsAdapter(this.hive, this.scope);

  @override
  String get table => 'clips';
  @override
  String get onConflict => 'user_id,id';
  @override
  bool get filterByProfile => false;

  @override
  Future<List<SyncRow>> readLocal() async => [
    for (final c in hive.clipBox.values) ?SyncMappers.clipToRow(c),
  ];

  @override
  String? keyOfRow(Map<String, dynamic> row) {
    final w = row['workout_id'] as String?;
    if (w == null || !hive.workoutBox.containsKey(w)) return null;
    return row['id'] as String;
  }

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    final id = r['id'] as String;
    if (r['deleted_at'] != null) {
      await hive.clipBox.delete(id);
      return;
    }
    await hive.clipBox.put(
      id,
      SyncMappers.clipFromRow(r, existing: hive.clipBox.get(id)),
    );
  }
}

class IntakesAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  @override
  final String scope;
  IntakesAdapter(this.hive, this.scope);

  @override
  String get table => 'intakes';
  @override
  String get onConflict => 'user_id,id';
  @override
  bool get filterByProfile => true;

  @override
  Future<List<SyncRow>> readLocal() async => [
    for (final d in hive.intakeBox.values) ?SyncMappers.intakeToRow(d, scope),
  ];

  @override
  String? keyOfRow(Map<String, dynamic> row) => row['id'] as String;

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    final id = r['id'] as String;
    final existing = hive.intakeBox.values
        .where((d) => asUuidOrNull(d.id) == id)
        .firstOrNull;
    if (r['deleted_at'] != null) {
      await existing?.delete();
      return;
    }
    final intake = SyncMappers.intakeFromRow(r);
    if (existing != null) {
      await hive.intakeBox.put(existing.key, intake);
    } else {
      await hive.intakeBox.add(intake);
    }
  }
}

class WeightsAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  @override
  final String scope;
  WeightsAdapter(this.hive, this.scope);

  @override
  String get table => 'weights';
  @override
  String get onConflict => 'user_id,id';
  @override
  bool get filterByProfile => true;

  @override
  Future<List<SyncRow>> readLocal() async => [
    for (final e in hive.weightLogBox.toMap().entries)
      SyncMappers.weightToRow(
        SyncMappers.dayString(e.value.date),
        e.value.weightKg,
        scope,
      ),
  ];

  @override
  String? keyOfRow(Map<String, dynamic> row) => row['day'] as String;

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    final day = r['day'] as String;
    final existing = hive.weightLogBox.get(day);
    if (r['deleted_at'] != null) {
      await hive.weightLogBox.delete(day);
      return;
    }
    await hive.weightLogBox.put(
      day,
      WeightLogDBO(
        date: DateTime.parse(day),
        weightKg: (r['weight_kg'] as num).toDouble(),
        note: existing?.note,
      ),
    );
  }
}

/// One row per diary day: calorie goal, water total, note. The tracked
/// totals are derived from the intakes, so they are rebuilt on restore.
class DaysAdapter implements SyncAdapter {
  final HiveDBProvider hive;
  @override
  final String scope;
  DaysAdapter(this.hive, this.scope);

  @override
  String get table => 'days';
  @override
  String get onConflict => 'user_id,id';
  @override
  bool get filterByProfile => true;

  Map<String, int> _water() {
    final m = <String, int>{};
    for (final w in hive.waterIntakeBox.values) {
      final d = SyncMappers.dayString(w.dateTime);
      m[d] = (m[d] ?? 0) + w.amountMl;
    }
    return m;
  }

  @override
  Future<List<SyncRow>> readLocal() async {
    final water = _water();
    final days = <String, TrackedDayDBO>{
      for (final e in hive.trackedDayBox.toMap().entries)
        SyncMappers.dayString(e.value.day): e.value,
    };
    final keys = {...days.keys, ...water.keys}.toList()..sort();
    return [
      for (final d in keys)
        SyncMappers.dayToRow(
          d,
          scope,
          calorieGoal: days[d]?.calorieGoal,
          waterMl: water[d] ?? 0,
          note: days[d]?.note,
        ),
    ];
  }

  @override
  String? keyOfRow(Map<String, dynamic> row) => row['day'] as String;

  @override
  Future<void> apply(Map<String, dynamic> r) async {
    if (r['deleted_at'] != null) return;
    final day = r['day'] as String;
    final goal = (r['calorie_goal'] as num?)?.toDouble();
    final existing = hive.trackedDayBox.get(day);
    if (existing != null) {
      if (goal != null) existing.calorieGoal = goal;
      existing.note = r['note'] as String?;
      await existing.save();
    } else if (goal != null) {
      var kcal = 0.0, carbs = 0.0, fat = 0.0, protein = 0.0;
      for (final i in hive.intakeBox.values) {
        if (SyncMappers.dayString(i.dateTime) != day) continue;
        final e = IntakeEntity.fromIntakeDBO(i);
        kcal += e.totalKcal;
        carbs += e.totalCarbsGram;
        fat += e.totalFatsGram;
        protein += e.totalProteinsGram;
      }
      await hive.trackedDayBox.put(
        day,
        TrackedDayDBO(
          day: DateTime.parse(day),
          calorieGoal: goal,
          caloriesTracked: kcal,
          carbsTracked: carbs,
          fatTracked: fat,
          proteinTracked: protein,
          note: r['note'] as String?,
        ),
      );
    }
    final water = (r['water_ml'] as num?)?.toInt() ?? 0;
    if (water != (_water()[day] ?? 0)) {
      final same = hive.waterIntakeBox.values
          .where((w) => SyncMappers.dayString(w.dateTime) == day)
          .map((w) => w.id)
          .toList();
      await hive.waterIntakeBox.deleteAll(same);
      if (water > 0) {
        final id = derivedUuid('water', '$scope:$day');
        final d = DateTime.parse(day);
        await hive.waterIntakeBox.put(
          id,
          WaterIntakeDBO(
            id: id,
            dateTime: DateTime(d.year, d.month, d.day, 12),
            amountMl: water,
          ),
        );
      }
    }
  }
}
