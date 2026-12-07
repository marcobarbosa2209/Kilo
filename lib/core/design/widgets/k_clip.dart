import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/k_icons.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';
import 'package:opennutritracker/core/design/widgets/k_media.dart';
import 'package:opennutritracker/core/design/widgets/k_motion.dart';

/// The video clip of a set. Empty: a dashed outline with a camera. Recorded:
/// an ink tile with a play icon and the length ("0:14"). [large] is the
/// 72 x 96 tile of the workout summary.
class KClip extends StatelessWidget {
  /// Length of the recording; null when there is no clip.
  final int? seconds;
  final bool large;
  final VoidCallback? onTap;

  /// Screen reader label ("Record Barbell row, set 2").
  final String label;
  final String? semanticsId;

  /// A frame of the video, drawn under the play mark (see ClipThumb).
  final Widget? image;

  /// True while the clip is loading or being saved: a spinner replaces the
  /// play mark.
  final bool busy;

  const KClip({
    super.key,
    this.seconds,
    this.large = false,
    this.onTap,
    required this.label,
    this.semanticsId,
    this.image,
    this.busy = false,
  });

  static const double _w = 40;
  static const double _h = 44;
  static const double _wLarge = 72;
  static const double _hLarge = 96;

  /// 14 -> "0:14", 75 -> "1:15".
  static String format(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  bool get has => seconds != null;

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final w = large ? _wLarge : _w;
    final h = large ? _hLarge : _h;
    final Widget tile;
    if (has) {
      tile = Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: k.ink,
          borderRadius: BorderRadius.circular(KRadius.sm),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (image != null)
              Positioned.fill(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(KRadius.sm),
                  child: image,
                ),
              ),
            if (image != null)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(KRadius.sm),
                    color: k.ink.withValues(alpha: 0.28),
                  ),
                ),
              ),
            Align(
              alignment: large ? Alignment.center : Alignment.topCenter,
              child: Padding(
                padding: EdgeInsets.only(top: large ? 0 : 7),
                child: busy
                    ? SizedBox(
                        width: large ? 22 : 14,
                        height: large ? 22 : 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: k.bg,
                        ),
                      )
                    : Icon(KIconsFill.play, size: large ? 24 : 16, color: k.bg),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 6,
              child: Text(
                format(seconds!),
                textAlign: TextAlign.center,
                style: KType.numXs.copyWith(color: k.bg),
              ),
            ),
          ],
        ),
      );
    } else {
      tile = KDashedBox(
        child: SizedBox(
          width: w,
          height: h,
          child: Icon(KIcons.camera, size: 20, color: k.ink2),
        ),
      );
    }
    return Semantics(
      button: true,
      identifier: semanticsId,
      label: busy ? 'Saving clip' : label,
      excludeSemantics: true,
      child: onTap == null ? tile : KPressable(onTap: onTap, child: tile),
    );
  }
}
