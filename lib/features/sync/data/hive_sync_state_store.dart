import 'dart:convert';

import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/features/sync/domain/sync_models.dart';

/// [SyncStateStore] in a small Hive box of its own. It holds timestamps and
/// content fingerprints only, never the records.
class HiveSyncStateStore implements SyncStateStore {
  static const boxName = 'SyncStateBox';

  final Box<String> _box;
  final _cache = <String, Map<String, SyncEntry>>{};

  HiveSyncStateStore._(this._box);

  static Future<HiveSyncStateStore> open() async =>
      HiveSyncStateStore._(await Hive.openBox<String>(boxName));

  @override
  String? lastPull(String stateKey) => _box.get('pull:$stateKey');

  @override
  Future<void> setLastPull(String stateKey, String value) =>
      _box.put('pull:$stateKey', value);

  Map<String, SyncEntry> _load(String stateKey) {
    return _cache.putIfAbsent(stateKey, () {
      final raw = _box.get('entries:$stateKey');
      if (raw == null) return {};
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final e in j.entries)
          e.key: SyncEntry.fromJson(e.value as List<dynamic>),
      };
    });
  }

  @override
  Map<String, SyncEntry> entries(String stateKey) => Map.of(_load(stateKey));

  @override
  Future<void> putEntries(
    String stateKey,
    Map<String, SyncEntry> upserts,
    Iterable<String> removes,
  ) async {
    final m = _load(stateKey);
    m.addAll(upserts);
    for (final k in removes) {
      m.remove(k);
    }
    await _box.put(
      'entries:$stateKey',
      jsonEncode({for (final e in m.entries) e.key: e.value.toJson()}),
    );
  }

  @override
  String? meta(String name) => _box.get('meta:$name');

  @override
  Future<void> setMeta(String name, String? value) =>
      value == null ? _box.delete('meta:$name') : _box.put('meta:$name', value);

  @override
  Future<void> clear() async {
    _cache.clear();
    await _box.clear();
  }
}
