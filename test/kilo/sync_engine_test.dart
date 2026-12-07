import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/sync/data/sync_engine.dart';
import 'package:opennutritracker/features/sync/domain/sync_models.dart';

class _Rec {
  String v;
  DateTime? updatedAt;
  DateTime? deletedAt;
  _Rec(this.v, {this.updatedAt, this.deletedAt});
}

/// A local table. [stamped] records carry their own updatedAt (like
/// routines); the rest rely on the engine's content hash.
class _FakeAdapter implements SyncAdapter {
  final bool stamped;
  final bool softDelete;
  final Map<String, _Rec> local = {};
  bool failRead = false;
  final String name;

  _FakeAdapter({this.name = 't', this.stamped = true, this.softDelete = true});

  @override
  String get table => name;
  @override
  String get onConflict => 'id';
  @override
  String get scope => '';
  @override
  bool get filterByProfile => false;

  @override
  Future<List<SyncRow>> readLocal() async {
    if (failRead) throw StateError('read failed');
    return [
      for (final e in local.entries)
        SyncRow(
          key: e.key,
          match: {'id': e.key},
          data: {'id': e.key, 'v': e.value.v},
          updatedAt: stamped ? e.value.updatedAt : null,
          deletedAt: e.value.deletedAt,
        ),
    ];
  }

  @override
  String? keyOfRow(Map<String, dynamic> row) => row['id'] as String;

  @override
  Future<void> apply(Map<String, dynamic> row) async {
    final id = row['id'] as String;
    final deleted = row['deleted_at'] != null;
    if (deleted && !softDelete) {
      local.remove(id);
      return;
    }
    local[id] = _Rec(
      row['v'] as String,
      updatedAt: DateTime.parse(row['updated_at'] as String),
      deletedAt: deleted ? DateTime.parse(row['deleted_at'] as String) : null,
    );
  }
}

class _FakeRemote implements SyncRemote {
  final Map<String, Map<String, Map<String, dynamic>>> tables = {};
  int upserts = 0;

  Map<String, Map<String, dynamic>> t(String n) =>
      tables.putIfAbsent(n, () => {});

  @override
  Future<void> upsert(SyncAdapter a, List<Map<String, dynamic>> rows) async {
    for (final r in rows) {
      upserts++;
      t(a.table)[r['id'] as String] = Map.of(r);
    }
  }

  @override
  Future<void> tombstone(
    SyncAdapter a,
    Map<String, Object> match,
    DateTime at,
  ) async {
    final r = t(a.table)[match['id']];
    if (r == null) return;
    r['deleted_at'] = at.toUtc().toIso8601String();
    r['updated_at'] = at.toUtc().toIso8601String();
  }

  @override
  Future<List<Map<String, dynamic>>> pull(
    SyncAdapter a, {
    String? since,
    required int offset,
    required int limit,
  }) async {
    final s = since == null ? null : DateTime.parse(since);
    final rows =
        t(a.table).values
            .where(
              (r) => s == null || DateTime.parse(r['updated_at']).isAfter(s),
            )
            .toList()
          ..sort(
            (x, y) => DateTime.parse(
              x['updated_at'],
            ).compareTo(DateTime.parse(y['updated_at'])),
          );
    return rows.skip(offset).take(limit).toList();
  }
}

DateTime _t(int minute) => DateTime.utc(2026, 11, 27, 10, minute);

Map<String, dynamic> _row(String id, String v, int minute, {int? deleted}) => {
  'id': id,
  'v': v,
  'created_at': _t(0).toIso8601String(),
  'updated_at': _t(minute).toIso8601String(),
  'deleted_at': deleted == null ? null : _t(deleted).toIso8601String(),
};

void main() {
  late _FakeRemote remote;
  late MemorySyncStateStore store;
  late DateTime now;
  late SyncEngine engine;

  setUp(() {
    remote = _FakeRemote();
    store = MemorySyncStateStore();
    now = _t(30);
    engine = SyncEngine(remote, store, clock: () => now, pageSize: 2);
  });

  Future<SyncReport> run(SyncAdapter a) => engine.syncAll([a]);

  test('pushes new local records, then nothing when unchanged', () async {
    final a = _FakeAdapter()..local['a'] = _Rec('one', updatedAt: _t(5));
    var r = await run(a);
    expect(r.ok, isTrue);
    expect(r.pushed, 1);
    expect(remote.t('t')['a']!['v'], 'one');
    expect(remote.t('t')['a']!['updated_at'], _t(5).toIso8601String());
    r = await run(a);
    expect(r.pushed, 0);
    expect(r.pulled, 0);
  });

  test('a newer server row replaces an unchanged local record', () async {
    final a = _FakeAdapter()..local['a'] = _Rec('old', updatedAt: _t(5));
    await run(a);
    remote.t('t')['a'] = _row('a', 'from phone 2', 20);
    final r = await run(a);
    expect(r.pulled, 1);
    expect(a.local['a']!.v, 'from phone 2');
    expect(a.local['a']!.updatedAt, _t(20));
    expect((await run(a)).pushed, 0);
  });

  test('a newer local edit wins over an older server row', () async {
    final a = _FakeAdapter()..local['a'] = _Rec('v1', updatedAt: _t(5));
    await run(a);
    remote.t('t')['a'] = _row('a', 'server', 10);
    a.local['a'] = _Rec('local edit', updatedAt: _t(15));
    await run(a);
    expect(a.local['a']!.v, 'local edit');
    expect(remote.t('t')['a']!['v'], 'local edit');
  });

  test('an older server row never replaces a newer local record', () async {
    final a = _FakeAdapter()..local['a'] = _Rec('newer', updatedAt: _t(25));
    remote.t('t')['a'] = _row('a', 'older', 10);
    await run(a);
    expect(a.local['a']!.v, 'newer');
    expect(remote.t('t')['a']!['v'], 'newer');
  });

  test('records without their own updatedAt are stamped on change', () async {
    final a = _FakeAdapter(stamped: false)..local['a'] = _Rec('v1');
    await run(a);
    expect(remote.t('t')['a']!['updated_at'], now.toIso8601String());
    // Unchanged content: nothing to push even though time has passed.
    now = _t(40);
    expect((await run(a)).pushed, 0);
    // An edit is stamped with the clock and beats an older server row.
    remote.t('t')['a']!['updated_at'] = _t(35).toIso8601String();
    a.local['a']!.v = 'v2';
    now = _t(45);
    await run(a);
    expect(remote.t('t')['a']!['v'], 'v2');
    // A server row newer than the last known state replaces an unchanged one.
    remote.t('t')['a'] = _row('a', 'v3 elsewhere', 50);
    await run(a);
    expect(a.local['a']!.v, 'v3 elsewhere');
  });

  test('deleted_at hides the record (hard delete locally)', () async {
    final a = _FakeAdapter(softDelete: false)
      ..local['a'] = _Rec('x', updatedAt: _t(5));
    await run(a);
    remote.t('t')['a'] = _row('a', 'x', 20, deleted: 20);
    await run(a);
    expect(a.local.containsKey('a'), isFalse);
    // The deleted row is not pushed back as a live one.
    expect(remote.t('t')['a']!['deleted_at'], isNotNull);
  });

  test('deleted_at is kept as a soft delete locally', () async {
    final a = _FakeAdapter()..local['a'] = _Rec('x', updatedAt: _t(5));
    await run(a);
    remote.t('t')['a'] = _row('a', 'x', 20, deleted: 20);
    await run(a);
    expect(a.local['a']!.deletedAt, _t(20));
  });

  test('a local soft delete is pushed with deleted_at', () async {
    final a = _FakeAdapter()..local['a'] = _Rec('x', updatedAt: _t(5));
    await run(a);
    a.local['a']!
      ..deletedAt = _t(12)
      ..updatedAt = _t(12);
    await run(a);
    expect(remote.t('t')['a']!['deleted_at'], _t(12).toIso8601String());
  });

  test('a record removed locally is soft deleted on the server', () async {
    final a = _FakeAdapter(stamped: false)..local['a'] = _Rec('x');
    await run(a);
    a.local.remove('a');
    now = _t(40);
    final r = await run(a);
    expect(r.pushed, 1);
    expect(remote.t('t')['a']!['deleted_at'], now.toIso8601String());
    // Another phone then drops it too.
    final b = _FakeAdapter(stamped: false, softDelete: false)
      ..local['a'] = _Rec('x');
    final storeB = MemorySyncStateStore();
    final engineB = SyncEngine(remote, storeB, clock: () => _t(50));
    // Phone B knew the record before; give it that history first.
    remote.t('t')['a']!['deleted_at'] = null;
    remote.t('t')['a']!['updated_at'] = _t(1).toIso8601String();
    await engineB.syncAll([b]);
    remote.t('t')['a']!['deleted_at'] = _t(60).toIso8601String();
    remote.t('t')['a']!['updated_at'] = _t(60).toIso8601String();
    await engineB.syncAll([b]);
    expect(b.local.containsKey('a'), isFalse);
  });

  test('a fresh install pulls everything across pages', () async {
    for (var i = 0; i < 5; i++) {
      remote.t('t')['k$i'] = _row('k$i', 'v$i', i + 1);
    }
    final a = _FakeAdapter();
    final r = await run(a);
    expect(r.pulled, 5);
    expect(a.local.keys, unorderedEquals(['k0', 'k1', 'k2', 'k3', 'k4']));
    expect(r.pushed, 0);
  });

  test('a failing table is reported and the others still sync', () async {
    final bad = _FakeAdapter(name: 'bad')..failRead = true;
    final good = _FakeAdapter(name: 'good')
      ..local['a'] = _Rec('x', updatedAt: _t(5));
    final r = await engine.syncAll([bad, good]);
    expect(r.ok, isFalse);
    expect(r.errors.keys, ['bad']);
    expect(remote.t('good')['a']!['v'], 'x');
  });

  test('contentHash ignores key order and detects changes', () {
    expect(contentHash({'a': 1, 'b': 2}), contentHash({'b': 2, 'a': 1}));
    expect(contentHash({'a': 1}), isNot(contentHash({'a': 2})));
  });

  test('derivedUuid is stable; non-uuid ids are not synced', () {
    expect(
      derivedUuid('weight', 'p:2026-11-27'),
      derivedUuid('weight', 'p:2026-11-27'),
    );
    expect(derivedUuid('weight', 'a'), isNot(derivedUuid('day', 'a')));
    expect(asUuidOrNull('own-123'), isNull);
    expect(
      asUuidOrNull('3F2504E0-4F89-41D3-9A0C-0305E82C3301'),
      '3f2504e0-4f89-41d3-9a0c-0305e82c3301',
    );
  });
}
