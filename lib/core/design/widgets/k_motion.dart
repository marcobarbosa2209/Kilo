import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/k_format.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';
import 'package:opennutritracker/core/design/widgets/k_button.dart';

/// Loading placeholder: a sunken block that pulses gently while data loads.
/// Static under Reduce Motion.
class KSkeleton extends StatefulWidget {
  final double? width;
  final double height;
  final double radius;

  const KSkeleton({
    super.key,
    this.width,
    this.height = 16,
    this.radius = KRadius.xs,
  });

  /// A text line of a given type style's height.
  const KSkeleton.line({super.key, this.width, this.height = 14})
    : radius = KRadius.xs;

  /// A circle (avatar, ring).
  const KSkeleton.circle({super.key, required double size})
    : width = size,
      height = size,
      radius = KRadius.full;

  @override
  State<KSkeleton> createState() => _KSkeletonState();
}

class _KSkeletonState extends State<KSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Semantics(
      label: 'Loading',
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(
              k.bgSunken,
              k.track,
              Curves.easeInOut.transform(_c.value),
            ),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      ),
    );
  }
}

/// A skeleton of a list row: optional 36 px tile, two lines, a value.
class KSkeletonRow extends StatelessWidget {
  final bool lead;
  final double titleWidth;

  const KSkeletonRow({super.key, this.lead = true, this.titleWidth = 160});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: KLayout.rowMin + 8,
      child: Row(
        children: [
          if (lead) ...[
            const KSkeleton(
              width: KLayout.thumbSm,
              height: KLayout.thumbSm,
              radius: KRadius.sm,
            ),
            const SizedBox(width: KSpace.s3),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KSkeleton.line(width: titleWidth),
                const SizedBox(height: KSpace.s2),
                const KSkeleton.line(width: 64, height: 12),
              ],
            ),
          ),
          const KSkeleton.line(width: 56),
        ],
      ),
    );
  }
}

/// Reveals its children one after another (fade and a short rise), once,
/// when it is first built or when [revealKey] changes. Under Reduce Motion
/// the children appear at once.
class KCascade extends StatefulWidget {
  final List<Widget> children;
  final Duration step;
  final Duration duration;
  final double rise;
  final double gap;
  final Object? revealKey;
  final CrossAxisAlignment crossAxisAlignment;

  const KCascade({
    super.key,
    required this.children,
    this.step = const Duration(milliseconds: 45),
    this.duration = const Duration(milliseconds: 380),
    this.rise = 12,
    this.gap = 0,
    this.revealKey,
    this.crossAxisAlignment = CrossAxisAlignment.stretch,
  });

  @override
  State<KCascade> createState() => _KCascadeState();
}

class _KCascadeState extends State<KCascade>
    with SingleTickerProviderStateMixin {
  late AnimationController _c;

  Duration get _total =>
      widget.duration + widget.step * (widget.children.length.clamp(1, 12) - 1);

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: _total);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.reduceMotion) {
      _c.value = 1;
    } else if (_c.value == 0 && !_c.isAnimating) {
      _c.forward();
    }
  }

  @override
  void didUpdateWidget(KCascade old) {
    super.didUpdateWidget(old);
    if (old.revealKey != widget.revealKey && !context.reduceMotion) {
      _c.duration = _total;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = _total.inMilliseconds;
    return Column(
      crossAxisAlignment: widget.crossAxisAlignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < widget.children.length; i++) ...[
          if (i > 0 && widget.gap > 0) SizedBox(height: widget.gap),
          Builder(
            builder: (_) {
              final start =
                  (widget.step.inMilliseconds * i.clamp(0, 11)) / totalMs;
              final end = (start + widget.duration.inMilliseconds / totalMs)
                  .clamp(0.0, 1.0);
              final a = CurvedAnimation(
                parent: _c,
                curve: Interval(start, end, curve: Curves.easeOutCubic),
              );
              return AnimatedBuilder(
                animation: a,
                child: widget.children[i],
                builder: (_, child) => Opacity(
                  opacity: a.value,
                  child: Transform.translate(
                    offset: Offset(0, widget.rise * (1 - a.value)),
                    child: child,
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

/// Cross-fades from a skeleton to the content once [loading] turns false.
class KLoadSwitch extends StatelessWidget {
  final bool loading;
  final Widget skeleton;
  final Widget child;

  const KLoadSwitch({
    super.key,
    required this.loading,
    required this.skeleton,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: context.reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 220),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topLeft,
        children: [...previous, ?current],
      ),
      child: KeyedSubtree(
        key: ValueKey(loading),
        child: loading ? skeleton : child,
      ),
    );
  }
}

/// What a screen shows when its data could not be loaded: what went wrong,
/// what would fix it, and a retry. Left-aligned, no illustration, no apology.
class KErrorState extends StatelessWidget {
  final String title;
  final String text;
  final VoidCallback? onRetry;
  final String retryLabel;

  const KErrorState({
    super.key,
    required this.title,
    required this.text,
    this.onRetry,
    this.retryLabel = 'Try again',
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KSpace.s6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(title, style: KType.headline.copyWith(color: k.over)),
            const SizedBox(height: KSpace.s2),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Text(text, style: KType.callout.copyWith(color: k.ink2)),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: KSpace.s4),
              KButton.tonal(retryLabel, onPressed: onRetry),
            ],
          ],
        ),
      ),
    );
  }
}

/// Wraps any tappable surface with the press micro-animation (scale 0.98)
/// and a light haptic-free tint, so rows feel like buttons.
class KPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;

  const KPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = .98,
  });

  @override
  State<KPressable> createState() => _KPressableState();
}

class _KPressableState extends State<KPressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down && !context.reduceMotion ? widget.scale : 1,
        duration: KMotion.press,
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _down ? .72 : 1,
          duration: KMotion.press,
          child: widget.child,
        ),
      ),
    );
  }
}

/// A tracked number that counts to its new value when it changes.
class KAnimatedNumber extends StatelessWidget {
  final num value;
  final TextStyle style;
  final String Function(num)? format;
  final Duration duration;

  const KAnimatedNumber({
    super.key,
    required this.value,
    required this.style,
    this.format,
    this.duration = KMotion.grow,
  });

  @override
  Widget build(BuildContext context) {
    final f = format ?? KFormat.integer;
    if (context.reduceMotion) return Text(f(value), style: style);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: duration,
      curve: KMotion.growCurve,
      builder: (_, v, _) => Text(f(v), style: style, maxLines: 1),
    );
  }
}

/// AnimatedSwitcher layout that keeps children left-aligned (the default
/// centres them, and Kilo is left-aligned).
Widget kLeftSwitcherLayout(Widget? current, List<Widget> previous) =>
    Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]);
