import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/features/progress/data/progress_photo_dbo.dart';
import 'package:opennutritracker/features/progress/data/progress_photo_repository.dart';
import 'package:opennutritracker/features/progress/presentation/progress_ui.dart';

/// Kilo: progress photos. Compare two dates side by side, browse them all.
class PhotosScreen extends StatefulWidget {
  const PhotosScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => const PhotosScreen()));

  @override
  State<PhotosScreen> createState() => _PhotosScreenState();
}

class _PhotosScreenState extends State<PhotosScreen> {
  final _repo = locator<ProgressPhotoRepository>();
  StreamSubscription<void>? _sub;
  List<ProgressPhotoDBO>? _photos;
  bool _error = false;
  bool _adding = false;
  int _reveal = 0;
  String? _leftId;
  String? _rightId;

  @override
  void initState() {
    super.initState();
    _sub = _repo.changes.listen((_) => _load());
    _init();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    await LocalPhoto.warmUp();
    _load();
  }

  void _load() {
    try {
      final list = _repo.photos();
      if (!mounted) return;
      setState(() {
        _photos = list;
        _error = false;
        _fixCompare(list);
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  /// Keeps the compare slots on photos that still exist: oldest on the left,
  /// newest on the right until the user picks others.
  void _fixCompare(List<ProgressPhotoDBO> list) {
    bool has(String? id) => id != null && list.any((p) => p.id == id);
    if (list.isEmpty) {
      _leftId = _rightId = null;
      return;
    }
    if (!has(_rightId)) _rightId = list.first.id;
    if (!has(_leftId)) {
      _leftId = list.length > 1 ? list.last.id : null;
    }
  }

  void _retry() {
    setState(() {
      _error = false;
      _photos = null;
      _reveal++;
    });
    _load();
  }

  ProgressPhotoDBO? _byId(String? id) {
    for (final p in _photos ?? const <ProgressPhotoDBO>[]) {
      if (p.id == id) return p;
    }
    return null;
  }

  Future<void> _add() async {
    if (_adding) return;
    String? path;
    try {
      path = await ProgressUi.pickPath(context);
    } catch (_) {
      if (mounted) {
        showKToast(context, 'The camera or library is not available');
      }
      return;
    }
    if (path == null || !mounted) return;
    setState(() => _adding = true);
    try {
      final photo = await ProgressUi.addPhoto(path, DateTime.now());
      if (!mounted) return;
      showKToast(
        context,
        'Photo added',
        actionLabel: 'Undo',
        onAction: () => _repo.delete(photo.id),
      );
    } catch (_) {
      if (mounted) {
        showKToast(
          context,
          'Photo not saved',
          actionLabel: 'Try again',
          onAction: _add,
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _confirmDelete(ProgressPhotoDBO p) async {
    final yes = await showKSheet<bool>(
      context: context,
      title: 'Delete photo?',
      subtitle: 'The photo from ${ProgressUi.day(p.takenOn)} is removed.',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KButton.danger(
            'Delete photo',
            block: true,
            semanticsId: 'photo-delete-confirm',
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
          const SizedBox(height: KSpace.s2),
          KButton.neutral(
            'Keep photo',
            block: true,
            semanticsId: 'photo-delete-cancel',
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    // Optimistic: the list updates from the repository stream at once.
    try {
      await _repo.delete(p.id);
    } catch (_) {
      if (mounted) showKToast(context, 'Photo not deleted');
      return;
    }
    if (!mounted) return;
    showKToast(
      context,
      'Photo deleted',
      actionLabel: 'Undo',
      onAction: () => _repo.restore(p.id),
    );
  }

  Future<void> _pickFor(bool left) async {
    final list = _photos ?? const <ProgressPhotoDBO>[];
    final picked = await showKSheet<String>(
      context: context,
      title: left ? 'First photo' : 'Second photo',
      scrollable: true,
      builder: (ctx) => KList(
        children: [
          for (final p in list)
            KRow(
              lead: SizedBox(
                width: KLayout.thumb,
                child: PhotoThumb(
                  localPath: p.localPath,
                  semanticsLabel: 'Photo from ${ProgressUi.day(p.takenOn)}',
                  radius: KRadius.xs,
                ),
              ),
              title: ProgressUi.day(p.takenOn),
              sub: p.weightKg == null ? null : KFormat.kg(p.weightKg!),
              semanticsId: 'photo-pick-${p.id}',
              onTap: () => Navigator.of(ctx).pop(p.id),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => left ? _leftId = picked : _rightId = picked);
  }

  void _view(ProgressPhotoDBO p) {
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => _PhotoViewer(photo: p)));
  }

  String _caption(ProgressPhotoDBO p) => p.weightKg == null
      ? ProgressUi.day(p.takenOn)
      : '${ProgressUi.day(p.takenOn)}, ${KFormat.kg(p.weightKg!)}';

  @override
  Widget build(BuildContext context) {
    final photos = _photos;
    final Widget body;
    if (_error) {
      body = KErrorState(
        title: 'Photos could not be loaded',
        text:
            'Your photos are on this phone and were not changed. Try again; '
            'if it keeps failing, restart Kilo.',
        onRetry: _retry,
      );
    } else if (photos != null && photos.isEmpty) {
      body = KCascade(
        key: ValueKey(_reveal),
        children: const [
          KEmptyState(
            title: 'No photos yet',
            text:
                'Add a photo to see how you change over time. Photos stay on '
                'this iPhone unless sync is on.',
          ),
        ],
      );
    } else if (photos != null) {
      body = KCascade(
        key: ValueKey(_reveal),
        gap: KLayout.section,
        children: [_compare(photos), _grid(photos)],
      );
    } else {
      body = const SizedBox.shrink();
    }
    return KPage(
      topBar: KTopBar(onBack: () => Navigator.of(context).pop()),
      actionBar: KActionBar(
        children: [
          KButton(
            'Add photo',
            icon: KIcons.camera,
            block: true,
            semanticsId: 'photos-add',
            onPressed: _adding ? null : _add,
          ),
        ],
      ),
      children: [
        const KScreenTitle('Photos'),
        KLoadSwitch(
          loading: photos == null && !_error,
          skeleton: const _PhotosSkeleton(),
          child: body,
        ),
      ],
    );
  }

  Widget _slot(ProgressPhotoDBO? p, bool left) {
    final k = context.k;
    final side = left ? 'First' : 'Second';
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PhotoThumb(
            localPath: p?.localPath,
            radius: KRadius.lg,
            placeholder: p == null ? 'Choose a photo' : 'Progress photo',
            semanticsLabel: p == null
                ? '$side photo: choose a date'
                : '$side photo, ${_caption(p)}. Choose another date',
            onTap: (_photos?.length ?? 0) < 2 && p != null
                ? null
                : () => _pickFor(left),
          ),
          const SizedBox(height: KSpace.s2),
          Text(
            p == null ? 'Pick a date' : _caption(p),
            style: KType.callout.copyWith(color: k.ink2),
          ),
        ],
      ),
    );
  }

  Widget _compare(List<ProgressPhotoDBO> photos) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const KSectionHead('Compare'),
        const SizedBox(height: KSpace.s4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _slot(_byId(_leftId), true),
            const SizedBox(width: KSpace.s3),
            _slot(_byId(_rightId), false),
          ],
        ),
      ],
    );
  }

  Widget _grid(List<ProgressPhotoDBO> photos) {
    final k = context.k;
    const cols = 3;
    final rows = <Widget>[];
    for (var i = 0; i < photos.length; i += cols) {
      final cells = <Widget>[];
      for (var c = 0; c < cols; c++) {
        if (c > 0) cells.add(const SizedBox(width: KSpace.s3));
        final idx = i + c;
        if (idx >= photos.length) {
          cells.add(const Expanded(child: SizedBox.shrink()));
          continue;
        }
        final p = photos[idx];
        cells.add(
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PhotoThumb(
                  localPath: p.localPath,
                  semanticsLabel: 'Photo from ${_caption(p)}',
                  onTap: () => _view(p),
                  onLongPress: () => _confirmDelete(p),
                ),
                const SizedBox(height: KSpace.s1),
                Text(
                  ProgressUi.day(p.takenOn),
                  style: KType.callout.copyWith(color: k.ink2),
                ),
              ],
            ),
          ),
        );
      }
      if (rows.isNotEmpty) rows.add(const SizedBox(height: KSpace.s4));
      rows.add(
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: cells),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const KSectionHead('All photos'),
        const SizedBox(height: KSpace.s4),
        ...rows,
      ],
    );
  }
}

class _PhotosSkeleton extends StatelessWidget {
  const _PhotosSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const KSkeleton.line(width: 90, height: 20),
        const SizedBox(height: KSpace.s4),
        const Row(
          children: [
            Expanded(child: KSkeleton(height: 200, radius: KRadius.lg)),
            SizedBox(width: KSpace.s3),
            Expanded(child: KSkeleton(height: 200, radius: KRadius.lg)),
          ],
        ),
        const SizedBox(height: KLayout.section),
        const KSkeleton.line(width: 110, height: 20),
        const SizedBox(height: KSpace.s4),
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: KSpace.s3),
              const Expanded(child: KSkeleton(height: 110, radius: KRadius.md)),
            ],
          ],
        ),
      ],
    );
  }
}

class _PhotoViewer extends StatelessWidget {
  final ProgressPhotoDBO photo;
  const _PhotoViewer({required this.photo});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final image = LocalPhoto.of(photo.localPath);
    final caption = photo.weightKg == null
        ? ProgressUi.day(photo.takenOn)
        : '${ProgressUi.day(photo.takenOn)}, ${KFormat.kg(photo.weightKg!)}';
    return Scaffold(
      backgroundColor: k.bg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: KLayout.margin),
              child: KTopBar(onBack: () => Navigator.of(context).pop()),
            ),
            Expanded(
              child: Semantics(
                label: 'Photo from $caption',
                image: true,
                child: InteractiveViewer(
                  child: Center(
                    child: image == null
                        ? Icon(KIcons.image, size: 24, color: k.ink2)
                        : Image(
                            image: image,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) =>
                                Icon(KIcons.image, size: 24, color: k.ink2),
                          ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(KLayout.margin),
              child: Text(
                caption,
                style: KType.callout.copyWith(color: k.ink2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
