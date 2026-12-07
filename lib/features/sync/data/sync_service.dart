import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:hive_ce/hive.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/sync/data/hive_sync_adapters.dart';
import 'package:opennutritracker/features/sync/data/hive_sync_state_store.dart';
import 'package:opennutritracker/features/sync/data/supabase_sync_remote.dart';
import 'package:opennutritracker/features/sync/data/sync_engine.dart';
import 'package:opennutritracker/features/sync/domain/sync_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _log = Logger('SyncService');

/// Optional account, backup and sync. Local-first: Hive is the source of
/// truth and nothing here blocks the UI on the network. Every failure ends
/// as a quiet status ("Last sync failed. Will retry.").
class SyncService extends ChangeNotifier with WidgetsBindingObserver {
  static const debounce = Duration(seconds: 10);

  final HiveDBProvider _hive;
  final SupabaseClient _client;
  late final SupabaseSyncRemote _remote = SupabaseSyncRemote(_client);

  SyncStateStore? _store;
  SyncEngine? _engine;
  bool _started = false;
  bool _running = false;
  bool _again = false;
  bool _lastFailed = false;
  Timer? _timer;
  StreamSubscription<AuthState>? _authSub;
  final _boxSubs = <StreamSubscription<BoxEvent>>[];

  /// Fires after a sync wrote pulled rows into Hive, so screens can reload.
  final pulled = ValueNotifier<int>(0);

  SyncService(this._hive, this._client);

  // ---- state -------------------------------------------------------------

  bool get signedIn => _client.auth.currentSession != null;
  String? get email => _client.auth.currentUser?.email;
  bool get enabled => signedIn && _store?.meta('enabled') == 'on';
  bool get syncing => _running;
  bool get lastFailed => _lastFailed;

  DateTime? get lastSyncedAt {
    final v = _store?.meta('lastSynced');
    return v == null ? null : DateTime.tryParse(v);
  }

  bool get _backUpClips =>
      _hive.appConfigBox.get('ConfigKey')?.backUpClips == true;

  // ---- lifecycle ---------------------------------------------------------

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      await _ensureStore();
      _authSub = _client.auth.onAuthStateChange.listen((_) {
        notifyListeners();
      });
      WidgetsBinding.instance.addObserver(this);
      _hive.addListener(_watchBoxes);
      _watchBoxes();
      if (enabled) unawaited(syncNow());
    } catch (e, st) {
      _log.warning('Sync did not start', e, st);
    }
  }

  Future<SyncStateStore> _ensureStore() async {
    final s = _store ??= await HiveSyncStateStore.open();
    _engine ??= SyncEngine(_remote, s);
    return s;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && enabled) {
      unawaited(syncNow());
    }
  }

  void _watchBoxes() {
    for (final s in _boxSubs) {
      s.cancel();
    }
    _boxSubs.clear();
    try {
      final boxes = <BoxBase<dynamic>>[
        _hive.profileBox,
        _hive.appConfigBox,
        _hive.customMealBox,
        _hive.recipeBox,
        _hive.savedMealBox,
        _hive.intakeBox,
        _hive.userBox,
        _hive.configBox,
        _hive.trackedDayBox,
        _hive.weightLogBox,
        _hive.waterIntakeBox,
        _hive.routineBox,
        _hive.workoutBox,
        _hive.customExerciseBox,
        _hive.clipBox,
      ];
      for (final b in boxes) {
        _boxSubs.add(b.watch().listen((_) => _scheduleSync()));
      }
    } catch (_) {
      // A profile switch is in progress; the provider notifies when done.
    }
  }

  void _scheduleSync() {
    if (!enabled) return;
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(syncNow()));
  }

  // ---- account -----------------------------------------------------------

  /// Returns an error message to show, or null on success.
  Future<String?> signIn(String email, String password) => _auth(
    () => _client.auth.signInWithPassword(email: email, password: password),
  );

  Future<String?> signUp(String email, String password) => _auth(
    () => _client.auth.signUp(email: email, password: password),
    isSignUp: true,
  );

  Future<String?> _auth(
    Future<AuthResponse> Function() call, {
    bool isSignUp = false,
  }) async {
    try {
      final store = await _ensureStore();
      final res = await call();
      final user = res.session?.user;
      if (user == null) {
        return isSignUp
            ? 'Check your email to confirm the account, then sign in.'
            : 'Sign in did not complete. Try again.';
      }
      // A different account than last time: everything here is new to it.
      if (store.meta('uid') != user.id) {
        await _resetLedger(keepEnabled: false);
        await store.setMeta('uid', user.id);
      }
      await store.setMeta('enabled', 'on');
      _lastFailed = false;
      notifyListeners();
      return null;
    } on AuthException catch (e) {
      final m = e.message;
      if (m.toLowerCase().contains('invalid login')) {
        return 'The email or password is wrong.';
      }
      return m.isEmpty ? 'Sign in failed. Try again.' : m;
    } catch (_) {
      return 'No connection. Check your network and try again.';
    }
  }

  /// Signs in or restores: waits for the first pull so a fresh install
  /// has its data when this returns. True when a profile with body stats
  /// exists afterwards.
  Future<bool> restore() async {
    await syncNow();
    return hasProfileData;
  }

  /// Whether the active profile has body stats (a set-up install).
  bool get hasProfileData {
    try {
      return _hive.userBox.containsKey('UserKey');
    } catch (_) {
      return false;
    }
  }

  Future<void> setEnabled(bool on) async {
    final store = await _ensureStore();
    await store.setMeta('enabled', on ? 'on' : 'off');
    notifyListeners();
    if (on) unawaited(syncNow());
  }

  /// Keeps all local data.
  Future<void> signOut() async {
    _timer?.cancel();
    try {
      await _client.auth.signOut();
    } catch (_) {
      // Offline: the local session is dropped regardless.
      try {
        await _client.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
    }
    final store = await _ensureStore();
    await store.setMeta('enabled', null);
    _lastFailed = false;
    notifyListeners();
  }

  /// Forgets what was synced (after delete-all), so the next sync pulls
  /// the backup back instead of deleting it.
  Future<void> forgetLocalState() async {
    await _resetLedger(keepEnabled: true);
    notifyListeners();
  }

  Future<void> _resetLedger({required bool keepEnabled}) async {
    final store = await _ensureStore();
    final enabled = store.meta('enabled');
    final uid = store.meta('uid');
    await store.clear();
    if (keepEnabled) {
      if (enabled != null) await store.setMeta('enabled', enabled);
      if (uid != null) await store.setMeta('uid', uid);
    }
  }

  // ---- sync --------------------------------------------------------------

  Future<void> syncNow() async {
    if (!enabled) return;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    _lastFailed = false;
    notifyListeners();
    try {
      do {
        _again = false;
        await _runOnce();
      } while (_again);
    } catch (e, st) {
      _log.warning('Sync failed', e, st);
      _lastFailed = true;
    } finally {
      _running = false;
      notifyListeners();
    }
  }

  Future<void> _runOnce() async {
    final store = await _ensureStore();
    final engine = _engine!;
    var failed = false;
    if (_backUpClips) failed = !await _uploadClips();
    final report = await engine.syncAll(
      HiveSyncAdapters.forActiveProfile(_hive),
    );
    for (final e in report.errors.entries) {
      _log.warning('Sync of ${e.key} failed: ${e.value}');
    }
    if (report.pulled > 0) pulled.value++;
    if (report.ok && !failed) {
      await store.setMeta('lastSynced', DateTime.now().toIso8601String());
      _lastFailed = false;
    } else {
      _lastFailed = true;
    }
  }

  /// Uploads clip files not yet backed up. False when any upload failed.
  Future<bool> _uploadClips() async {
    var ok = true;
    for (final clip in _hive.clipBox.values.toList()) {
      if (clip.backedUpAt != null || clip.localPath.isEmpty) continue;
      if (asUuidOrNull(clip.id) == null) continue;
      final file = File(clip.localPath);
      try {
        if (!await file.exists()) continue;
        final path = await _remote.uploadClip(file, clip.workoutId, clip.setId);
        clip
          ..remotePath = path
          ..backedUpAt = DateTime.now();
        await clip.save();
      } catch (e) {
        _log.warning('Clip upload failed: $e');
        ok = false;
      }
    }
    return ok;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _authSub?.cancel();
    for (final s in _boxSubs) {
      s.cancel();
    }
    _hive.removeListener(_watchBoxes);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

/// "Last synced 2 min ago" and the quiet failure line.
String syncStatusLine({
  required DateTime? lastSyncedAt,
  required bool failed,
  required bool syncing,
  DateTime? now,
}) {
  if (failed) return 'Last sync failed. Will retry.';
  if (syncing) return 'Syncing';
  if (lastSyncedAt == null) return 'Not synced yet';
  final d = (now ?? DateTime.now()).difference(lastSyncedAt);
  if (d.inSeconds < 60) return 'Last synced just now';
  if (d.inMinutes < 60) return 'Last synced ${d.inMinutes} min ago';
  if (d.inHours < 24) return 'Last synced ${d.inHours} h ago';
  return 'Last synced ${d.inDays} d ago';
}
