import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/features/progress/data/progress_photo_dbo.dart';
import 'package:opennutritracker/features/progress/data/progress_photo_repository.dart';

/// Shared bits of the Progress feature: date words and the photo actions.
abstract final class ProgressUi {
  static final _dayMonth = DateFormat('d MMM', 'en');
  static final _long = DateFormat('EEEE d MMM', 'en');

  /// "24 Nov".
  static String day(DateTime d) => _dayMonth.format(d);

  /// "Today" or "Wednesday 24 Nov".
  static String dayLong(DateTime d) {
    final now = DateTime.now();
    final same = d.year == now.year && d.month == now.month && d.day == now.day;
    return same ? 'Today' : _long.format(d);
  }

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// The weight logged on [day], if any.
  static Future<double?> weightOn(DateTime day) async {
    final all = await locator<GetWeightLogUsecase>().getAllEntries();
    WeightLogEntity? hit;
    for (final w in all) {
      if (sameDay(w.date, day)) hit = w;
    }
    return hit?.weightKg;
  }

  /// Asks where the photo comes from. Null when dismissed.
  static Future<ImageSource?> askSource(BuildContext context) {
    return showKSheet<ImageSource>(
      context: context,
      title: 'Add photo',
      builder: (ctx) => KList(
        children: [
          KRow(
            lead: const KLeadIcon(KIcons.camera),
            title: 'Take photo',
            chevron: true,
            semanticsId: 'photo-source-camera',
            onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
          ),
          KRow(
            lead: const KLeadIcon(KIcons.image),
            title: 'Choose from library',
            chevron: true,
            semanticsId: 'photo-source-library',
            onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
          ),
        ],
      ),
    );
  }

  /// Picks an image path (camera or library); null when cancelled. Throws
  /// when the source is unavailable.
  static Future<String?> pickPath(BuildContext context) async {
    final source = await askSource(context);
    if (source == null) return null;
    final file = await ImagePicker().pickImage(source: source);
    return file?.path;
  }

  /// Compresses [sourcePath] and saves it as the photo of [day], with the
  /// weight of that day (or [weightKg]) as its caption.
  static Future<ProgressPhotoDBO> addPhoto(
    String sourcePath,
    DateTime day, {
    double? weightKg,
  }) async {
    final id = IdGenerator.getUniqueID();
    final slug = await LocalPhoto.import('progress_$id', sourcePath);
    final photo = ProgressPhotoDBO(
      id: id,
      takenOn: dateOnly(day),
      localPath: slug,
      weightKg: weightKg ?? await weightOn(day),
      updatedAt: DateTime.now(),
    );
    await locator<ProgressPhotoRepository>().save(photo);
    return photo;
  }
}

/// One progress photo at 3:4, or its placeholder when it cannot be shown.
class PhotoThumb extends StatelessWidget {
  final String? localPath;
  final double radius;
  final String semanticsLabel;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String placeholder;
  final bool selected;

  const PhotoThumb({
    super.key,
    required this.localPath,
    required this.semanticsLabel,
    this.radius = KRadius.md,
    this.onTap,
    this.onLongPress,
    this.placeholder = 'Photo',
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final image = LocalPhoto.of(localPath);
    final fallback = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(KIcons.image, size: 24, color: k.ink2),
        const SizedBox(height: KSpace.s1),
        Text(placeholder, style: KType.caption.copyWith(color: k.ink2)),
      ],
    );
    return Semantics(
      button: onTap != null,
      label: semanticsLabel,
      excludeSemantics: true,
      onLongPressHint: onLongPress == null ? null : 'Delete photo',
      child: KPressable(
        onTap: onTap,
        onLongPress: onLongPress,
        child: AspectRatio(
          aspectRatio: 3 / 4,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: k.bgSunken,
              borderRadius: BorderRadius.circular(radius),
              border: selected ? Border.all(color: k.ink, width: 2) : null,
            ),
            child: image == null
                ? fallback
                : Image(
                    image: image,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => fallback,
                  ),
          ),
        ),
      ),
    );
  }
}
