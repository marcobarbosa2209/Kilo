import 'dart:io';

import 'package:opennutritracker/features/sync/domain/sync_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// [SyncRemote] over the `kilo` schema. Row-level security scopes every
/// call to the signed-in user; `user_id` is added here.
class SupabaseSyncRemote implements SyncRemote {
  final SupabaseClient client;
  SupabaseSyncRemote(this.client);

  String get _uid {
    final id = client.auth.currentUser?.id;
    if (id == null) throw StateError('Not signed in');
    return id;
  }

  SupabaseQueryBuilder _from(SyncAdapter a) =>
      client.schema('kilo').from(a.table);

  @override
  Future<void> upsert(
    SyncAdapter adapter,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return;
    final uid = _uid;
    await _from(adapter).upsert([
      for (final r in rows) {...r, 'user_id': uid},
    ], onConflict: adapter.onConflict);
  }

  @override
  Future<void> tombstone(
    SyncAdapter adapter,
    Map<String, Object> match,
    DateTime at,
  ) async {
    final iso = at.toUtc().toIso8601String();
    await _from(
      adapter,
    ).update({'deleted_at': iso, 'updated_at': iso}).match(match);
  }

  @override
  Future<List<Map<String, dynamic>>> pull(
    SyncAdapter adapter, {
    String? since,
    required int offset,
    required int limit,
  }) async {
    var q = _from(adapter).select();
    if (since != null) q = q.gt('updated_at', since);
    if (adapter.filterByProfile) q = q.eq('profile_id', adapter.scope);
    final res = await q
        .order('updated_at')
        .order('id')
        .range(offset, offset + limit - 1);
    return List<Map<String, dynamic>>.from(res);
  }

  /// Uploads a clip to `clips/<uid>/<workoutId>/<setId>.mp4`; returns the
  /// object path inside the bucket.
  Future<String> uploadClip(File file, String workoutId, String setId) async {
    final path = '$_uid/$workoutId/$setId.mp4';
    await client.storage
        .from('clips')
        .upload(
          path,
          file,
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'video/mp4',
          ),
        );
    return path;
  }
}
