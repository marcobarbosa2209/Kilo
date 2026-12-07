import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/k_format.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';
import 'package:opennutritracker/core/design/k_icons.dart';

/// A labelled input in a sunken box. The label sits above the box and is
/// always visible. [numeric] right-aligns Archivo Narrow with the unit after
/// the value, like a nutrition label.
class KField extends StatefulWidget {
  final String? label;
  final TextEditingController? controller;
  final String? initialValue;
  final String? hint;
  final String? unit;
  final String? help;
  final String? error;
  final bool numeric;
  final bool decimal;
  final IconData? leadingIcon;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;
  final bool autofocus;
  final int maxLines;
  final String? semanticsId;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;

  const KField({
    super.key,
    this.label,
    this.controller,
    this.initialValue,
    this.hint,
    this.unit,
    this.help,
    this.error,
    this.numeric = false,
    this.decimal = true,
    this.leadingIcon,
    this.trailing,
    this.onChanged,
    this.onSubmitted,
    this.keyboardType,
    this.textInputAction,
    this.focusNode,
    this.autofocus = false,
    this.maxLines = 1,
    this.semanticsId,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.sentences,
  });

  @override
  State<KField> createState() => _KFieldState();
}

class _KFieldState extends State<KField> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();
  TextEditingController? _own;

  TextEditingController get _controller =>
      widget.controller ??
      (_own ??= TextEditingController(text: widget.initialValue));

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    if (widget.focusNode == null) _focus.dispose();
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final hasError = widget.error != null;
    final focused = _focus.hasFocus;
    final borderColor = hasError ? k.over : (focused ? k.focus : k.lineControl);
    final inputStyle = widget.numeric
        ? KType.numMd.copyWith(fontSize: 20, height: 1.2, color: k.ink)
        : KType.body.copyWith(color: k.ink);
    final multiline = widget.maxLines > 1;
    final box = Container(
      constraints: BoxConstraints(minHeight: KSize.controlH),
      height: multiline ? null : KSize.controlH,
      padding: EdgeInsets.only(
        left: KSpace.s4,
        right: widget.trailing != null ? 4 : KSpace.s4,
        top: multiline ? KSpace.s3 : 0,
        bottom: multiline ? KSpace.s3 : 0,
      ),
      decoration: BoxDecoration(
        color: k.bgSunken,
        borderRadius: BorderRadius.circular(KRadius.md),
        border: Border.all(color: borderColor, width: KLayout.hairline),
        boxShadow: hasError || focused
            ? [BoxShadow(color: borderColor, spreadRadius: 1)]
            : null,
      ),
      child: Row(
        crossAxisAlignment: multiline
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          if (widget.leadingIcon != null) ...[
            Icon(widget.leadingIcon, size: 20, color: k.ink2),
            const SizedBox(width: KSpace.s2),
          ],
          Expanded(
            child: Semantics(
              identifier: widget.semanticsId,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                autofocus: widget.autofocus,
                maxLines: widget.maxLines,
                minLines: 1,
                style: inputStyle,
                textAlign: widget.numeric ? TextAlign.right : TextAlign.start,
                keyboardType:
                    widget.keyboardType ??
                    (widget.numeric
                        ? TextInputType.numberWithOptions(
                            decimal: widget.decimal,
                          )
                        : (multiline ? TextInputType.multiline : null)),
                textInputAction: widget.textInputAction,
                textCapitalization: widget.numeric
                    ? TextCapitalization.none
                    : widget.textCapitalization,
                inputFormatters: widget.inputFormatters,
                cursorColor: k.accent,
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
                decoration:
                    InputDecoration.collapsed(
                      hintText: widget.hint,
                      hintStyle: inputStyle.copyWith(color: k.ink3),
                    ).copyWith(
                      filled: false,
                      isDense: true,
                      // The box draws the border; the theme's must not show.
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
              ),
            ),
          ),
          if (widget.unit != null) ...[
            const SizedBox(width: KSpace.s2),
            Text(widget.unit!, style: KType.label.copyWith(color: k.ink2)),
          ],
          ?widget.trailing,
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null) ...[
          Text(widget.label!, style: KType.label.copyWith(color: k.ink2)),
          const SizedBox(height: KSpace.s2),
        ],
        box,
        if (widget.error != null || widget.help != null) ...[
          const SizedBox(height: KSpace.s2),
          Text(
            widget.error ?? widget.help!,
            style: KType.caption.copyWith(color: hasError ? k.over : k.ink2),
          ),
        ],
      ],
    );
  }
}

/// Minus, value, plus. The value is tappable for exact entry ([onTapValue]).
class KStepper extends StatelessWidget {
  final num value;
  final String? unit;
  final num step;
  final num min;
  final num? max;
  final ValueChanged<num> onChanged;
  final VoidCallback? onTapValue;
  final String Function(num)? format;
  final String noun;
  final String? semanticsId;
  final double valueMinWidth;

  const KStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.unit,
    this.step = 1,
    this.min = 0,
    this.max,
    this.onTapValue,
    this.format,
    this.noun = 'amount',
    this.semanticsId,
    this.valueMinWidth = 76,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final canDec = value - step >= min - 1e-9;
    final canInc = max == null || value + step <= max! + 1e-9;
    Widget btn(IconData icon, String label, bool enabled, num next) =>
        Semantics(
          button: true,
          label: label,
          enabled: enabled,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: enabled ? () => onChanged(next) : null,
            child: SizedBox(
              width: KSize.controlH,
              height: KSize.controlH,
              child: Icon(icon, size: 24, color: enabled ? k.ink : k.ink3),
            ),
          ),
        );
    return Semantics(
      identifier: semanticsId,
      child: Container(
        height: KSize.controlH,
        decoration: BoxDecoration(
          color: k.bgSunken,
          borderRadius: BorderRadius.circular(KRadius.md),
          border: Border.all(color: k.lineControl, width: KLayout.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            btn(KIcons.minus, 'Less $noun', canDec, _round(value - step)),
            GestureDetector(
              onTap: onTapValue,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: valueMinWidth),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      format?.call(value) ?? KFormat.decimal(value),
                      style: KType.numMd.copyWith(color: k.ink),
                    ),
                    if (unit != null) ...[
                      const SizedBox(width: 3),
                      Text(unit!, style: KType.label.copyWith(color: k.ink2)),
                    ],
                  ],
                ),
              ),
            ),
            btn(KIcons.plus, 'More $noun', canInc, _round(value + step)),
          ],
        ),
      ),
    );
  }

  static num _round(num v) => (v * 1000).round() / 1000;
}

/// Two to four views of the same thing. The selected option inverts to ink.
class KSegmented<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;
  final String? semanticsId;

  const KSegmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.semanticsId,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Semantics(
      identifier: semanticsId,
      container: true,
      child: Container(
        height: KSize.controlHSm,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: k.bgSunken,
          borderRadius: BorderRadius.circular(KRadius.md),
          border: Border.all(color: k.line, width: KLayout.hairline),
        ),
        child: Row(
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                child: Semantics(
                  button: true,
                  selected: options[i].$1 == selected,
                  label: options[i].$2,
                  excludeSemantics: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(options[i].$1),
                    child: AnimatedContainer(
                      duration: context.reduceMotion
                          ? Duration.zero
                          : KMotion.tint,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(
                        horizontal: KSpace.s3,
                      ),
                      decoration: BoxDecoration(
                        color: options[i].$1 == selected
                            ? k.ink
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        options[i].$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KType.bodyStrong.copyWith(
                          fontSize: 14,
                          height: 18 / 14,
                          color: options[i].$1 == selected ? k.bg : k.ink2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// On or off, applied immediately. On is ink, never blue.
class KSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final String? semanticsId;

  const KSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.semanticsId,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final duration = context.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 160);
    return Semantics(
      toggled: value,
      label: label,
      identifier: semanticsId,
      enabled: onChanged != null,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: SizedBox(
          height: KSize.tapMin,
          child: Center(
            child: AnimatedContainer(
              duration: duration,
              width: 52,
              height: 32,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: value ? k.ink : k.lineControl,
                borderRadius: BorderRadius.circular(KRadius.full),
              ),
              child: AnimatedAlign(
                duration: duration,
                alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: k.bg,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A filter that is on or off. On inverts to ink.
class KChip extends StatelessWidget {
  final String label;
  final bool selected;
  final ValueChanged<bool> onChanged;
  final IconData? icon;

  const KChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onChanged,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final fg = selected ? k.bg : k.ink;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!selected),
        child: SizedBox(
          height: KSize.tapMin,
          child: Center(
            child: AnimatedContainer(
              duration: context.reduceMotion ? Duration.zero : KMotion.tint,
              height: KSize.controlHSm,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: selected ? k.ink : Colors.transparent,
                borderRadius: BorderRadius.circular(KRadius.full),
                border: Border.all(
                  color: selected ? k.ink : k.lineControl,
                  width: KLayout.hairline,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: KType.callout.copyWith(
                      fontSize: 14,
                      height: 18 / 14,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A horizontally scrolling row of chips that bleeds to the screen edges.
class KChipRow extends StatelessWidget {
  final List<Widget> chips;

  const KChipRow({super.key, required this.chips});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (var i = 0; i < chips.length; i++) ...[
            if (i > 0) const SizedBox(width: KSpace.s2),
            chips[i],
          ],
        ],
      ),
    );
  }
}
