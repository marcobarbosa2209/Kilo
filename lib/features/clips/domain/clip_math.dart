import 'package:opennutritracker/features/train/data/train_dbo.dart';

/// A kept range of a clip, in milliseconds.
class TrimRange {
  final int startMs;
  final int endMs;

  const TrimRange(this.startMs, this.endMs);

  int get lengthMs => endMs - startMs;

  @override
  bool operator ==(Object other) =>
      other is TrimRange && other.startMs == startMs && other.endMs == endMs;

  @override
  int get hashCode => Object.hash(startMs, endMs);

  @override
  String toString() => 'TrimRange($startMs, $endMs)';
}

/// Pure maths of the clip flow: trim bounds, size estimate, cleanup.
abstract final class ClipMath {
  /// A kept range is never shorter than this.
  static const minKeepMs = 1000;

  /// Output video bitrate of each quality, bits per second (audio is dropped).
  static int bitrate(String quality) => quality == 'p720' ? 2300000 : 900000;

  static int height(String quality) => quality == 'p720' ? 720 : 480;

  static String label(String quality) => quality == 'p720' ? '720p' : '480p';

  /// About how many bytes [keptMs] of video takes at [quality].
  static int estimateBytes(int keptMs, String quality) =>
      (keptMs / 1000 * bitrate(quality) / 8).round();

  /// 1650000 -> "1.6 MB", 640000 -> "625 KB".
  static String formatSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      final mb = bytes / (1024 * 1024);
      return '${(mb * 10).floor() / 10} MB'.replaceAll('.0 MB', ' MB');
    }
    return '${(bytes / 1024).round()} KB';
  }

  /// 3000 -> "0:03", 75000 -> "1:15".
  static String clock(int ms) {
    final s = (ms / 1000).round();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  /// "0:03 - 0:17, 14 s".
  static String rangeText(TrimRange r) =>
      '${clock(r.startMs)} – ${clock(r.endMs)}, '
      '${(r.lengthMs / 1000).round()} s';

  /// Keeps [r] inside [0, totalMs] and at least [minKeepMs] long (or the
  /// whole clip when it is shorter than that).
  static TrimRange clamp(TrimRange r, int totalMs) {
    if (totalMs <= minKeepMs) return TrimRange(0, totalMs);
    var s = r.startMs.clamp(0, totalMs - minKeepMs);
    var e = r.endMs.clamp(s + minKeepMs, totalMs);
    if (e - s < minKeepMs) s = e - minKeepMs;
    return TrimRange(s, e);
  }

  /// The proposed range when it is valid, else the whole clip.
  static TrimRange proposal(TrimRange? proposed, int totalMs) {
    if (proposed == null || proposed.lengthMs < minKeepMs) {
      return TrimRange(0, totalMs);
    }
    return clamp(proposed, totalMs);
  }

  /// True when [r] is a real trim (not the whole clip).
  static bool isTrimmed(TrimRange r, int totalMs) =>
      r.startMs > 0 || r.endMs < totalMs;

  /// Ids of the clips recorded more than [days] days before [now]. A null
  /// or non-positive [days] means never delete.
  static List<String> expired(
    Iterable<ClipDBO> clips,
    DateTime now,
    int? days,
  ) {
    if (days == null || days <= 0) return const [];
    final cutoff = now.subtract(Duration(days: days));
    return [
      for (final c in clips)
        if (c.recordedAt.isBefore(cutoff)) c.id,
    ];
  }
}
