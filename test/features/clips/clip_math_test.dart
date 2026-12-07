import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/clips/domain/clip_math.dart';
import 'package:opennutritracker/features/train/data/train_dbo.dart';

ClipDBO _clip(String id, DateTime at) => ClipDBO(
  id: id,
  setId: id,
  workoutId: 'w',
  exerciseId: 'e',
  localPath: 'clips/w/$id.mp4',
  durationMs: 10000,
  bytes: 1000,
  height: 480,
  recordedAt: at,
);

void main() {
  group('size estimate', () {
    test('480p is about 1.6 MB for 14 s', () {
      final b = ClipMath.estimateBytes(14000, 'p480');
      expect(ClipMath.formatSize(b), '1.5 MB');
      expect(b, closeTo(1.6e6, 0.1e6));
    });
    test('720p is bigger', () {
      expect(
        ClipMath.estimateBytes(14000, 'p720'),
        greaterThan(ClipMath.estimateBytes(14000, 'p480')),
      );
      expect(ClipMath.height('p720'), 720);
      expect(ClipMath.label('p480'), '480p');
    });
    test('formats small sizes in KB', () {
      expect(ClipMath.formatSize(640000), '625 KB');
      expect(ClipMath.formatSize(2 * 1024 * 1024), '2 MB');
    });
  });

  group('trim', () {
    test('range text', () {
      expect(
        ClipMath.rangeText(const TrimRange(3000, 17000)),
        '0:03 – 0:17, 14 s',
      );
    });
    test('clamp keeps the range inside and at least one second', () {
      expect(
        ClipMath.clamp(const TrimRange(-500, 99999), 10000),
        const TrimRange(0, 10000),
      );
      expect(
        ClipMath.clamp(const TrimRange(9500, 9600), 10000),
        const TrimRange(9000, 10000),
      );
      expect(
        ClipMath.clamp(const TrimRange(0, 500), 800),
        const TrimRange(0, 800),
      );
    });
    test('proposal falls back to the whole clip', () {
      expect(ClipMath.proposal(null, 12000), const TrimRange(0, 12000));
      expect(
        ClipMath.proposal(const TrimRange(1000, 1200), 12000),
        const TrimRange(0, 12000),
      );
      expect(
        ClipMath.proposal(const TrimRange(3000, 9000), 12000),
        const TrimRange(3000, 9000),
      );
      expect(ClipMath.isTrimmed(const TrimRange(0, 12000), 12000), isFalse);
      expect(ClipMath.isTrimmed(const TrimRange(0, 9000), 12000), isTrue);
    });
  });

  group('cleanup selection', () {
    final now = DateTime(2026, 11, 27);
    final clips = [
      _clip('old', now.subtract(const Duration(days: 100))),
      _clip('edge', now.subtract(const Duration(days: 29))),
      _clip('mid', now.subtract(const Duration(days: 45))),
      _clip('new', now.subtract(const Duration(days: 2))),
    ];
    test('30 days', () {
      expect(ClipMath.expired(clips, now, 30), ['old', 'mid']);
    });
    test('90 days', () {
      expect(ClipMath.expired(clips, now, 90), ['old']);
    });
    test('never', () {
      expect(ClipMath.expired(clips, now, null), isEmpty);
    });
  });
}
