import 'dart:convert';

import 'package:uuid/uuid.dart';

const _uuid = Uuid();
final _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-'
  r'[0-9a-fA-F]{12}$',
);

/// [id] lower-cased when it is a uuid, else null (such a record is not
/// synced: it cannot be given a server id that maps back to it).
String? asUuidOrNull(String? id) =>
    id != null && _uuidPattern.hasMatch(id) ? id.toLowerCase() : null;

/// A stable uuid (v5) for a record that has no uuid of its own, derived from
/// its [type] and [key]. The same input gives the same id on every device.
String derivedUuid(String type, String key) =>
    _uuid.v5(Namespace.url.value, 'kilo-sync:$type:$key');

/// Round-trips [value] through JSON so nested objects become plain maps.
Object? plainJson(Object? value) => jsonDecode(jsonEncode(value));

/// A short fingerprint of [value] that does not depend on map key order.
String contentHash(Object? value) {
  final text = jsonEncode(_canonical(value));
  var h1 = 0x811c9dc5;
  var h2 = 0x01000193 ^ text.length;
  for (final unit in text.codeUnits) {
    h1 = ((h1 ^ unit) * 0x01000193) & 0xffffffff;
    h2 = ((h2 + unit) * 0x5bd1e995) & 0xffffffff;
    h2 ^= h2 >> 13;
  }
  return '${h1.toRadixString(16).padLeft(8, '0')}'
      '${h2.toRadixString(16).padLeft(8, '0')}';
}

Object? _canonical(Object? v) {
  if (v is Map) {
    final keys = v.keys.map((k) => '$k').toList()..sort();
    return {for (final k in keys) k: _canonical(v[k])};
  }
  if (v is List) return [for (final e in v) _canonical(e)];
  if (v is DateTime) return v.toUtc().toIso8601String();
  return v;
}

/// One local record as a server row.
class SyncRow {
  /// The record's identity on this device, unique within its table and scope.
  final String key;

  /// The table's columns, minus `user_id` and the three timestamps.
  final Map<String, dynamic> data;

  /// The record's own change time when it keeps one; null means the engine
  /// stamps the time it first sees the content change.
  final DateTime? updatedAt;
  final DateTime? createdAt;
  final DateTime? deletedAt;

  /// The primary key columns (minus `user_id`), to soft-delete the row.
  final Map<String, Object> match;

  const SyncRow({
    required this.key,
    required this.data,
    required this.match,
    this.updatedAt,
    this.createdAt,
    this.deletedAt,
  });

  /// What changes when the record changes.
  String get hash => contentHash({'d': data, 'u': updatedAt, 'x': deletedAt});
}

/// How one local record type maps to one `kilo.*` table.
abstract class SyncAdapter {
  String get table;

  /// The `on_conflict` columns of the upsert (the table's primary key).
  String get onConflict;

  /// '' for user-wide records, else the profile's sync id.
  String get scope;

  /// Whether the pull is narrowed to `profile_id = scope`.
  bool get filterByProfile;

  /// Every local record of this type, soft-deleted ones included.
  Future<List<SyncRow>> readLocal();

  /// The local key a server row maps to, or null when it is not ours.
  String? keyOfRow(Map<String, dynamic> row);

  /// Writes a server row (deleted or not) into the local store. The record's
  /// local change time becomes the row's `updated_at`.
  Future<void> apply(Map<String, dynamic> row);
}

/// A server entry for the table, for pushing and pulling.
abstract class SyncRemote {
  Future<void> upsert(SyncAdapter adapter, List<Map<String, dynamic>> rows);

  Future<void> tombstone(
    SyncAdapter adapter,
    Map<String, Object> match,
    DateTime at,
  );

  /// Rows with `updated_at` greater than [since] (a server timestamp
  /// string), oldest first.
  Future<List<Map<String, dynamic>>> pull(
    SyncAdapter adapter, {
    String? since,
    required int offset,
    required int limit,
  });
}

/// What the engine remembers about a record it has seen.
class SyncEntry {
  final String hash;
  final DateTime ts;
  final Map<String, Object> match;

  const SyncEntry(this.hash, this.ts, this.match);

  List<Object> toJson() => [hash, ts.toUtc().toIso8601String(), match];

  factory SyncEntry.fromJson(List<dynamic> j) => SyncEntry(
    j[0] as String,
    DateTime.parse(j[1] as String),
    Map<String, Object>.from(j[2] as Map),
  );
}

/// The small local ledger: last pull per table and the last known state of
/// every record, which is how changes are found without touching the
/// record types.
abstract class SyncStateStore {
  String? lastPull(String stateKey);
  Future<void> setLastPull(String stateKey, String value);
  Map<String, SyncEntry> entries(String stateKey);
  Future<void> putEntries(
    String stateKey,
    Map<String, SyncEntry> upserts,
    Iterable<String> removes,
  );
  String? meta(String name);
  Future<void> setMeta(String name, String? value);

  /// Forgets everything (sign-out of a wiped install, delete all data).
  Future<void> clear();
}

class MemorySyncStateStore implements SyncStateStore {
  final _pull = <String, String>{};
  final _entries = <String, Map<String, SyncEntry>>{};
  final _meta = <String, String>{};

  @override
  String? lastPull(String stateKey) => _pull[stateKey];

  @override
  Future<void> setLastPull(String stateKey, String value) async =>
      _pull[stateKey] = value;

  @override
  Map<String, SyncEntry> entries(String stateKey) =>
      Map.of(_entries[stateKey] ?? {});

  @override
  Future<void> putEntries(
    String stateKey,
    Map<String, SyncEntry> upserts,
    Iterable<String> removes,
  ) async {
    final m = _entries.putIfAbsent(stateKey, () => {});
    m.addAll(upserts);
    for (final k in removes) {
      m.remove(k);
    }
  }

  @override
  String? meta(String name) => _meta[name];

  @override
  Future<void> setMeta(String name, String? value) async {
    if (value == null) {
      _meta.remove(name);
    } else {
      _meta[name] = value;
    }
  }

  @override
  Future<void> clear() async {
    _pull.clear();
    _entries.clear();
    _meta.clear();
  }
}
