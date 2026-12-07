import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:hive_ce_flutter/hive_flutter.dart';
import 'package:opennutritracker/features/progress/data/progress_photo_dbo.dart';
import 'package:opennutritracker/features/train/data/train_dbo.dart';
import 'package:opennutritracker/core/data/data_source/custom_activity_template_dbo.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_dbo.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/favourite_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/profile_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/saved_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/tracked_day_dbo.dart';
import 'package:opennutritracker/core/data/dbo/user_dbo.dart';
import 'package:opennutritracker/core/data/dbo/water_intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/weight_log_dbo.dart';
import 'package:opennutritracker/core/utils/hive_storage_integrity_exception.dart';
import 'package:opennutritracker/hive_registrar.g.dart';

/// Owns every Hive box the app uses.
///
/// Boxes fall into two groups. The **global** ones are shared across every
/// profile: the Open Food Facts response cache, the profile registry, the
/// app-wide settings (theme, language, ...), and the
/// reusable content libraries (custom meals, recipes, activity templates).
/// The **per-profile** ones are each profile's own private data — the meal,
/// activity, weight and water logs, tracked-day totals, the user's
/// body stats, their favourites, and the personal nutrition goals in
/// ConfigBox.
///
/// Per-profile boxes are named by appending the active profile's
/// `boxSuffix`. The first profile carries an empty suffix, so it resolves
/// to the original box names already on disk; that is what lets an
/// existing user keep all their data untouched when they upgrade into a
/// multi-profile build. Switching profiles closes the current set and
/// opens the target's, so the per-profile getters always hand back the
/// boxes belonging to whoever is active right now.
class HiveDBProvider extends ChangeNotifier {
  static bool _adaptersRegistered = false;

  static const configBoxName = 'ConfigBox';
  static const intakeBoxName = 'IntakeBox';
  static const userActivityBoxName = 'UserActivityBox';
  static const userBoxName = 'UserBox';
  static const trackedDayBoxName = 'TrackedDayBox';
  static const customMealBoxName = 'CustomMealBox';
  static const recipeBoxName = 'RecipeBox';
  // Kilo: saved meals (several foods, one tap). Global shared content.
  static const savedMealBoxName = 'SavedMealBox';
  static const cachedOffMealBoxName = 'CachedOffMealBox';
  // Sidecar to cachedOffMealBox: maps meal `code` -> millisSinceEpoch of
  // last "touch" (creation or user re-select). Used by the TTL sweep so
  // unused cache entries age out after 90 days.
  static const cachedOffMealTimestampsBoxName = 'CachedOffMealTimestampsBox';
  // #70 follow-up: saved Custom activity templates (name + typical kcal).
  static const customActivityTemplateBoxName = 'CustomActivityTemplateBox';
  static const weightLogBoxName = 'WeightLogBox';
  // #32: per-entry water intake log keyed by uuid; one row per sip so the
  // dialog's "undo last" can roll a single entry back without losing the
  // rest of the day.
  static const waterIntakeBoxName = 'WaterIntakeBox';
  // Kilo: the 'FastingBox' box and FastingSessionDBO (Hive typeId 22) were
  // removed with the fasting feature. typeId 22 is retired, do not reuse it.
  // #1307: the foods and meals the user starred. Per-profile — it is the
  // list of what *this* person usually eats, unlike the shared custom-meal
  // and recipe libraries it may point into.
  static const favouriteMealBoxName = 'FavouriteMealBox';

  // Kilo training, per profile.
  static const routineBoxName = 'RoutineBox';
  static const workoutBoxName = 'WorkoutBox';
  static const customExerciseBoxName = 'CustomExerciseBox';
  static const clipBoxName = 'ClipBox';
  static const favouriteExerciseBoxName = 'FavouriteExerciseBox';
  // Kilo progress photos, per profile.
  static const progressPhotoBoxName = 'ProgressPhotoBox';
  // #471: registry of profiles. Global — shared across every profile so
  // the app can enumerate and switch profiles before any one of them is
  // active.
  static const profileBoxName = 'ProfileBox';
  // #471: app-wide settings shared across every profile (theme, language,
  // units, notifications, anonymous-data consent, view preferences, ...).
  // Only the genuinely personal nutrition goals live in the per-profile
  // ConfigBox; everything else is read from here.
  static const appConfigBoxName = 'AppConfigBox';

  // The base names of every per-profile box, used when opening, closing,
  // or deleting a profile's box-set. The custom-meal, recipe and
  // activity-template libraries are deliberately NOT here — they are shared
  // content (see the global boxes below), not per-profile data.
  static const perProfileBoxNames = <String>[
    configBoxName,
    intakeBoxName,
    userActivityBoxName,
    userBoxName,
    trackedDayBoxName,
    weightLogBoxName,
    waterIntakeBoxName,
    favouriteMealBoxName,
    routineBoxName,
    workoutBoxName,
    customExerciseBoxName,
    clipBoxName,
    favouriteExerciseBoxName,
    progressPhotoBoxName,
  ];

  // Global boxes — opened once, never closed on a profile switch.
  late final Box<MealDBO> cachedOffMealBox;
  late final Box<int> cachedOffMealTimestampsBox;
  late final Box<ProfileDBO> profileBox;
  // Backed by a getter so a scoped provider (cross-profile writes) can point
  // it at the real shared box without going through initHiveDB.
  late final Box<ConfigDBO> _appConfigBox;
  Box<ConfigDBO> get appConfigBox => _appConfigBox;
  // Shared content libraries — reusable definitions, not personal logs, so
  // every profile draws from the same set.
  late final Box<MealDBO> customMealBox;
  late final Box<RecipeDBO> recipeBox;
  late final Box<SavedMealDBO> savedMealBox;
  late final Box<CustomActivityTemplateDBO> customActivityTemplateBox;

  // Per-profile boxes. Nullable rather than `late` so that a read during
  // the brief close/open window of a profile switch throws a descriptive
  // error through `_requireBox` instead of Hive's opaque closed-box error.
  Box<ConfigDBO>? _configBox;
  Box<IntakeDBO>? _intakeBox;
  Box<UserActivityDBO>? _userActivityBox;
  Box<UserDBO>? _userBox;
  Box<TrackedDayDBO>? _trackedDayBox;
  Box<WeightLogDBO>? _weightLogBox;
  Box<WaterIntakeDBO>? _waterIntakeBox;
  Box<FavouriteMealDBO>? _favouriteMealBox;
  Box<RoutineDBO>? _routineBox;
  Box<WorkoutDBO>? _workoutBox;
  Box<CustomExerciseDBO>? _customExerciseBox;
  Box<ClipDBO>? _clipBox;
  Box<bool>? _favouriteExerciseBox;
  Box<ProgressPhotoDBO>? _progressPhotoBox;

  late final HiveAesCipher _cipher;
  String _activeProfileId = '';
  String _activeBoxSuffix = '';
  bool _switching = false;

  String get activeProfileId => _activeProfileId;

  Box<ConfigDBO> get configBox => _requireBox(_configBox, configBoxName);
  Box<IntakeDBO> get intakeBox => _requireBox(_intakeBox, intakeBoxName);
  Box<UserActivityDBO> get userActivityBox =>
      _requireBox(_userActivityBox, userActivityBoxName);
  Box<UserDBO> get userBox => _requireBox(_userBox, userBoxName);
  Box<TrackedDayDBO> get trackedDayBox =>
      _requireBox(_trackedDayBox, trackedDayBoxName);
  Box<WeightLogDBO> get weightLogBox =>
      _requireBox(_weightLogBox, weightLogBoxName);
  Box<WaterIntakeDBO> get waterIntakeBox =>
      _requireBox(_waterIntakeBox, waterIntakeBoxName);
  Box<FavouriteMealDBO> get favouriteMealBox =>
      _requireBox(_favouriteMealBox, favouriteMealBoxName);
  Box<RoutineDBO> get routineBox => _requireBox(_routineBox, routineBoxName);
  Box<WorkoutDBO> get workoutBox => _requireBox(_workoutBox, workoutBoxName);
  Box<CustomExerciseDBO> get customExerciseBox =>
      _requireBox(_customExerciseBox, customExerciseBoxName);
  Box<ClipDBO> get clipBox => _requireBox(_clipBox, clipBoxName);
  Box<bool> get favouriteExerciseBox =>
      _requireBox(_favouriteExerciseBox, favouriteExerciseBoxName);
  Box<ProgressPhotoDBO> get progressPhotoBox =>
      _requireBox(_progressPhotoBox, progressPhotoBoxName);

  Box<T> _requireBox<T>(Box<T>? box, String name) {
    if (_switching) {
      throw StateError(
        'Tried to read "$name" while a profile switch was in progress.',
      );
    }
    if (box == null) {
      throw StateError(
        'Tried to read "$name" before any profile box-set was opened.',
      );
    }
    return box;
  }

  /// Resolves a per-profile box name for a given profile suffix. The
  /// default profile (`suffix == ''`) keeps the legacy unsuffixed name.
  static String boxNameFor(String base, String suffix) =>
      suffix.isEmpty ? base : '${base}_$suffix';

  /// Opens the global boxes and registers all adapters. Per-profile
  /// boxes are opened separately via [openProfileBoxes] once the caller
  /// (the locator's startup migration) has decided which profile is
  /// active.
  Future<void> initHiveDB(Uint8List encryptionKey) async {
    _cipher = HiveAesCipher(encryptionKey);
    await Hive.initFlutter();
    // Delegate to the generated registrar so any new DBO type added to
    // the project is registered automatically on the next `just build`.
    // Registering by hand had drifted out of sync — `CaloriesProfileDBO`
    // (#7 on UserDBO) was missing, causing every save with a non-null
    // hormone profile to throw, which the previous broken async chains
    // swallowed silently. Result: profile reset to null on app relaunch.
    if (!_adaptersRegistered) {
      Hive.registerAdapters();
      _adaptersRegistered = true;
    }

    profileBox = await _openEncryptedBox(profileBoxName);
    cachedOffMealBox = await _openEncryptedBox(cachedOffMealBoxName);
    cachedOffMealTimestampsBox = await _openEncryptedBox(
      cachedOffMealTimestampsBoxName,
    );
    _appConfigBox = await _openEncryptedBox(appConfigBoxName);
    customMealBox = await _openEncryptedBox(customMealBoxName);
    recipeBox = await _openEncryptedBox(recipeBoxName);
    savedMealBox = await _openEncryptedBox(savedMealBoxName);
    customActivityTemplateBox = await _openEncryptedBox(
      customActivityTemplateBoxName,
    );
  }

  /// Opens the per-profile box-set for [profileId] / [boxSuffix] and
  /// marks it active. Used once at startup for the active profile.
  Future<void> openProfileBoxes(String profileId, String boxSuffix) async {
    _activeProfileId = profileId;
    _activeBoxSuffix = boxSuffix;
    await _openActiveProfileBoxes();
  }

  /// Closes the current profile's box-set and opens [profileId]'s. The
  /// `_switching` guard makes any racing read fail loudly rather than
  /// hitting a half-open box. A second call while the first is still
  /// in-flight is silently ignored to avoid interleaving close/open
  /// cycles.
  Future<void> switchProfile(String profileId, String boxSuffix) async {
    if (profileId == _activeProfileId) return;
    if (_switching) return;
    _switching = true;
    try {
      await _closeActiveProfileBoxes();
      _activeProfileId = profileId;
      _activeBoxSuffix = boxSuffix;
      await _openActiveProfileBoxes();
    } finally {
      _switching = false;
    }
    notifyListeners();
  }

  Future<void> _openActiveProfileBoxes() async {
    final suffix = _activeBoxSuffix;
    _configBox = await _openEncryptedBox(boxNameFor(configBoxName, suffix));
    _intakeBox = await _openEncryptedBox(boxNameFor(intakeBoxName, suffix));
    _userActivityBox = await _openEncryptedBox(
      boxNameFor(userActivityBoxName, suffix),
    );
    _userBox = await _openEncryptedBox(boxNameFor(userBoxName, suffix));
    _trackedDayBox = await _openEncryptedBox(
      boxNameFor(trackedDayBoxName, suffix),
    );
    _weightLogBox = await _openEncryptedBox(
      boxNameFor(weightLogBoxName, suffix),
    );
    _waterIntakeBox = await _openEncryptedBox(
      boxNameFor(waterIntakeBoxName, suffix),
    );
    _favouriteMealBox = await _openEncryptedBox(
      boxNameFor(favouriteMealBoxName, suffix),
    );
    _routineBox = await _openEncryptedBox(boxNameFor(routineBoxName, suffix));
    _workoutBox = await _openEncryptedBox(boxNameFor(workoutBoxName, suffix));
    _customExerciseBox = await _openEncryptedBox(
      boxNameFor(customExerciseBoxName, suffix),
    );
    _clipBox = await _openEncryptedBox(boxNameFor(clipBoxName, suffix));
    _favouriteExerciseBox = await _openEncryptedBox(
      boxNameFor(favouriteExerciseBoxName, suffix),
    );
    _progressPhotoBox = await _openEncryptedBox(
      boxNameFor(progressPhotoBoxName, suffix),
    );
  }

  Future<void> _closeActiveProfileBoxes() async {
    await Future.wait([
      if (_configBox != null) _configBox!.close(),
      if (_intakeBox != null) _intakeBox!.close(),
      if (_userActivityBox != null) _userActivityBox!.close(),
      if (_userBox != null) _userBox!.close(),
      if (_trackedDayBox != null) _trackedDayBox!.close(),
      if (_weightLogBox != null) _weightLogBox!.close(),
      if (_waterIntakeBox != null) _waterIntakeBox!.close(),
      if (_favouriteMealBox != null) _favouriteMealBox!.close(),
      if (_routineBox != null) _routineBox!.close(),
      if (_workoutBox != null) _workoutBox!.close(),
      if (_customExerciseBox != null) _customExerciseBox!.close(),
      if (_clipBox != null) _clipBox!.close(),
      if (_favouriteExerciseBox != null) _favouriteExerciseBox!.close(),
      if (_progressPhotoBox != null) _progressPhotoBox!.close(),
    ]);
    _configBox = null;
    _intakeBox = null;
    _userActivityBox = null;
    _userBox = null;
    _trackedDayBox = null;
    _weightLogBox = null;
    _waterIntakeBox = null;
    _favouriteMealBox = null;
    _routineBox = null;
    _workoutBox = null;
    _customExerciseBox = null;
    _clipBox = null;
    _favouriteExerciseBox = null;
    _progressPhotoBox = null;
  }

  /// Opens (or returns the already-open) box for an arbitrary profile
  /// suffix, using the shared encryption cipher. Used to read/write a
  /// profile other than the active one — e.g. copying a meal into another
  /// profile — without disturbing the active box-set.
  Future<Box<E>> _openEncryptedBox<E>(String name) async {
    try {
      return await Hive.openBox<E>(
        name,
        encryptionCipher: _cipher,
        // Wrong encryption key makes frame CRCs fail. Hive's default
        // crashRecovery=true then truncates the file to "repair" it, which
        // silently wipes user data after a secure-storage key loss. Fail loud
        // instead so the data files remain intact for recovery.
        crashRecovery: false,
      );
    } on HiveError catch (error, stackTrace) {
      // Typical message: "Wrong checksum in hive file $path. ..."
      final lower = error.message.toLowerCase();
      if (lower.contains('checksum') ||
          lower.contains('corrupted') ||
          lower.contains('crc')) {
        Error.throwWithStackTrace(
          HiveStorageIntegrityException.wrongKeyOrCorrupted(error),
          stackTrace,
        );
      }
      rethrow;
    }
  }

  Future<Box<E>> openScopedBox<E>(String baseName, String boxSuffix) {
    return _openEncryptedBox<E>(boxNameFor(baseName, boxSuffix));
  }

  /// Closes a box previously opened via [openScopedBox]. Callers that open a
  /// scoped box-set for a one-off operation (e.g. copying an intake into a
  /// profile that isn't active) should close it afterwards so it doesn't
  /// stay resident — mirroring how switching profiles closes the outgoing
  /// box-set. A no-op if the box isn't open.
  Future<void> closeScopedBox<E>(String baseName, String boxSuffix) async {
    final name = boxNameFor(baseName, boxSuffix);
    if (Hive.isBoxOpen(name)) {
      await Hive.box<E>(name).close();
    }
  }

  /// Permanently removes the box-set belonging to [boxSuffix] from disk.
  /// The profile must not be active (close its boxes by switching away
  /// first). The global cache and profile-registry boxes are never
  /// touched here.
  Future<void> deleteProfileBoxes(String boxSuffix) async {
    for (final base in perProfileBoxNames) {
      await Hive.deleteBoxFromDisk(boxNameFor(base, boxSuffix));
    }
  }

  static List<int> generateNewHiveEncryptionKey() => Hive.generateSecureKey();
}
