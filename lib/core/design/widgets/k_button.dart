import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';

enum KButtonVariant { primary, tonal, neutral, ghost, danger }

/// Button. The primary (filled blue) variant is used once per screen, for the
/// action the screen exists for. Disabled when [onPressed] is null.
class KButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final KButtonVariant variant;
  final IconData? icon;
  final bool small;
  final bool block;
  final String? semanticsId;

  const KButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.variant = KButtonVariant.primary,
    this.icon,
    this.small = false,
    this.block = false,
    this.semanticsId,
  });

  const KButton.tonal(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.small = false,
    this.block = false,
    this.semanticsId,
  }) : variant = KButtonVariant.tonal;

  const KButton.neutral(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.small = false,
    this.block = false,
    this.semanticsId,
  }) : variant = KButtonVariant.neutral;

  const KButton.ghost(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.small = false,
    this.block = false,
    this.semanticsId,
  }) : variant = KButtonVariant.ghost;

  const KButton.danger(
    this.label, {
    super.key,
    required this.onPressed,
    this.icon,
    this.small = false,
    this.block = false,
    this.semanticsId,
  }) : variant = KButtonVariant.danger;

  @override
  State<KButton> createState() => _KButtonState();
}

class _KButtonState extends State<KButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final enabled = widget.onPressed != null;
    final (Color bg, Color fg, Color press) = switch (widget.variant) {
      KButtonVariant.primary => (k.accent, k.onAccent, k.accentPress),
      KButtonVariant.tonal => (k.accentSoft, k.accentInk, k.accentSoft),
      KButtonVariant.neutral => (k.bgSunken, k.ink, k.track),
      KButtonVariant.ghost => (Colors.transparent, k.accentInk, k.bgSunken),
      KButtonVariant.danger => (k.over, k.onOver, k.over),
    };
    final background = !enabled ? k.track : (_pressed ? press : bg);
    final foreground = enabled ? fg : k.ink3;
    final height = widget.small ? KSize.controlHSm : KSize.controlH;
    final hPad = widget.variant == KButtonVariant.ghost
        ? KSpace.s3
        : (widget.small ? KSpace.s4 : KSpace.s5);
    final style = (widget.small ? KType.callout : KType.bodyStrong).copyWith(
      color: foreground,
      fontWeight: FontWeight.w600,
      fontVariations: const [FontVariation('wght', 600)],
    );
    final content = Row(
      mainAxisSize: widget.block ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, size: 20, color: foreground),
          const SizedBox(width: KSpace.s2),
        ],
        Flexible(
          child: Text(
            widget.label,
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    Widget button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      onTap: widget.onPressed,
      child: AnimatedScale(
        scale: _pressed && !context.reduceMotion ? .98 : 1,
        duration: KMotion.press,
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : KMotion.press,
          height: height,
          constraints: const BoxConstraints(minWidth: KSize.tapMin),
          padding: EdgeInsets.symmetric(horizontal: hPad),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(
              widget.small ? KRadius.sm : KRadius.md,
            ),
          ),
          // Center with widthFactor 1 keeps a non-block button as wide as
          // its label (a Container alignment would stretch it).
          child: Center(widthFactor: widget.block ? null : 1, child: content),
        ),
      ),
    );
    button = Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      identifier: widget.semanticsId,
      excludeSemantics: true,
      child: button,
    );
    return widget.block
        ? SizedBox(width: double.infinity, child: button)
        : button;
  }
}

enum KIconButtonVariant { plain, sunken, tonal, filled }

/// A 44 px round target holding one icon. Always carries a label for screen
/// readers.
class KIconButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final KIconButtonVariant variant;
  final bool small;
  final Color? color;
  final String? semanticsId;

  const KIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.variant = KIconButtonVariant.plain,
    this.small = false,
    this.color,
    this.semanticsId,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final (Color bg, Color fg) = switch (variant) {
      KIconButtonVariant.plain => (Colors.transparent, k.ink),
      KIconButtonVariant.sunken => (k.bgSunken, k.ink),
      KIconButtonVariant.tonal => (k.accentSoft, k.accentInk),
      KIconButtonVariant.filled => (k.accent, k.onAccent),
    };
    final visual = small ? 36.0 : KSize.tapMin;
    return Semantics(
      button: true,
      label: label,
      identifier: semanticsId,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: SizedBox(
          width: KSize.tapMin,
          height: KSize.tapMin,
          child: Center(
            child: Container(
              width: visual,
              height: visual,
              decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Icon(
                icon,
                size: small ? 20 : 24,
                color: onPressed == null ? k.ink3 : (color ?? fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The profile button: initials on a sunken circle, or the profile photo.
class KAvatar extends StatelessWidget {
  final String initials;
  final ImageProvider? image;
  final VoidCallback? onPressed;
  final bool large;
  final String label;

  const KAvatar({
    super.key,
    required this.initials,
    this.image,
    this.onPressed,
    this.large = false,
    this.label = 'Switch profile',
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final size = large ? 64.0 : 40.0;
    return Semantics(
      button: onPressed != null,
      label: label,
      identifier: 'avatar',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: k.bgSunken,
            shape: BoxShape.circle,
            image: image == null
                ? null
                : DecorationImage(image: image!, fit: BoxFit.cover),
          ),
          alignment: Alignment.center,
          child: image != null
              ? null
              : Text(
                  initials,
                  style: KType.bodyStrong.copyWith(
                    fontSize: large ? 22 : 14,
                    height: 1,
                    letterSpacing: large ? .22 : .14,
                    color: k.ink,
                  ),
                ),
        ),
      ),
    );
  }
}
