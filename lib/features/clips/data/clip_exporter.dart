import 'package:flutter/services.dart';
import 'package:opennutritracker/features/clips/domain/clip_math.dart';

/// Result of an export.
class ClipExport {
  final int durationMs;
  final int bytes;

  const ClipExport({required this.durationMs, required this.bytes});
}

class ClipExportException implements Exception {
  final String message;

  const ClipExportException(this.message);

  @override
  String toString() => 'ClipExportException: $message';
}

/// Trims, compresses and analyses clips on the device (Swift, AVFoundation).
abstract class ClipExporter {
  /// Writes [startMs]..[endMs] of [input] to [output] as a muted mp4 at
  /// [height] (480 or 720), then deletes [input].
  ///
  /// [passthrough] copies the range without re-encoding (near instant, the
  /// file keeps the source's quality and size); [deleteInput] false leaves
  /// [input] in place.
  Future<ClipExport> export({
    required String input,
    required String output,
    required int startMs,
    required int endMs,
    required int height,
    bool passthrough = false,
    bool deleteInput = true,
  });

  /// Proposes the part of [input] with motion; null when there is no
  /// proposal (the whole clip is then kept).
  Future<TrimRange?> analyze(String input);

  /// Writes one frame of [input] at [atMs] to [output] (a small JPEG).
  /// False when it could not.
  Future<bool> thumbnail({
    required String input,
    required String output,
    required int atMs,
  });
}

/// The real exporter: method channel `kilo/clips`.
class ChannelClipExporter implements ClipExporter {
  final MethodChannel _channel;

  ChannelClipExporter([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel('kilo/clips');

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
    try {
      final r = await _channel.invokeMapMethod<String, Object?>('export', {
        'input': input,
        'output': output,
        'startMs': startMs,
        'endMs': endMs,
        'height': height,
        if (passthrough) 'passthrough': true,
        if (!deleteInput) 'deleteInput': false,
      });
      if (r == null) throw const ClipExportException('No result');
      return ClipExport(
        durationMs: (r['durationMs'] as num).toInt(),
        bytes: (r['bytes'] as num).toInt(),
      );
    } on PlatformException catch (e) {
      throw ClipExportException(e.message ?? e.code);
    } on MissingPluginException {
      throw const ClipExportException('Clip export is not available');
    }
  }

  @override
  Future<TrimRange?> analyze(String input) async {
    try {
      final r = await _channel.invokeMapMethod<String, Object?>('analyze', {
        'input': input,
      });
      if (r == null) return null;
      return TrimRange(
        (r['startMs'] as num).toInt(),
        (r['endMs'] as num).toInt(),
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<bool> thumbnail({
    required String input,
    required String output,
    required int atMs,
  }) async {
    try {
      final r = await _channel.invokeMethod<bool>('thumbnail', {
        'input': input,
        'output': output,
        'atMs': atMs,
      });
      return r ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

/// For tests: records calls and returns canned results.
class FakeClipExporter implements ClipExporter {
  final calls = <Map<String, Object?>>[];
  TrimRange? proposal;
  ClipExport result;
  Object? error;

  FakeClipExporter({
    this.proposal,
    this.result = const ClipExport(durationMs: 14000, bytes: 1600000),
    this.error,
  });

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
      'startMs': startMs,
      'endMs': endMs,
      'height': height,
      if (passthrough) 'passthrough': true,
      if (!deleteInput) 'deleteInput': false,
    });
    if (error != null) throw error!;
    return result;
  }

  @override
  Future<TrimRange?> analyze(String input) async => proposal;

  @override
  Future<bool> thumbnail({
    required String input,
    required String output,
    required int atMs,
  }) async {
    calls.add({'thumbnail': input, 'output': output, 'atMs': atMs});
    return false;
  }
}
