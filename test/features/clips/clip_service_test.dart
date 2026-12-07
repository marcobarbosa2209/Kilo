import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/hive_db_provider.dart';
import 'package:opennutritracker/features/clips/data/clip_exporter.dart';
import 'package:opennutritracker/features/clips/data/clip_service.dart';
import 'package:opennutritracker/features/clips/domain/clip_math.dart';
import 'package:opennutritracker/features/train/data/train_dbo.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';

class _Repo extends TrainRepository {
  final Map<String, ClipDBO> clipStore = {};

  _Repo() : super(HiveDBProvider());

  @override
  ClipDBO? clip(String id) => clipStore[id];

  @override
  List<ClipDBO> clips() => clipStore.values.toList();

  @override
  Future<void> saveClip(ClipDBO c) async => clipStore[c.id] = c;

  @override
  Future<void> deleteClip(String id) async => clipStore.remove(id);

  @override
  Workout? workoutById(String id) => null;
}

/// Writes real files so the service's renames and deletes are exercised.
class _FileExporter implements ClipExporter {
  final calls = <Map<String, Object?>>[];
  bool failStage1 = false;
  bool failStage2 = false;

  @override
  Future<ClipExport> export({
    required String input,
    required String output,
    required int startMs,
    required int endMs,
    required int height,
    bool passthrough = false,
    bool deleteInput = true,
  }) async {
    calls.add({
      'input': input,
      'output': output,
      'passthrough': passthrough,
      'deleteInput': deleteInput,
      'startMs': startMs,
      'endMs': endMs,
    });
    if (passthrough && failStage1) throw const ClipExportException('boom');
    if (!passthrough && failStage2) throw const ClipExportException('boom');
    File(output)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(passthrough ? 'big' : 'small');
    if (deleteInput) File(input).deleteSync();
    return ClipExport(
      durationMs: passthrough ? 8000 : 8000,
      bytes: passthrough ? 3 : 5,
    );
  }

  @override
  Future<TrimRange?> analyze(String input) async => null;

  @override
  Future<bool> thumbnail({
    required String input,
    required String output,
    required int atMs,
  }) async {
    File(output)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('jpg');
    return true;
  }
}

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue, reason: 'timed out');
}

void main() {
  late Directory docs;
  late _Repo repo;
  late _FileExporter exporter;
  late ClipService service;
  late String input;

  const target = ClipTarget(
    workoutId: 'w1',
    workoutExerciseId: 'we1',
    setId: 's1',
    exerciseId: 'ex1',
    title: 'Squat, set 1',
  );
  const range = TrimRange(40000, 48000);

  setUp(() {
    docs = Directory.systemTemp.createTempSync('kilo_clips_');
    input = '${docs.path}/picked.mov';
    File(input).writeAsStringSync('source');
    repo = _Repo();
    exporter = _FileExporter();
    service = ClipService(
      repo: repo,
      exporter: exporter,
      documentsPath: () async => docs.path,
    );
  });

  tearDown(() => docs.deleteSync(recursive: true));

  String p(String rel) => '${docs.path}/$rel';

  test('saves instantly, then copies the range and compresses it', () async {
    final clip = await service.saveInBackground(
      target: target,
      input: input,
      range: range,
      quality: 'p480',
    );
    // The record exists before any export has finished.
    expect(repo.clip('s1'), isNotNull);
    expect(clip.durationMs, 8000);

    await _until(() => File(p('clips/w1/s1.mp4')).existsSync());
    await _until(() => !File(p('clips/w1/s1.job.json')).existsSync());

    expect(exporter.calls.length, 2);
    expect(exporter.calls[0]['passthrough'], isTrue);
    expect(exporter.calls[0]['deleteInput'], isFalse);
    expect(exporter.calls[0]['output'], p('clips/w1/s1.mov'));
    expect(exporter.calls[0]['startMs'], 40000);
    expect(exporter.calls[1]['passthrough'], isFalse);
    expect(exporter.calls[1]['input'], p('clips/w1/s1.mov'));
    expect(File(p('clips/w1/s1.mov')).existsSync(), isFalse);
    expect(File(input).existsSync(), isFalse);
    expect(File(p('clips/w1/s1.jpg')).existsSync(), isTrue);
    expect(repo.clip('s1')!.localPath, 'clips/w1/s1.mp4');
    expect(repo.clip('s1')!.bytes, 5);
    expect(ClipService.isPending('s1'), isFalse);
  });

  test('a failed compression keeps the copied clip', () async {
    exporter.failStage2 = true;
    var failed = false;
    await service.saveInBackground(
      target: target,
      input: input,
      range: range,
      quality: 'p480',
      onFailed: () => failed = true,
    );
    await _until(() => !File(p('clips/w1/s1.job.json')).existsSync());
    expect(failed, isFalse);
    expect(repo.clip('s1')!.localPath, 'clips/w1/s1.mov');
    expect(File(p('clips/w1/s1.mov')).existsSync(), isTrue);
    expect(File(p('clips/w1/s1.mp4')).existsSync(), isFalse);
  });

  test('a failed copy removes the clip and says so', () async {
    exporter.failStage1 = true;
    var failed = false;
    await service.saveInBackground(
      target: target,
      input: input,
      range: range,
      quality: 'p480',
      onFailed: () => failed = true,
    );
    await _until(() => failed);
    expect(repo.clip('s1'), isNull);
    expect(ClipService.isPending('s1'), isFalse);
  });

  test('a save left half done is finished at the next launch', () async {
    // Stage 1 was done when the app was killed: the .mov and the job exist.
    File(p('clips/w2/s2.mov'))
      ..createSync(recursive: true)
      ..writeAsStringSync('big');
    File(p('clips/w2/s2.job.json')).writeAsStringSync(
      jsonEncode({
        'clipId': 's2',
        'input': '${docs.path}/gone.mov',
        'startMs': 0,
        'endMs': 8000,
        'height': 480,
        'rel': 'clips/w2/s2.mp4',
      }),
    );
    repo.clipStore['s2'] = ClipDBO(
      id: 's2',
      setId: 's2',
      workoutId: 'w2',
      exerciseId: 'ex1',
      localPath: 'clips/w2/s2.mov',
      durationMs: 8000,
      bytes: 3,
      height: 480,
      recordedAt: DateTime(2026, 12, 4),
    );
    await service.resumeJobs();
    await _until(() => File(p('clips/w2/s2.mp4')).existsSync());
    await _until(() => !File(p('clips/w2/s2.job.json')).existsSync());
    expect(repo.clip('s2')!.localPath, 'clips/w2/s2.mp4');
    expect(File(p('clips/w2/s2.mov')).existsSync(), isFalse);
  });
}
