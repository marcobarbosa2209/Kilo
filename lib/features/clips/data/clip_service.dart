import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueNotifier, VoidCallback;
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/clips/data/clip_exporter.dart';
import 'package:opennutritracker/features/clips/domain/clip_math.dart';
import 'package:opennutritracker/features/train/data/train_dbo.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/presentation/bloc/active_workout_cubit.dart';
import 'package:path_provider/path_provider.dart';

/// Where a clip belongs: the set it is recorded for.
class ClipTarget {
  final String workoutId;
  final String workoutExerciseId;
  final String setId;
  final String exerciseId;

  /// "Barbell bent over row, set 2".
  final String title;

  /// "Set 2, 60 x 7" (shown on the trim screen; null when not known).
  final String? detail;

  const ClipTarget({
    required this.workoutId,
    required this.workoutExerciseId,
    required this.setId,
    required this.exerciseId,
    required this.title,
    this.detail,
  });
}

/// Stores, deletes and cleans up clips: the file under Documents
/// `clips/<workoutId>/<setId>.mp4` plus its [ClipDBO].
///
/// Saving is two stages so it is both instant and safe. Stage 1 copies the
/// kept range without re-encoding (`<setId>.mov`, a fraction of a second
/// however long the source is): the clip exists and plays at once. Stage 2
/// compresses that small file to 480p or 720p (`<setId>.mp4`) in the
/// background. If stage 2 fails or the app is killed the stage 1 file stays
/// as the clip, and an unfinished job (`<setId>.job.json`) is picked up at
/// the next launch ([resumeJobs]).
class ClipService {
  final TrainRepository _repo;
  final ClipExporter exporter;
  final Future<String> Function() _docs;
  final DateTime Function() _now;

  ClipService({
    required TrainRepository repo,
    required this.exporter,
    Future<String> Function()? documentsPath,
    DateTime Function()? now,
  }) : _repo = repo,
       _docs =
           documentsPath ??
           (() async => (await getApplicationDocumentsDirectory()).path),
       _now = now ?? DateTime.now;

  factory ClipService.fromLocator() => ClipService(
    repo: locator<TrainRepository>(),
    exporter: ChannelClipExporter(),
  );

  static String relativePath(String workoutId, String setId) =>
      'clips/$workoutId/$setId.mp4';

  static String _fastPath(String rel) =>
      rel.replaceFirst(RegExp(r'\.mp4$'), '.mov');
  static String _tmpPath(String rel) =>
      rel.replaceFirst(RegExp(r'\.mp4$'), '.tmp.mp4');
  static String _jobPath(String rel) =>
      rel.replaceFirst(RegExp(r'\.mp4$'), '.job.json');

  static String thumbRelativePath(String clipPath) =>
      clipPath.replaceFirst(RegExp(r'\.(mp4|mov)$'), '.jpg');

  Future<File> file(ClipDBO c) async => File('${await _docs()}/${c.localPath}');

  Future<File> thumbFile(ClipDBO c) async =>
      File('${await _docs()}/${thumbRelativePath(c.localPath)}');

  /// Clips whose stage 1 is still running (no file to play yet).
  static final Set<String> _pending = {};

  /// Clips with any stage running.
  static final Set<String> _busy = {};

  /// The clips with a stage running, for spinners on their tiles.
  static final ValueNotifier<Set<String>> busyIds = ValueNotifier({});

  static void _mark(String id, bool on) {
    on ? _busy.add(id) : _busy.remove(id);
    busyIds.value = {..._busy};
  }

  /// Clips deleted while a stage was running; their files are dropped when
  /// it ends.
  static final Set<String> _cancelled = {};

  /// Completes once a pending clip's thumbnail has been tried.
  static final Map<String, Completer<void>> _thumbReady = {};

  /// True while the clip is not playable yet (stage 1 running).
  static bool isPending(String clipId) => _pending.contains(clipId);

  /// The clip's thumbnail, made from the video when it is missing (clips
  /// from before thumbnails existed). Null when there is none to show.
  Future<File?> ensureThumbnail(ClipDBO c) async {
    await _thumbReady[c.id]?.future;
    final thumb = await thumbFile(c);
    if (await thumb.exists()) return thumb;
    if (isPending(c.id)) return null;
    final video = await file(c);
    if (!await video.exists()) return null;
    final ok = await exporter.thumbnail(
      input: video.path,
      output: thumb.path,
      atMs: (c.durationMs ~/ 2).clamp(0, 500),
    );
    return ok && await thumb.exists() ? thumb : null;
  }

  /// Saves the clip at once: the record and the set's link exist before
  /// this returns, and the clip plays a moment later (stage 1). Stage 2
  /// compresses it in the background. If stage 1 fails the clip is removed
  /// again and [onFailed] is called. The caller attaches the returned clip
  /// to the set.
  Future<ClipDBO> saveInBackground({
    required ClipTarget target,
    required String input,
    required TrimRange range,
    required String quality,
    VoidCallback? onFailed,
  }) async {
    final rel = relativePath(target.workoutId, target.setId);
    final height = ClipMath.height(quality);
    final clip = ClipDBO(
      id: target.setId,
      setId: target.setId,
      workoutId: target.workoutId,
      exerciseId: target.exerciseId,
      localPath: _fastPath(rel),
      durationMs: range.lengthMs,
      bytes: ClipMath.estimateBytes(range.lengthMs, quality),
      height: height,
      recordedAt: _now(),
    );
    _pending.add(clip.id);
    _mark(clip.id, true);
    _cancelled.remove(clip.id);
    _thumbReady[clip.id] = Completer<void>();
    await _repo.saveClip(clip);
    final job = _Job(
      clipId: clip.id,
      input: input,
      startMs: range.startMs,
      endMs: range.endMs,
      height: height,
      rel: rel,
    );
    await _writeJob(job);
    unawaited(_run(clip, job, onFailed: onFailed));
    return clip;
  }

  Future<void> _writeJob(_Job j) async {
    try {
      final f = File('${await _docs()}/${_jobPath(j.rel)}');
      await f.parent.create(recursive: true);
      await f.writeAsString(jsonEncode(j.toJson()));
    } catch (_) {}
  }

  Future<void> _run(
    ClipDBO clip,
    _Job job, {
    VoidCallback? onFailed,
    bool skipStage1 = false,
  }) async {
    final docs = await _docs();
    final fast = '$docs/${_fastPath(job.rel)}';
    final fin = '$docs/${job.rel}';
    final tmp = '$docs/${_tmpPath(job.rel)}';
    try {
      if (!skipStage1) {
        // Stage 1: the kept range, copied (no re-encode).
        ClipExport r1;
        try {
          r1 = await exporter.export(
            input: job.input,
            output: fast,
            startMs: job.startMs,
            endMs: job.endMs,
            height: job.height,
            passthrough: true,
            deleteInput: false,
          );
        } catch (_) {
          _pending.remove(clip.id);
          _thumbReady.remove(clip.id)?.complete();
          final wasDeleted = _cancelled.remove(clip.id);
          _mark(clip.id, false);
          await _quiet(() => File(job.input).delete());
          if (wasDeleted) {
            await _dropFilesAt(docs, job.rel);
          } else {
            await delete(clip.id);
            onFailed?.call();
          }
          return;
        }
        _pending.remove(clip.id);
        await _saveSized(clip, localPath: _fastPath(job.rel), r: r1);
        try {
          await exporter.thumbnail(
            input: fast,
            output: '$docs/${thumbRelativePath(job.rel)}',
            atMs: (r1.durationMs ~/ 2).clamp(0, 500),
          );
        } catch (_) {}
        _thumbReady.remove(clip.id)?.complete();
        await _quiet(() => File(job.input).delete());
      }
      if (_cancelled.remove(clip.id)) {
        await _dropFilesAt(docs, job.rel);
        return;
      }
      // Stage 2: compress the small file. Any failure keeps stage 1.
      try {
        final r2 = await exporter.export(
          input: fast,
          output: tmp,
          startMs: 0,
          endMs: 3600000,
          height: job.height,
          deleteInput: false,
        );
        if (_cancelled.remove(clip.id)) {
          await _dropFilesAt(docs, job.rel);
          return;
        }
        await File(tmp).rename(fin);
        await _saveSized(clip, localPath: job.rel, r: r2);
        await _quiet(() => File(fast).delete());
      } catch (_) {
        await _quiet(() => File(tmp).delete());
      }
    } finally {
      _pending.remove(clip.id);
      _mark(clip.id, false);
      _thumbReady.remove(clip.id)?.complete();
      await _quiet(() => File('$docs/${_jobPath(job.rel)}').delete());
    }
  }

  Future<void> _saveSized(
    ClipDBO clip, {
    required String localPath,
    required ClipExport r,
  }) async {
    if (_repo.clip(clip.id) == null) return;
    await _repo.saveClip(
      ClipDBO(
        id: clip.id,
        setId: clip.setId,
        workoutId: clip.workoutId,
        exerciseId: clip.exerciseId,
        localPath: localPath,
        durationMs: r.durationMs,
        bytes: r.bytes,
        height: clip.height,
        recordedAt: clip.recordedAt,
      ),
    );
  }

  static Future<void> _quiet(Future<Object?> Function() f) async {
    try {
      await f();
    } catch (_) {}
  }

  /// Finishes the saves a killed app left behind (call at launch).
  Future<void> resumeJobs() async {
    final docs = await _docs();
    final dir = Directory('$docs/clips');
    if (!await dir.exists()) return;
    final jobs = <File>[];
    await for (final e in dir.list(recursive: true)) {
      if (e is File && e.path.endsWith('.job.json')) jobs.add(e);
    }
    for (final f in jobs) {
      _Job? job;
      try {
        job = _Job.fromJson(
          jsonDecode(await f.readAsString()) as Map<String, dynamic>,
        );
      } catch (_) {}
      if (job == null) {
        await _quiet(() => f.delete());
        continue;
      }
      if (_busy.contains(job.clipId)) continue;
      final clip = _repo.clip(job.clipId);
      final finalFile = File('$docs/${job.rel}');
      final fastFile = File('$docs/${_fastPath(job.rel)}');
      if (clip == null || await finalFile.exists()) {
        // Gone, or stage 2 had finished: only the job file is left.
        await _quiet(() => f.delete());
        if (clip == null) await _dropFilesAt(docs, job.rel);
        continue;
      }
      if (await fastFile.exists()) {
        _mark(clip.id, true);
        unawaited(_run(clip, job, skipStage1: true));
      } else if (await File(job.input).exists()) {
        _pending.add(clip.id);
        _mark(clip.id, true);
        _thumbReady[clip.id] = Completer<void>();
        unawaited(_run(clip, job));
      } else {
        await delete(clip.id);
        await _quiet(() => f.delete());
      }
    }
  }

  Future<void> _dropFilesAt(String docs, String rel) async {
    for (final p in [
      rel,
      _fastPath(rel),
      _tmpPath(rel),
      _jobPath(rel),
      thumbRelativePath(rel),
    ]) {
      await _quiet(() => File('$docs/$p').delete());
    }
  }

  /// Deletes the files, the record and the set's link to it. Never the set.
  Future<void> delete(String clipId) async {
    final c = _repo.clip(clipId);
    if (c == null) return;
    if (_busy.contains(clipId)) {
      _cancelled.add(clipId);
    } else {
      await _dropFilesAt(await _docs(), relativePath(c.workoutId, c.setId));
    }
    await _repo.deleteClip(clipId);
    await _unlink(c);
  }

  Future<void> _unlink(ClipDBO c) async {
    final active = locator.isRegistered<ActiveWorkoutCubit>()
        ? locator<ActiveWorkoutCubit>()
        : null;
    final w = active?.state.workout;
    if (active != null && w != null && w.id == c.workoutId) {
      for (final e in w.exercises) {
        for (final s in e.sets) {
          if (s.id == c.setId) await active.attachClip(e.id, s.id, null);
        }
      }
      return;
    }
    final stored = _repo.workoutById(c.workoutId);
    if (stored == null) return;
    final cleared = stored.copyWith(
      exercises: [
        for (final e in stored.exercises)
          e.copyWith(
            sets: [
              for (final s in e.sets)
                s.id == c.setId ? s.copyWith(clearClip: true) : s,
            ],
          ),
      ],
    );
    await _repo.saveWorkout(cleared);
  }

  /// Deletes clips older than [days] days (null = never). Returns how many.
  Future<int> cleanup(int? days) async {
    final ids = ClipMath.expired(_repo.clips(), _now(), days);
    for (final id in ids) {
      await delete(id);
    }
    return ids.length;
  }

  /// Count and bytes of the stored clips.
  ({int count, int bytes}) stats() {
    final all = _repo.clips();
    return (count: all.length, bytes: all.fold(0, (a, c) => a + c.bytes));
  }
}

/// An unfinished save, kept on disk so a killed app can finish it.
class _Job {
  final String clipId;
  final String input;
  final int startMs;
  final int endMs;
  final int height;
  final String rel;

  const _Job({
    required this.clipId,
    required this.input,
    required this.startMs,
    required this.endMs,
    required this.height,
    required this.rel,
  });

  Map<String, Object?> toJson() => {
    'clipId': clipId,
    'input': input,
    'startMs': startMs,
    'endMs': endMs,
    'height': height,
    'rel': rel,
  };

  factory _Job.fromJson(Map<String, dynamic> j) => _Job(
    clipId: j['clipId'] as String,
    input: j['input'] as String,
    startMs: (j['startMs'] as num).toInt(),
    endMs: (j['endMs'] as num).toInt(),
    height: (j['height'] as num).toInt(),
    rel: j['rel'] as String,
  );
}
