import 'dart:io';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/clips/data/clip_service.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';

/// Rebuilds [builder] with true while the clip is loading or being saved
/// (the copy and the compression run in the background).
class ClipBusy extends StatelessWidget {
  final String? clipId;
  final Widget Function(bool busy) builder;

  const ClipBusy({super.key, required this.clipId, required this.builder});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<String>>(
      valueListenable: ClipService.busyIds,
      builder: (_, ids, _) => builder(clipId != null && ids.contains(clipId)),
    );
  }
}

/// A frame of a stored clip, for the tile of its set. Draws nothing until
/// the frame is ready (or when there is none), so the tile keeps its play
/// mark on a dark ground.
class ClipThumb extends StatefulWidget {
  final String clipId;

  const ClipThumb(this.clipId, {super.key});

  @override
  State<ClipThumb> createState() => _ClipThumbState();
}

class _ClipThumbState extends State<ClipThumb> {
  static final Map<String, File> _cache = {};

  File? _file;

  @override
  void initState() {
    super.initState();
    _file = _cache[widget.clipId];
    if (_file == null) _load();
  }

  @override
  void didUpdateWidget(ClipThumb old) {
    super.didUpdateWidget(old);
    if (old.clipId != widget.clipId) {
      _file = _cache[widget.clipId];
      if (_file == null) _load();
    }
  }

  Future<void> _load() async {
    final id = widget.clipId;
    final clip = locator<TrainRepository>().clip(id);
    if (clip == null) return;
    File? f;
    try {
      f = await ClipService.fromLocator().ensureThumbnail(clip);
    } catch (_) {}
    if (f == null) return;
    _cache[id] = f;
    if (mounted && widget.clipId == id) setState(() => _file = f);
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    if (f == null) return const SizedBox.shrink();
    return Image.file(
      f,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }
}
