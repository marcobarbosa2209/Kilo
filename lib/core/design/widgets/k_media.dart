import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/k_format.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';
import 'package:opennutritracker/core/design/widgets/k_button.dart';
import 'package:opennutritracker/core/design/widgets/k_display.dart';
import 'package:opennutritracker/core/design/k_icons.dart';

/// Food photo in a row (36 px, same as a row's icon tile). With no image it
/// shows the fork-and-knife tile; [placeholderIcon] swaps it (a bookmark for
/// a saved meal).
class KFoodThumb extends StatelessWidget {
  final ImageProvider? image;
  final IconData placeholderIcon;
  final double size;

  const KFoodThumb({
    super.key,
    this.image,
    this.placeholderIcon = KIcons.forkKnife,
    this.size = KLayout.thumbSm,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: k.bgSunken,
        borderRadius: BorderRadius.circular(KRadius.sm),
      ),
      child: image == null
          ? Icon(placeholderIcon, size: 20, color: k.ink2)
          : Image(
              image: image!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  Icon(placeholderIcon, size: 20, color: k.ink2),
            ),
    );
  }
}

/// Photo tile beside a food's or recipe's number (88 px). Tapping it opens
/// the photo sheet. With no image it is the dashed "Add photo" tile.
class KPhoto extends StatelessWidget {
  final ImageProvider? image;
  final VoidCallback? onTap;
  final String semanticsLabel;
  final bool large;
  final String addLabel;

  const KPhoto({
    super.key,
    this.image,
    this.onTap,
    required this.semanticsLabel,
    this.large = false,
    this.addLabel = 'Add photo',
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final empty = image == null;
    final radius = large ? KRadius.lg : KRadius.md;
    final child = Container(
      width: large ? double.infinity : KLayout.photo,
      height: large ? 200 : KLayout.photo,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: empty ? Colors.transparent : k.bgSunken,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: empty
          ? CustomPaint(
              painter: _DashedRRect(k.lineControl, radius),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(KIcons.camera, size: 24, color: k.ink2),
                  const SizedBox(height: KSpace.s1),
                  Text(addLabel, style: KType.caption.copyWith(color: k.ink2)),
                ],
              ),
            )
          : Image(
              image: image!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  Icon(KIcons.image, size: 24, color: k.ink2),
            ),
    );
    return Semantics(
      button: onTap != null,
      label: semanticsLabel,
      excludeSemantics: true,
      child: GestureDetector(onTap: onTap, child: child),
    );
  }
}

class _DashedRRect extends CustomPainter {
  final Color color;
  final double radius;

  _DashedRRect(this.color, this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.5),
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
        d += 7;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRect old) => old.color != color;
}

/// Draws a dashed rounded outline around [child]; used by the empty clip
/// slot and the empty photo tile.
class KDashedBox extends StatelessWidget {
  final Widget child;
  final double radius;

  const KDashedBox({super.key, required this.child, this.radius = KRadius.sm});

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DashedRRect(context.k.lineControl, radius),
    child: child,
  );
}

/// Exercise still in a list (48 px, or 36 px with [small]). Exercise media
/// is drawn on white, so the tile is white with a hairline in both themes.
class KExerciseThumb extends StatelessWidget {
  final ImageProvider? image;
  final bool small;

  const KExerciseThumb({super.key, this.image, this.small = false});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final size = small ? KLayout.thumbSm : KLayout.thumb;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: image == null ? k.bgSunken : KiloPrimitives.grey0,
        borderRadius: BorderRadius.circular(KRadius.sm),
        border: image == null
            ? null
            : Border.all(color: k.line, width: KLayout.hairline),
      ),
      child: image == null
          ? Icon(KIcons.barbell, size: 20, color: k.ink2)
          : Image(image: image!, fit: BoxFit.cover),
    );
  }
}

/// The exercise animation on its own screen: at most 180 x 180 (never
/// scaled up), on a white tile with a hairline, in both themes.
class KExerciseMedia extends StatelessWidget {
  final Widget media;

  const KExerciseMedia({super.key, required this.media});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(KSpace.s3),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: KiloPrimitives.grey0,
        borderRadius: BorderRadius.circular(KRadius.lg),
        border: Border.all(color: context.k.line, width: KLayout.hairline),
      ),
      child: SizedBox.square(
        dimension: KLayout.exerciseMediaMax,
        child: FittedBox(fit: BoxFit.scaleDown, child: media),
      ),
    );
  }
}

/// The header of a meal on Today: name, its three macros in grams, calories
/// eaten over the meal's goal, and the tonal + that adds food to it.
class KMealHeader extends StatelessWidget {
  final String name;
  final double carbs;
  final double protein;
  final double fat;
  final double kcal;
  final double goalKcal;
  final bool empty;
  final VoidCallback onAdd;
  final VoidCallback? onOptions;

  const KMealHeader({
    super.key,
    required this.name,
    required this.carbs,
    required this.protein,
    required this.fat,
    required this.kcal,
    required this.goalKcal,
    required this.empty,
    required this.onAdd,
    this.onOptions,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final over = goalKcal > 0 && kcal > goalKcal;
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: EdgeInsets.only(bottom: empty ? 0 : KSpace.s2),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: empty ? Colors.transparent : k.line,
            width: KLayout.hairline,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: onOptions != null,
              label: '$name: meal options',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onOptions,
                onLongPress: onOptions,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KType.headline.copyWith(color: k.ink),
                    ),
                    const SizedBox(height: 2),
                    if (empty)
                      Text(
                        'Nothing logged',
                        style: KType.numXs.copyWith(
                          fontSize: 13,
                          height: 16 / 13,
                          color: k.ink2,
                        ),
                      )
                    else
                      Row(
                        children: [
                          KSwatch(
                            macro: KMacro.carbs,
                            value: carbs.round().toString(),
                          ),
                          const SizedBox(width: KSpace.s3),
                          KSwatch(
                            macro: KMacro.protein,
                            value: protein.round().toString(),
                          ),
                          const SizedBox(width: KSpace.s3),
                          KSwatch(macro: KMacro.fat, value: '${fat.round()} g'),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: KSpace.s3),
          KOver(
            value: KFormat.integer(kcal),
            of: KFormat.integer(goalKcal),
            over: over,
            muted: empty,
          ),
          const SizedBox(width: KSpace.s3),
          KIconButton(
            icon: KIcons.plus,
            label: 'Add food to $name',
            variant: KIconButtonVariant.tonal,
            small: true,
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}
