import 'dart:io';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/clips/data/clip_service.dart';
import 'package:opennutritracker/features/clips/domain/clip_math.dart';
import 'package:opennutritracker/features/clips/presentation/clip_routes.dart';
import 'package:opennutritracker/features/train/presentation/bloc/active_workout_cubit.dart';
import 'package:video_player/video_player.dart';

/// Kilo: TrimClip. Shows the recording, proposes the part with the reps,
/// lets the ends be dragged, then saves it small (480p or 720p, no sound)
/// and attaches it to the set.
class TrimClipScreen extends StatefulWidget {
  final ClipTarget target;
  final String path;

  const TrimClipScreen({super.key, required this.target, required this.path});

  @override
  State<TrimClipScreen> createState() => _TrimClipScreenState();
}

class _TrimClipScreenState extends State<TrimClipScreen> {
  final ClipService _service = ClipService.fromLocator();
  VideoPlayerController? _video;
  int _total = 0;
  TrimRange _range = const TrimRange(0, 0);
  bool _proposed = false;
  bool _touched = false;
  bool _failed = false;
  bool _saving = false;
  bool _saved = false;
  String _quality = 'p480';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final config = await locator<GetConfigUsecase>().getConfig();
      _quality = config.clipQuality;
    } catch (_) {}
    final v = VideoPlayerController.file(
      File(widget.path),
      // Silent clips: never stop his music (mix with other audio).
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    try {
      await v.initialize();
      await v.setVolume(0);
      await v.setLooping(false);
    } catch (_) {
      await v.dispose();
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (!mounted) {
      await v.dispose();
      return;
    }
    _total = v.value.duration.inMilliseconds;
    _video = v;
    setState(() => _range = TrimRange(0, _total));
    v.addListener(_loop);
    await v.play();
    final p = await _service.exporter.analyze(widget.path);
    if (!mounted || _touched) return;
    final r = ClipMath.proposal(p, _total);
    setState(() {
      _range = r;
      _proposed = ClipMath.isTrimmed(r, _total);
    });
    _video?.seekTo(Duration(milliseconds: r.startMs));
  }

  /// True while a handle is held: playback pauses on the frame under it.
  bool _dragging = false;

  /// Loops the kept range.
  void _loop() {
    final v = _video;
    if (v == null || !v.value.isInitialized || _saving || _dragging) return;
    final pos = v.value.position.inMilliseconds;
    if (pos >= _range.endMs || (!v.value.isPlaying && pos >= _total - 50)) {
      v.seekTo(Duration(milliseconds: _range.startMs));
      v.play();
    }
  }

  @override
  void dispose() {
    _video?.removeListener(_loop);
    _video?.dispose();
    if (!_saved) {
      File(widget.path).delete().catchError((_) => File(widget.path));
    }
    super.dispose();
  }

  /// Holding a handle pauses the loop so the frame under the handle stays
  /// on screen (the start frame for the left, the end frame for the right).
  void _dragStart() {
    _dragging = true;
    _video?.pause();
  }

  /// Letting go plays the kept range again from its start.
  void _dragEnd() {
    if (!_dragging) return;
    _dragging = false;
    final v = _video;
    if (v == null || _saving) return;
    v.seekTo(Duration(milliseconds: _range.startMs));
    v.play();
  }

  void _drag(bool start, double dx, double width) {
    if (_total <= 0) return;
    final delta = (dx / width * _total).round();
    final r = start
        ? TrimRange(_range.startMs + delta, _range.endMs)
        : TrimRange(_range.startMs, _range.endMs + delta);
    final c = start
        ? TrimRange(
            r.startMs.clamp(0, _range.endMs - ClipMath.minKeepMs),
            _range.endMs,
          )
        : TrimRange(
            _range.startMs,
            r.endMs.clamp(_range.startMs + ClipMath.minKeepMs, _total),
          );
    final next = _total <= ClipMath.minKeepMs ? TrimRange(0, _total) : c;
    setState(() {
      _range = next;
      _touched = true;
    });
    // The end handle shows the last kept frame (a hair before the end, so
    // the seek lands on a frame inside the clip).
    _video?.seekTo(
      Duration(
        milliseconds: start
            ? next.startMs
            : (next.endMs - 30).clamp(next.startMs, _total),
      ),
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    final nav = Navigator.of(context, rootNavigator: true).context;
    final t = widget.target;
    setState(() => _saving = true);
    _video?.pause();
    try {
      // Optimistic: the clip is recorded and attached to the set at once;
      // the trim and compression run in the background. If they fail the
      // clip is taken off the set again with a toast.
      final clip = await _service.saveInBackground(
        target: t,
        input: widget.path,
        range: _range,
        quality: _quality,
        onFailed: () {
          if (nav.mounted) {
            showKToast(nav, 'The clip for ${t.title} was not saved.');
          }
        },
      );
      // The file now belongs to the background export.
      _saved = true;
      await locator<ActiveWorkoutCubit>().attachClip(
        t.workoutExerciseId,
        t.setId,
        clip.id,
      );
      if (!mounted) return;
      ClipRoutes.done(context);
      if (nav.mounted) showKToast(nav, 'Clip saved');
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showKToast(context, 'The clip was not saved. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final kept = _range.lengthMs;
    final size = ClipMath.formatSize(ClipMath.estimateBytes(kept, _quality));
    final ready = _video != null;
    return KPage(
      topBar: const KTopBar(),
      actionBar: KActionBar(
        children: [
          Row(
            children: [
              Expanded(
                child: KButton.neutral(
                  'Record again',
                  block: true,
                  semanticsId: 'trim-record-again',
                  onPressed: _saving
                      ? null
                      : () =>
                            ClipRoutes.recordReplacing(context, widget.target),
                ),
              ),
              const SizedBox(width: KSpace.s3),
              Expanded(
                child: KButton(
                  _saving ? 'Saving clip' : 'Save clip',
                  block: true,
                  semanticsId: 'trim-save',
                  onPressed: ready && !_saving ? _save : null,
                ),
              ),
            ],
          ),
        ],
      ),
      children: [
        KScreenTitle('Trim clip', label: widget.target.title),
        if (_failed)
          const KBanner(
            'This video could not be opened. Record again or choose another.',
            over: true,
          )
        else ...[
          _Preview(controller: _video),
          _TrimBar(
            total: _total,
            range: _range,
            enabled: ready && !_saving,
            onDrag: _drag,
            onDragStart: _dragStart,
            onDragEnd: _dragEnd,
          ),
          if (_proposed)
            const KBanner(
              'Trimmed to the reps automatically. Drag the ends to adjust.',
              icon: KIcons.scissors,
            ),
          Column(
            children: [
              KRow(
                title: 'Length',
                trailing: Text(
                  ClipMath.clock(kept),
                  style: KType.numSm.copyWith(color: k.ink),
                ),
              ),
              KRow(
                title: 'Saved as',
                trailing: Text(
                  '${ClipMath.label(_quality)}, about $size',
                  style: KType.numSm.copyWith(color: k.ink),
                ),
              ),
              if (widget.target.detail != null)
                KRow(
                  title: 'Attached to',
                  sub:
                      '${widget.target.detail}. Find it in the exercise '
                      'history.',
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Preview extends StatelessWidget {
  final VideoPlayerController? controller;

  const _Preview({required this.controller});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final c = controller;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 340, maxWidth: 260),
        child: AspectRatio(
          aspectRatio: c == null ? 9 / 16 : c.value.aspectRatio,
          child: Container(
            decoration: BoxDecoration(
              color: k.bgSunken,
              borderRadius: BorderRadius.circular(KRadius.lg),
            ),
            clipBehavior: Clip.antiAlias,
            child: c == null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: k.ink2,
                          ),
                        ),
                        const SizedBox(height: KSpace.s2),
                        Text(
                          'Loading clip',
                          style: KType.body.copyWith(color: k.ink2),
                        ),
                      ],
                    ),
                  )
                : Semantics(label: 'Clip preview', child: VideoPlayer(c)),
          ),
        ),
      ),
    );
  }
}

/// The whole clip in `track`, the kept part in `accent` with drag handles
/// (44 pt targets on each end).
class _TrimBar extends StatelessWidget {
  final int total;
  final TrimRange range;
  final bool enabled;
  final void Function(bool start, double dx, double width) onDrag;
  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;

  const _TrimBar({
    required this.total,
    required this.range,
    required this.enabled,
    required this.onDrag,
    required this.onDragStart,
    required this.onDragEnd,
  });

  static const double _h = 56;

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final l = total <= 0 ? 0.0 : range.startMs / total * w;
        final r = total <= 0 ? w : range.endMs / total * w;
        Widget handle(bool start) {
          return Positioned(
            left: start ? l - KSize.tapMin / 2 : null,
            right: start ? null : w - r - KSize.tapMin / 2,
            top: 0,
            bottom: 0,
            width: KSize.tapMin,
            child: Semantics(
              identifier: start ? 'trim-start' : 'trim-end',
              label: start ? 'Trim start' : 'Trim end',
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: enabled ? (_) => onDragStart() : null,
                onHorizontalDragUpdate: enabled
                    ? (d) => onDrag(start, d.delta.dx, w)
                    : null,
                onHorizontalDragEnd: enabled ? (_) => onDragEnd() : null,
                onHorizontalDragCancel: enabled ? onDragEnd : null,
                child: Center(
                  child: Container(
                    width: 6,
                    height: 28,
                    decoration: BoxDecoration(
                      color: k.accent,
                      borderRadius: BorderRadius.circular(KRadius.full),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return Column(
          children: [
            SizedBox(
              height: _h,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: k.track,
                        borderRadius: BorderRadius.circular(KRadius.sm),
                      ),
                    ),
                  ),
                  Positioned(
                    left: l,
                    width: (r - l).clamp(0, w),
                    top: 0,
                    bottom: 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: k.accentSoft,
                        border: Border.all(color: k.accent, width: 3),
                        borderRadius: BorderRadius.circular(KRadius.sm),
                      ),
                    ),
                  ),
                  handle(true),
                  handle(false),
                ],
              ),
            ),
            const SizedBox(height: KSpace.s2),
            // The times sit under their handles.
            SizedBox(
              height: 16,
              child: Stack(
                children: [
                  Positioned(
                    left: (l - 4).clamp(0, (w - 40).clamp(0, w)).toDouble(),
                    child: Text(
                      ClipMath.clock(range.startMs),
                      style: KType.numXs.copyWith(color: k.ink2),
                    ),
                  ),
                  Positioned(
                    right: (w - r - 4)
                        .clamp(0, (w - 40).clamp(0, w))
                        .toDouble(),
                    child: Text(
                      ClipMath.clock(range.endMs),
                      style: KType.numXs.copyWith(color: k.ink2),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
