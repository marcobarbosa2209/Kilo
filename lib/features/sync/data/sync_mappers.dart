import 'package:opennutritracker/core/data/dbo/calories_profile_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_type_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_slot_dbo.dart';
import 'package:opennutritracker/core/data/dbo/profile_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/saved_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_gender_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_pal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_weight_goal_dbo.dart';
import 'package:opennutritracker/features/sync/domain/sync_models.dart';
import 'package:opennutritracker/features/train/data/train_dbo.dart';

/// Hive record <-> `kilo.*` row. Pure: no boxes, no network.
///
/// Every `*ToRow` returns null when the record cannot be given a server id
/// (its id is not a uuid), and the record is then left out of sync.
abstract final class SyncMappers {
  /// The sync id of the first profile on any device, so a backup restores
  /// onto the default profile a fresh install creates.
  static final primaryProfileId = derivedUuid('profile', 'primary');

  static String profileSyncId(ProfileDBO p) => p.boxSuffix.isEmpty
      ? primaryProfileId
      : (asUuidOrNull(p.id) ?? derivedUuid('profile', p.id));

  static String dayString(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? _date(Object? v) =>
      v == null ? null : DateTime.parse(v as String);

  static String? _iso(DateTime? d) => d?.toUtc().toIso8601String();

  // ---- profiles ----------------------------------------------------------

  static Map<String, dynamic> userToJson(UserDBO u) => {
    'birthday': _iso(u.birthday),
    'heightCM': u.heightCM,
    'weightKG': u.weightKG,
    'gender': u.gender.name,
    'goal': u.goal.name,
    'pal': u.pal.name,
    'weeklyWeightGoalKg': u.weeklyWeightGoalKg,
    'caloriesProfile': u.caloriesProfile?.name,
    'targetWeightKg': u.targetWeightKg,
    'caloriesTaperEnabled': u.caloriesTaperEnabled,
  };

  static UserDBO userFromJson(Map<String, dynamic> j) => UserDBO(
    birthday: DateTime.parse(j['birthday'] as String).toLocal(),
    heightCM: (j['heightCM'] as num).toDouble(),
    weightKG: (j['weightKG'] as num).toDouble(),
    gender: UserGenderDBO.values.byName(j['gender'] as String),
    goal: UserWeightGoalDBO.values.byName(j['goal'] as String),
    pal: UserPALDBO.values.byName(j['pal'] as String),
    weeklyWeightGoalKg: (j['weeklyWeightGoalKg'] as num?)?.toDouble(),
    caloriesProfile: j['caloriesProfile'] == null
        ? null
        : CaloriesProfileDBO.values.byName(j['caloriesProfile'] as String),
    targetWeightKg: (j['targetWeightKg'] as num?)?.toDouble(),
    caloriesTaperEnabled: j['caloriesTaperEnabled'] as bool? ?? false,
  );

  /// [settings] holds the personal goals (kcal adjustment, macro split,
  /// water goal); [user] the body stats. Either is null when unreadable.
  static SyncRow profileToRow(
    ProfileDBO p, {
    Map<String, dynamic>? user,
    Map<String, dynamic>? settings,
  }) {
    final id = profileSyncId(p);
    return SyncRow(
      key: p.id,
      match: {'id': id},
      createdAt: p.createdAt,
      data: {
        'id': id,
        'name': p.name,
        'data': {
          'localId': p.id,
          'boxSuffix': p.boxSuffix,
          'createdAt': _iso(p.createdAt),
          'user': ?user,
          'settings': ?settings,
        },
      },
    );
  }

  // ---- meal slots --------------------------------------------------------

  static SyncRow mealSlotToRow(MealSlotDBO s, String profileId) => SyncRow(
    key: s.id,
    match: {'id': s.id, 'profile_id': profileId},
    updatedAt: s.updatedAt,
    data: {
      'id': s.id,
      'profile_id': profileId,
      'name': s.name,
      'sort': s.order,
      'share_pct': s.shareOfDayPct,
      'carbs_g': s.carbsGoalG,
      'protein_g': s.proteinGoalG,
      'fat_g': s.fatGoalG,
    },
  );

  static IntakeTypeDBO legacyTypeFor(String name) {
    final n = name.toLowerCase();
    if (n.contains('break')) return IntakeTypeDBO.breakfast;
    if (n.contains('lunch') || n.contains('pre')) return IntakeTypeDBO.lunch;
    if (n.contains('dinner') || n.contains('supper')) {
      return IntakeTypeDBO.dinner;
    }
    return IntakeTypeDBO.snack;
  }

  static MealSlotDBO mealSlotFromRow(
    Map<String, dynamic> r, {
    IntakeTypeDBO? legacyType,
  }) => MealSlotDBO(
    id: r['id'] as String,
    name: r['name'] as String,
    order: (r['sort'] as num).toInt(),
    shareOfDayPct: (r['share_pct'] as num?)?.round() ?? 0,
    legacyType: legacyType ?? legacyTypeFor(r['name'] as String),
    carbsGoalG: (r['carbs_g'] as num?)?.toDouble(),
    proteinGoalG: (r['protein_g'] as num?)?.toDouble(),
    fatGoalG: (r['fat_g'] as num?)?.toDouble(),
    updatedAt: _date(r['updated_at']),
  );

  // ---- intakes -----------------------------------------------------------

  static SyncRow? intakeToRow(IntakeDBO d, String profileId) {
    final id = asUuidOrNull(d.id);
    if (id == null) return null;
    return SyncRow(
      key: d.id,
      match: {'id': id},
      data: {
        'id': id,
        'profile_id': profileId,
        'day': dayString(d.dateTime),
        'meal_slot_id': d.mealSlotId ?? d.type.name,
        'amount': d.amount,
        'unit': d.unit,
        'food': plainJson(d.toJson()),
      },
    );
  }

  static IntakeDBO intakeFromRow(Map<String, dynamic> r) =>
      IntakeDBO.fromJson(Map<String, dynamic>.from(r['food'] as Map));

  // ---- weights -----------------------------------------------------------

  static SyncRow weightToRow(String day, double kg, String profileId) {
    final id = derivedUuid('weight', '$profileId:$day');
    return SyncRow(
      key: day,
      match: {'id': id},
      data: {'id': id, 'profile_id': profileId, 'day': day, 'weight_kg': kg},
    );
  }

  // ---- days --------------------------------------------------------------

  static SyncRow dayToRow(
    String day,
    String profileId, {
    double? calorieGoal,
    int waterMl = 0,
    String? note,
  }) {
    final id = derivedUuid('day', '$profileId:$day');
    return SyncRow(
      key: day,
      match: {'id': id},
      data: {
        'id': id,
        'profile_id': profileId,
        'day': day,
        'calorie_goal': calorieGoal,
        'water_ml': waterMl,
        'note': note,
      },
    );
  }

  // ---- foods, meals, recipes ---------------------------------------------

  /// Own photos are not uploaded, so the device path stays out of the row.
  static Map<String, dynamic> _withoutPhoto(Object json, String field) {
    final m = Map<String, dynamic>.from(plainJson(json) as Map);
    m.remove(field);
    return m;
  }

  static String? customFoodKey(MealDBO m) {
    final k = m.code ?? m.name;
    return k == null || k.trim().isEmpty ? null : k;
  }

  static SyncRow? customFoodToRow(MealDBO m) {
    final key = customFoodKey(m);
    if (key == null) return null;
    return SyncRow(
      key: key,
      match: {'id': key},
      data: {
        'id': key,
        'data': _withoutPhoto(m.toJson(), 'localImagePath'),
        'photo_path': null,
      },
    );
  }

  static MealDBO customFoodFromRow(
    Map<String, dynamic> r, {
    String? localImagePath,
  }) {
    final j = Map<String, dynamic>.from(r['data'] as Map);
    if (localImagePath != null) j['localImagePath'] = localImagePath;
    return MealDBO.fromJson(j);
  }

  static SyncRow? savedMealToRow(SavedMealDBO m) {
    if (m.id.trim().isEmpty) return null;
    return SyncRow(
      key: m.id,
      match: {'id': m.id},
      updatedAt: m.updatedAt,
      createdAt: m.createdAt,
      deletedAt: m.deletedAt,
      data: {'id': m.id, 'data': plainJson(m.toJson()), 'photo_path': null},
    );
  }

  static SavedMealDBO savedMealFromRow(Map<String, dynamic> r) {
    final j = Map<String, dynamic>.from(r['data'] as Map);
    j['updatedAt'] = _iso(_date(r['updated_at']));
    j['deletedAt'] = r['deleted_at'];
    return SavedMealDBO.fromJson(j);
  }

  static SyncRow? recipeToRow(RecipeDBO m) {
    if (m.id.trim().isEmpty) return null;
    return SyncRow(
      key: m.id,
      match: {'id': m.id},
      updatedAt: m.updatedAt,
      createdAt: m.createdAt,
      data: {
        'id': m.id,
        'data': _withoutPhoto(m.toJson(), 'imagePath'),
        'photo_path': null,
      },
    );
  }

  static RecipeDBO recipeFromRow(Map<String, dynamic> r, {String? imagePath}) {
    final j = Map<String, dynamic>.from(r['data'] as Map);
    j['updatedAt'] = _iso(_date(r['updated_at']));
    if (imagePath != null) j['imagePath'] = imagePath;
    return RecipeDBO.fromJson(j);
  }

  // ---- training ----------------------------------------------------------

  static SyncRow customExerciseToRow(CustomExerciseDBO d, String profileId) =>
      SyncRow(
        key: d.id,
        match: {'id': d.id},
        updatedAt: d.updatedAt,
        createdAt: d.updatedAt,
        deletedAt: d.deletedAt,
        data: {
          'id': d.id,
          'profile_id': profileId,
          'name': d.name,
          'body_part': d.bodyPart,
          'equipment': d.equipment,
          'main_muscle': d.mainMuscle,
          'notes': d.notes,
          'photo_path': null,
        },
      );

  static CustomExerciseDBO customExerciseFromRow(
    Map<String, dynamic> r, {
    String? localImagePath,
  }) => CustomExerciseDBO(
    id: r['id'] as String,
    name: r['name'] as String,
    bodyPart: r['body_part'] as String? ?? '',
    equipment: r['equipment'] as String? ?? '',
    mainMuscle: r['main_muscle'] as String?,
    notes: r['notes'] as String?,
    localImagePath: localImagePath,
    updatedAt: _date(r['updated_at'])!,
    deletedAt: _date(r['deleted_at']),
  );

  static SyncRow? routineToRow(RoutineDBO d, String profileId) {
    final id = asUuidOrNull(d.id);
    if (id == null) return null;
    return SyncRow(
      key: d.id,
      match: {'id': id},
      updatedAt: d.updatedAt,
      createdAt: d.createdAt,
      deletedAt: d.deletedAt,
      data: {
        'id': id,
        'profile_id': profileId,
        'name': d.name,
        'sort': d.order,
        'exercises': [
          for (final e in d.exercises)
            {
              'exerciseId': e.exerciseId,
              'exerciseName': e.exerciseName,
              'sets': e.sets,
              'warmupSets': e.warmupSets,
              if (e.substituteIds?.isNotEmpty ?? false)
                'substitutes': [
                  for (var i = 0; i < e.substituteIds!.length; i++)
                    {
                      'exerciseId': e.substituteIds![i],
                      'exerciseName': i < (e.substituteNames?.length ?? 0)
                          ? e.substituteNames![i]
                          : e.substituteIds![i],
                    },
                ],
            },
        ],
      },
    );
  }

  static RoutineDBO routineFromRow(Map<String, dynamic> r) => RoutineDBO(
    id: r['id'] as String,
    name: r['name'] as String,
    order: (r['sort'] as num).toInt(),
    exercises: [
      for (final e in (r['exercises'] as List? ?? const []))
        RoutineExerciseDBO(
          exerciseId: e['exerciseId'] as String,
          exerciseName: e['exerciseName'] as String,
          sets: (e['sets'] as num).toInt(),
          warmupSets: (e['warmupSets'] as num?)?.toInt() ?? 0,
          substituteIds: [
            for (final x in (e['substitutes'] as List? ?? const []))
              x['exerciseId'] as String,
          ],
          substituteNames: [
            for (final x in (e['substitutes'] as List? ?? const []))
              (x['exerciseName'] ?? x['exerciseId']) as String,
          ],
        ),
    ],
    createdAt: _date(r['created_at']) ?? DateTime.now(),
    updatedAt: _date(r['updated_at'])!,
    deletedAt: _date(r['deleted_at']),
  );

  static SyncRow? workoutToRow(WorkoutDBO d, String profileId) {
    final id = asUuidOrNull(d.id);
    if (id == null) return null;
    return SyncRow(
      key: d.id,
      match: {'id': id},
      updatedAt: d.updatedAt,
      createdAt: d.startedAt,
      deletedAt: d.deletedAt,
      data: {
        'id': id,
        'profile_id': profileId,
        'routine_id': asUuidOrNull(d.routineId),
        'name': d.name,
        'started_at': _iso(d.startedAt),
        'finished_at': _iso(d.finishedAt),
        'exercises': [
          for (final e in d.exercises)
            {
              'id': e.id,
              'exerciseId': e.exerciseId,
              'exerciseName': e.exerciseName,
              'sets': [
                for (final s in e.sets)
                  {
                    'id': s.id,
                    'isWarmup': s.isWarmup,
                    'weightKg': s.weightKg,
                    'reps': s.reps,
                    'done': s.done,
                    'completedAt': _iso(s.completedAt),
                    'clipId': s.clipId,
                  },
              ],
            },
        ],
      },
    );
  }

  static WorkoutDBO workoutFromRow(Map<String, dynamic> r) => WorkoutDBO(
    id: r['id'] as String,
    routineId: r['routine_id'] as String?,
    name: r['name'] as String,
    startedAt: _date(r['started_at'])!.toLocal(),
    finishedAt: _date(r['finished_at'])?.toLocal(),
    updatedAt: _date(r['updated_at'])!,
    deletedAt: _date(r['deleted_at']),
    exercises: [
      for (final e in (r['exercises'] as List? ?? const []))
        WorkoutExerciseDBO(
          id: e['id'] as String,
          exerciseId: e['exerciseId'] as String,
          exerciseName: e['exerciseName'] as String,
          sets: [
            for (final s in (e['sets'] as List))
              SetDBO(
                id: s['id'] as String,
                isWarmup: s['isWarmup'] as bool? ?? false,
                weightKg: (s['weightKg'] as num?)?.toDouble(),
                reps: (s['reps'] as num?)?.toInt(),
                done: s['done'] as bool? ?? false,
                completedAt: _date(s['completedAt'])?.toLocal(),
                clipId: s['clipId'] as String?,
              ),
          ],
        ),
    ],
  );

  static SyncRow? clipToRow(ClipDBO c) {
    final id = asUuidOrNull(c.id);
    if (id == null) return null;
    return SyncRow(
      key: c.id,
      match: {'id': id},
      createdAt: c.recordedAt,
      data: {
        'id': id,
        'set_id': c.setId,
        'workout_id': asUuidOrNull(c.workoutId),
        'exercise_id': c.exerciseId,
        'duration_ms': c.durationMs,
        'bytes': c.bytes,
        'height': c.height,
        'storage_path': c.remotePath,
        'recorded_at': _iso(c.recordedAt),
      },
    );
  }

  /// [existing] keeps the file this device already has.
  static ClipDBO clipFromRow(Map<String, dynamic> r, {ClipDBO? existing}) {
    final path = r['storage_path'] as String?;
    return ClipDBO(
      id: r['id'] as String,
      setId: r['set_id'] as String,
      workoutId: r['workout_id'] as String? ?? '',
      exerciseId: r['exercise_id'] as String? ?? '',
      localPath: existing?.localPath ?? '',
      durationMs: (r['duration_ms'] as num).toInt(),
      bytes: (r['bytes'] as num).toInt(),
      height: (r['height'] as num).toInt(),
      recordedAt: _date(r['recorded_at'])!.toLocal(),
      backedUpAt:
          existing?.backedUpAt ?? (path == null ? null : DateTime.now()),
      remotePath: path,
    );
  }
}
