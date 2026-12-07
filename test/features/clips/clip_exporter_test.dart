import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/clips/data/clip_exporter.dart';
import 'package:opennutritracker/features/clips/domain/clip_math.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('kilo/clips');
  final calls = <MethodCall>[];

  void mock(Future<Object?> Function(MethodCall) h) {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (c) {
          calls.add(c);
          return h(c);
        });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('export sends the arguments and parses the result', () async {
    mock((_) async => {'durationMs': 14000, 'bytes': 1600000});
    final r = await ChannelClipExporter().export(
      input: '/tmp/a.mov',
      output: '/docs/clips/w/s.mp4',
      startMs: 3000,
      endMs: 17000,
      height: 480,
    );
    expect(r.durationMs, 14000);
    expect(r.bytes, 1600000);
    expect(calls.single.method, 'export');
    expect(calls.single.arguments, {
      'input': '/tmp/a.mov',
      'output': '/docs/clips/w/s.mp4',
      'startMs': 3000,
      'endMs': 17000,
      'height': 480,
    });
  });

  test(
    'thumbnail sends the arguments and reports success or failure',
    () async {
      mock((_) async => true);
      final ok = await ChannelClipExporter().thumbnail(
        input: '/docs/clips/w/s.mp4',
        output: '/docs/clips/w/s.jpg',
        atMs: 400,
      );
      expect(ok, isTrue);
      expect(calls.single.method, 'thumbnail');
      expect(calls.single.arguments, {
        'input': '/docs/clips/w/s.mp4',
        'output': '/docs/clips/w/s.jpg',
        'atMs': 400,
      });
      mock((_) async => throw PlatformException(code: 'thumbnail'));
      expect(
        await ChannelClipExporter().thumbnail(input: 'a', output: 'b', atMs: 0),
        isFalse,
      );
    },
  );

  test('export failure becomes a ClipExportException', () async {
    mock((_) async => throw PlatformException(code: 'export', message: 'boom'));
    expect(
      ChannelClipExporter().export(
        input: 'a',
        output: 'b',
        startMs: 0,
        endMs: 1000,
        height: 480,
      ),
      throwsA(isA<ClipExportException>()),
    );
  });

  test('analyze returns the proposed range, or null on failure', () async {
    mock((_) async => {'startMs': 2000, 'endMs': 9000});
    expect(
      await ChannelClipExporter().analyze('/tmp/a.mov'),
      const TrimRange(2000, 9000),
    );
    mock((_) async => throw PlatformException(code: 'x'));
    expect(await ChannelClipExporter().analyze('/tmp/a.mov'), isNull);
  });

  test('the fake records calls', () async {
    final f = FakeClipExporter(proposal: const TrimRange(1000, 5000));
    expect(await f.analyze('x'), const TrimRange(1000, 5000));
    await f.export(
      input: 'i',
      output: 'o',
      startMs: 0,
      endMs: 2000,
      height: 720,
    );
    expect(f.calls.single['height'], 720);
  });
}
