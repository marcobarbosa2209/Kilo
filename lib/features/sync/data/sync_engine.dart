import 'package:opennutritracker/features/sync/domain/sync_models.dart';

/// What one run did.
class SyncReport {
  int pushed = 0;
  int pulled = 0;
  final errors = <String, Object>{};

  bool get ok => errors.isEmpty;
}

class _Pending {
  final SyncRow? row;
  final String hash;
  final DateTime ts;
  final Map<String, Object> match;

  _Pending(this.row, this.hash, this.ts, this.match);

  bool get isTombstone => row == null;
}

/// Pushes local changes and pulls server changes, table by table.
///
/// Rules (docs/06-data-model.md, "Sync rules"): the phone is the source of
/// truth; last write wins on `updated_at`; `deleted_at` hides a record. A
/// change is found by comparing a content hash with the one stored when the
/// record was last pushed or pulled, so record types that keep no
/// `updatedAt` need no change.
class SyncEngine {
  final SyncRemote remote;
  final SyncStateStore store;
  final DateTime Function() clock;
  final int pageSize;

  SyncEngine(
    this.remote,
    this.store, {
    DateTime Function()? clock,
    this.pageSize = 500,
  }) : clock = clock ?? DateTime.now;

  /// Runs every adapter. A table that fails is reported and skipped; the
  /// rest still sync.
  Future<SyncReport> syncAll(List<SyncAdapter> adapters) async {
    final report = SyncReport();
    for (final a in adapters) {
      try {
        await syncTable(a, report);
      } catch (e) {
        report.errors[a.table] = e;
      }
    }
    return report;
  }

  Future<void> syncTable(SyncAdapter a, SyncReport report) async {
    final sk = '${a.table}@${a.scope}';
    final entries = store.entries(sk);
    final now = clock();

    // 1. What changed here since the last sync.
    final local = await a.readLocal();
    final localKeys = <String>{};
    final pending = <String, _Pending>{};
    for (final row in local) {
      localKeys.add(row.key);
      final hash = row.hash;
      if (entries[row.key]?.hash == hash) continue;
      pending[row.key] = _Pending(row, hash, row.updatedAt ?? now, row.match);
    }
    for (final e in entries.entries) {
      if (localKeys.contains(e.key)) continue;
      pending[e.key] = _Pending(null, '', now, e.value.match);
    }

    // 2. Pull. A server row replaces the local one only when it is newer.
    final since = store.lastPull(sk);
    var maxSeen = since;
    DateTime? maxSeenAt = since == null ? null : DateTime.parse(since);
    final applied = <String, DateTime>{};
    var offset = 0;
    while (true) {
      final rows = await remote.pull(
        a,
        since: since,
        offset: offset,
        limit: pageSize,
      );
      for (final r in rows) {
        final updatedRaw = r['updated_at'] as String;
        final remoteTs = DateTime.parse(updatedRaw);
        if (maxSeenAt == null || remoteTs.isAfter(maxSeenAt)) {
          maxSeenAt = remoteTs;
          maxSeen = updatedRaw;
        }
        final key = a.keyOfRow(r);
        if (key == null) continue;
        final localTs = pending[key]?.ts ?? entries[key]?.ts;
        if (localTs != null && !remoteTs.isAfter(localTs)) continue;
        await a.apply(r);
        pending.remove(key);
        applied[key] = remoteTs;
        report.pulled++;
      }
      if (rows.length < pageSize) break;
      offset += pageSize;
    }
    if (applied.isNotEmpty) {
      final after = {for (final row in await a.readLocal()) row.key: row};
      final seen = <String, SyncEntry>{};
      final gone = <String>[];
      for (final e in applied.entries) {
        final row = after[e.key];
        if (row == null) {
          gone.add(e.key);
        } else {
          seen[e.key] = SyncEntry(row.hash, e.value, row.match);
        }
      }
      await store.putEntries(sk, seen, gone);
    }
    if (maxSeen != null) await store.setLastPull(sk, maxSeen);

    // 3. Push what is still ahead of the server.
    final up = <String, SyncEntry>{};
    final rows = <Map<String, dynamic>>[];
    final tombs = <String, _Pending>{};
    for (final e in pending.entries) {
      final p = e.value;
      final row = p.row;
      if (row == null) {
        tombs[e.key] = p;
        continue;
      }
      rows.add({
        ...row.data,
        'created_at': (row.createdAt ?? p.ts).toUtc().toIso8601String(),
        'updated_at': p.ts.toUtc().toIso8601String(),
        'deleted_at': row.deletedAt?.toUtc().toIso8601String(),
      });
      up[e.key] = SyncEntry(p.hash, p.ts, p.match);
    }
    for (var i = 0; i < rows.length; i += 200) {
      await remote.upsert(a, rows.sublist(i, (i + 200).clamp(0, rows.length)));
    }
    for (final t in tombs.values) {
      await remote.tombstone(a, t.match, t.ts);
    }
    if (up.isNotEmpty || tombs.isNotEmpty) {
      await store.putEntries(sk, up, tombs.keys);
    }
    report.pushed += rows.length + tombs.length;
  }
}
