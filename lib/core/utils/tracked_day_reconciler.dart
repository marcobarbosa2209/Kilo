import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_dbo.dart';
import 'package:opennutritracker/core/data/dbo/tracked_day_dbo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/core/utils/tracked_day_total_repair.dart';

final _log = Logger('TrackedDayReconciler');

/// The goals a tracked-day row starts from before its activities raise it.
typedef TrackedDayGoals = ({
  double kcal,
  double? carbs,
  double? fat,
  double? protein,
});

/// Below this a total counts as zero: summing the same entries in another
/// order must not rewrite a row on every launch.
const _epsilon = 1e-6;

/// What the Diary lists under one day: the totals of its intakes.
class _ListedDay {
  var kcal = 0.0;
  var carbs = 0.0;
  var fat = 0.0;
  var protein = 0.0;
}

double _finiteOrZero(double value) => value.isFinite ? value : 0;

/// Groups every intake and activity under the key of the row for the day the Diary
/// lists it under at [offsetMinutes] — the [DayBoundaryCalc.dayLabelOf]
/// rule the listing and `TrackedDayDataSource` use, so the two cannot
/// disagree.
Map<String, _ListedDay> _listedDays(HiveDBProvider db, int offsetMinutes) {
  String keyOf(DateTime moment) =>
      DayBoundaryCalc.dayKeyOf(moment, offsetMinutes);

  final days = <String, _ListedDay>{};
  for (final dbo in db.intakeBox.values) {
    final intake = IntakeEntity.fromIntakeDBO(dbo);
    days.putIfAbsent(keyOf(intake.dateTime), _ListedDay.new)
      ..kcal += _finiteOrZero(intake.totalKcal)
      ..carbs += _finiteOrZero(intake.totalCarbsGram)
      ..fat += _finiteOrZero(intake.totalFatsGram)
      ..protein += _finiteOrZero(intake.totalProteinsGram);
  }
  // A day that lists only activities still gets a row, so the Diary has a
  // day to show them under. Activities add nothing to its goals.
  for (final activity in db.userActivityBox.values) {
    final key = DayBoundaryCalc.dayKeyOf(
      activity.date,
      offsetMinutes,
      clockReading: activity.externalId != null,
    );
    days.putIfAbsent(key, _ListedDay.new);
  }
  return days;
}

/// True unless [stored] is [value] within [_epsilon]; NaN never is.
bool _differs(double? stored, double value) =>
    !(((stored ?? 0) - value).abs() <= _epsilon);

/// Makes every tracked-day row agree with the entries the Diary lists on
/// its day at [offsetMinutes], and returns how many rows it wrote (#1317).
///
/// A row's consumed totals are derived data — the sum of the intakes
/// listed on its day — but every writer keeps them as a running total,
/// so a row keyed to another day than its entries keeps the wrong ones
/// forever: builds before the keying fix filed an entry logged at 02:00
/// under a 04:00 boundary on one day and its calories on the next, and a
/// changed boundary regroups the entries but not the rows. This rewrites
/// those totals as absolute sums:
///
///  * a row whose day lists entries gets its calorie and macro totals
///    summed from that day's intakes;
///  * a day that lists entries but has no row gets one, so the Diary
///    shows its summary instead of "Nothing added";
///  * a row whose day lists nothing is kept, with nothing counted: the
///    calories it still counts belong to entries listed on another day,
///    which now has them. It is never removed, because its goals are the
///    only record of that day's targets. Removed, a later move that lists
///    entries on the day again rebuilt the row from a neighbour and gave
///    it that day's goals and per-nutrient goals (#1440). The Diary
///    calendar marks no day with nothing logged, so a kept row leaves no
///    marker behind.
///
/// Goals stay as they are: logged activities never change a day's calorie
/// or macro goals, so there is no activity credit to move between rows.
///
/// A new row takes the base goals of the nearest row by date — the goal
/// of that period, where the current goal reflects today's weight and
/// settings — and its per-nutrient goals. Only
/// with no row at all does it fall back to [currentGoals], and without
/// those it is not created.
///
/// Everything from the first read to the last write runs in one
/// synchronous step; the returned future only waits for the disk. Dart
/// runs no other code in between, and Hive applies a put to the box
/// before it returns, so no writer can change an entry or a row between
/// this reading and writing them. Existing rows are updated in place,
/// never replaced, so a writer still holding one does not save a stale
/// copy over it. Keep it free of `await`.
///
/// That does not cover a writer that has stored its entry but not yet
/// added it to the row: this would count the entry and the writer would
/// add it again. Call it inside [withTrackedDayLock], which every such
/// writer holds across both steps.
Future<int> reconcileTrackedDays(
  HiveDBProvider db, {
  required int offsetMinutes,
  TrackedDayGoals? currentGoals,
}) {
  final rows = db.trackedDayBox;
  final listed = _listedDays(db, offsetMinutes);

  final written = <dynamic, TrackedDayDBO>{};
  final existing = rows.toMap();
  // New rows first: they read the goals of the existing rows, which the
  // loop below changes in place.
  for (final MapEntry(:key, value: day) in listed.entries) {
    if (existing.containsKey(key)) continue;
    final row = _newRow(DateTime.parse(key), day, existing, currentGoals);
    if (row == null) {
      _log.warning('No goal to create the tracked day of $key from');
      continue;
    }
    written[key] = row;
  }

  for (final MapEntry(:key, value: row) in existing.entries) {
    // A day that lists nothing counts nothing, but keeps its row and goals.
    final day = listed[key] ?? _ListedDay();
    var changed = false;
    if (_differs(row.caloriesTracked, day.kcal) ||
        _differs(row.carbsTracked, day.carbs) ||
        _differs(row.fatTracked, day.fat) ||
        _differs(row.proteinTracked, day.protein)) {
      row
        ..caloriesTracked = day.kcal
        ..carbsTracked = day.carbs
        ..fatTracked = day.fat
        ..proteinTracked = day.protein;
      changed = true;
    }
    if (changed) written[key] = row;
  }

  if (written.isEmpty) return Future.value(0);
  return rows.putAll(written).then((_) => written.length);
}

/// The row of [date], which lists [day] but has none: base goals from the
/// nearest row (or [currentGoals] when there is none), and totals summed
/// from its intakes.
TrackedDayDBO? _newRow(
  DateTime date,
  _ListedDay day,
  Map<dynamic, TrackedDayDBO> rows,
  TrackedDayGoals? currentGoals,
) {
  // Counted in calendar days, not hours: the keys parse to local
  // midnights, and across a daylight-saving change two of those are 23 or
  // 25 hours apart, which would break the tie between rows a day either
  // side.
  int dayNumber(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  final target = dayNumber(date);
  String? nearestKey;
  int? nearestDistance;
  for (final key in rows.keys) {
    final rowDate = key is String ? DateTime.tryParse(key) : null;
    if (rowDate == null) continue;
    final distance = (dayNumber(rowDate) - target).abs();
    // Ties go to the earlier day.
    if (nearestDistance == null ||
        distance < nearestDistance ||
        (distance == nearestDistance && rowDate.isBefore(date))) {
      nearestKey = key as String;
      nearestDistance = distance;
    }
  }

  final nearest = nearestKey == null ? null : rows[nearestKey];
  TrackedDayGoals? base = currentGoals;
  if (nearest != null) {
    base = (
      kcal: nearest.calorieGoal,
      carbs: nearest.carbsGoal,
      fat: nearest.fatGoal,
      protein: nearest.proteinGoal,
    );
  }
  if (base == null) return null;

  return TrackedDayDBO(
    day: date,
    calorieGoal: base.kcal,
    caloriesTracked: day.kcal,
    carbsGoal: base.carbs,
    carbsTracked: day.carbs,
    fatGoal: base.fat,
    fatTracked: day.fat,
    proteinGoal: base.protein,
    proteinTracked: day.protein,
    fibreGoal: nearest?.fibreGoal,
    satFatGoal: nearest?.satFatGoal,
    sugarsGoal: nearest?.sugarsGoal,
    sodiumGoal: nearest?.sodiumGoal,
    calciumGoal: nearest?.calciumGoal,
    ironGoal: nearest?.ironGoal,
    potassiumGoal: nearest?.potassiumGoal,
    vitaminDGoal: nearest?.vitaminDGoal,
    vitaminB12Goal: nearest?.vitaminB12Goal,
    magnesiumGoal: nearest?.magnesiumGoal,
  );
}

/// Kilo: the day always starts at midnight, so the boundary is 0.
int _offsetMinutesNow(ConfigDataSource configDataSource) => 0;

/// Runs [reconcileTrackedDays] at the configured boundary (#1317), moving
/// the active profile's rows from the boundary they are keyed by.
///
/// Called on every profile activation — startup and a profile switch —
/// before anything reads the rows, like `ensureTrackedDayTotalsFinite`.
/// That covers the rows older builds keyed to another day than the
/// Diary lists their entries under, days they left without a row, and,
/// because the boundary is app-wide, a profile that was not active when
/// the boundary moved.
///
/// The boundary the rows are keyed by is the profile's recorded
/// [ConfigDBO.trackedDaysOffsetMinutes], or 0 for rows no build since
/// #1317 has touched. The boundary is recorded in the same step. Once it matches, this is
/// one in-memory scan of the entries and no write.
///
/// [currentGoals] is only asked for when the profile lists entries but
/// has no row at all, so there is no nearer goal to start one from. It is
/// awaited before the reconciliation reads anything.
Future<int> ensureTrackedDaysMatchEntries(
  HiveDBProvider db,
  ConfigDataSource configDataSource, {
  Future<TrackedDayGoals> Function()? currentGoals,
}) async {
  TrackedDayGoals? goals;
  if (currentGoals != null &&
      db.trackedDayBox.isEmpty &&
      (db.intakeBox.isNotEmpty || db.userActivityBox.isNotEmpty)) {
    try {
      goals = await currentGoals();
    } catch (e, stack) {
      _log.warning('Could not compute the current goals', e, stack);
    }
  }
  final changed = await withTrackedDayLock(() async {
    final offset = _offsetMinutesNow(configDataSource);
    final recordedBy = configDataSource.getConfigNow().trackedDaysOffsetMinutes;
    final rowsWritten = reconcileTrackedDays(
      db,
      offsetMinutes: offset,
      currentGoals: goals,
    );
    final recorded = recordedBy == offset
        ? null
        : configDataSource.setConfigTrackedDaysOffsetMinutes(offset);
    final changed = await rowsWritten;
    await recorded;
    return changed;
  });
  if (changed > 0) {
    _log.info(
      'Brought $changed tracked days in line with the entries the Diary '
      'lists on them (#1317)',
    );
  }
  return changed;
}

/// Records the configured boundary as the one the active profile's rows
/// are keyed by, for a profile that has just been emptied (#1317).
///
/// [ensureTrackedDaysMatchEntries] reads a missing record as a legacy
/// history keyed at midnight. A reset profile has no such history, but
/// the boundary is app-wide and survives the reset, so rows it writes
/// next are keyed by that boundary. Left unrecorded, the next activation
/// would move them as if they were midnight-keyed and credit an activity
/// before the boundary a second time. Must run inside the tracked-day
/// lock that emptied the rows, so nothing is written between the two.
Future<void> recordTrackedDayBoundary(ConfigDataSource configDataSource) =>
    configDataSource.setConfigTrackedDaysOffsetMinutes(
      _offsetMinutesNow(configDataSource),
    );

/// The tracked-day repairs every profile activation runs — startup and a
/// profile switch — before anything reads the rows (#1317, #1254).
///
/// The reconciliation goes first: it rewrites every row's totals as the
/// sums of the entries listed on its day, a NaN total included, so the
/// NaN repair after it only finds a row another writer broke in between.
Future<void> ensureTrackedDaysRepaired(
  HiveDBProvider db,
  ConfigDataSource configDataSource, {
  Future<TrackedDayGoals> Function()? currentGoals,
}) async {
  await ensureTrackedDaysMatchEntries(
    db,
    configDataSource,
    currentGoals: currentGoals,
  );
  await ensureTrackedDayTotalsFinite(db, configDataSource);
}

/// Runs a restore's [write] of entries and rows, then reconciles the rows'
/// consumed totals with the entries now on file (#1317).
///
/// Logged activities never change a day's goals, so there is no activity
/// credit to move: [importedDayKeys], [importedActivities] and
/// [keyedByOffsetMinutes] describe the archive but no longer affect the
/// result. Records the configured boundary as the one this profile's rows
/// are keyed by now. Runs under [withTrackedDayLock], so no writer changes
/// the rows between the write and the reconciliation.
Future<int> restoreTrackedDays(
  HiveDBProvider db,
  ConfigDataSource configDataSource, {
  required Future<void> Function() write,
  required Set<String> importedDayKeys,
  required Iterable<UserActivityDBO> importedActivities,
  required int? keyedByOffsetMinutes,
}) => withTrackedDayLock(() async {
  final offset = _offsetMinutesNow(configDataSource);
  await write();
  final rowsWritten = reconcileTrackedDays(db, offsetMinutes: offset);
  final recorded = configDataSource.setConfigTrackedDaysOffsetMinutes(offset);
  final changed = await rowsWritten;
  await recorded;
  return changed;
});
