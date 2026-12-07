import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/design/k_format.dart';
import 'package:opennutritracker/core/design/k_icons.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';
import 'package:opennutritracker/core/design/widgets/k_clip.dart';

/// Column widths of the set table (components.css `.k-sets--clips`).
abstract final class KSetLayout {
  static const double number = 22;
  static const double kg = 62;
  static const double reps = 50;
  static const double clip = 40;
  static const double check = KSize.tapMin;
  static const double gap = 6;
  static const double rowMin = 52;
  static const double fieldH = KSize.tapMin;
  static const double fieldFont = 20;
  static const double cellFont = 15;
}

/// The set table of a workout: a header row and the [children] rows
/// ([KSetRow] or anything with the same grid), a hairline gap apart.
class KSetTable extends StatelessWidget {
  final List<Widget> children;

  const KSetTable({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final head = KType.caption.copyWith(color: k.ink2);
    Widget cell(String t, double w) => SizedBox(
      width: w,
      child: Text(t, textAlign: TextAlign.center, style: head),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: KSpace.s2),
          child: Row(
            children: [
              cell('Set', KSetLayout.number),
              const SizedBox(width: KSetLayout.gap),
              Expanded(child: Text('Last time', style: head)),
              const SizedBox(width: KSetLayout.gap),
              cell('kg', KSetLayout.kg),
              const SizedBox(width: KSetLayout.gap),
              cell('Reps', KSetLayout.reps),
              const SizedBox(width: KSetLayout.gap),
              cell('Clip', KSetLayout.clip),
              const SizedBox(width: KSetLayout.gap),
              const SizedBox(width: KSetLayout.check),
            ],
          ),
        ),
        const SizedBox(height: KSpace.s1),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: KSpace.s1),
          children[i],
        ],
      ],
    );
  }
}

/// One set of a workout.
///
/// [label] is the set number or "W" for a warm-up. Empty fields show last
/// time's figures as placeholders. When today's weight beats last time's a
/// "+2.5" delta follows the Last time figure. A done row tints accent-soft
/// with an accent check and fields without a box; a done warm-up tints
/// sunken with an ink check.
class KSetRow extends StatelessWidget {
  final String label;
  final bool warmup;
  final bool done;
  final double? lastWeight;
  final int? lastReps;
  final double? weight;
  final int? reps;
  final ValueChanged<double?>? onWeightChanged;
  final ValueChanged<int?>? onRepsChanged;
  final VoidCallback onToggle;

  /// The clip cell, normally a [KClip].
  final Widget clip;

  /// Screen reader name of the set ("Set 2", "Warm-up set").
  final String semanticsLabel;
  final String semanticsId;

  const KSetRow({
    super.key,
    required this.label,
    this.warmup = false,
    this.done = false,
    this.lastWeight,
    this.lastReps,
    this.weight,
    this.reps,
    this.onWeightChanged,
    this.onRepsChanged,
    required this.onToggle,
    required this.clip,
    required this.semanticsLabel,
    required this.semanticsId,
  });

  /// "+2.5" when [weight] beats [lastWeight], else null. Warm-ups never.
  static String? deltaText(double? weight, double? lastWeight, bool warmup) {
    if (warmup || weight == null || lastWeight == null) return null;
    final d = weight - lastWeight;
    return d > 0 ? '+${KFormat.decimal2(d)}' : null;
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final delta = deltaText(weight, lastWeight, warmup);
    final tint = !done
        ? Colors.transparent
        : (warmup ? k.bgSunken : k.accentSoft);
    final numColor = done && !warmup ? k.accentInk : k.ink2;
    final cellStyle = KType.numSm.copyWith(fontSize: KSetLayout.cellFont);
    final lastText = lastWeight != null && lastReps != null
        ? KFormat.set(lastWeight!, lastReps!)
        : '';
    return AnimatedContainer(
      duration: context.reduceMotion ? Duration.zero : KMotion.tint,
      constraints: const BoxConstraints(minHeight: KSetLayout.rowMin),
      padding: const EdgeInsets.symmetric(
        horizontal: KSpace.s2,
        vertical: KSpace.s1,
      ),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(KRadius.md),
      ),
      child: Row(
        children: [
          SizedBox(
            width: KSetLayout.number,
            child: Semantics(
              label: semanticsLabel,
              excludeSemantics: true,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: cellStyle.copyWith(color: numColor),
              ),
            ),
          ),
          const SizedBox(width: KSetLayout.gap),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: lastText),
                  if (delta != null)
                    TextSpan(
                      text: '  $delta',
                      style: KType.numXs.copyWith(color: k.accentInk),
                    ),
                ],
                style: cellStyle.copyWith(color: k.ink3),
              ),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.clip,
            ),
          ),
          const SizedBox(width: KSetLayout.gap),
          SizedBox(
            width: KSetLayout.kg,
            child: _SetField(
              value: weight == null ? null : KFormat.decimal2(weight!),
              hint: lastWeight == null ? null : KFormat.decimal2(lastWeight!),
              decimal: true,
              boxed: !done,
              semanticsLabel: '$semanticsLabel weight in kg',
              semanticsId: '$semanticsId-kg',
              onChanged: (t) {
                final v = double.tryParse(t.replaceAll(',', '.'));
                onWeightChanged?.call(v);
              },
            ),
          ),
          const SizedBox(width: KSetLayout.gap),
          SizedBox(
            width: KSetLayout.reps,
            child: _SetField(
              value: reps?.toString(),
              hint: lastReps?.toString(),
              decimal: false,
              boxed: !done,
              semanticsLabel: '$semanticsLabel reps',
              semanticsId: '$semanticsId-reps',
              onChanged: (t) => onRepsChanged?.call(int.tryParse(t)),
            ),
          ),
          const SizedBox(width: KSetLayout.gap),
          SizedBox(width: KSetLayout.clip, child: clip),
          const SizedBox(width: KSetLayout.gap),
          _SetCheck(
            done: done,
            warmup: warmup,
            label: semanticsLabel,
            semanticsId: '$semanticsId-done',
            onTap: () {
              HapticFeedback.lightImpact();
              onToggle();
            },
          ),
        ],
      ),
    );
  }
}

class _SetCheck extends StatelessWidget {
  final bool done;
  final bool warmup;
  final String label;
  final String semanticsId;
  final VoidCallback onTap;

  const _SetCheck({
    required this.done,
    required this.warmup,
    required this.label,
    required this.semanticsId,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final fill = warmup ? k.ink : k.accent;
    final mark = warmup ? k.bg : k.onAccent;
    return Semantics(
      button: true,
      identifier: semanticsId,
      label: '$label done',
      toggled: done,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: context.reduceMotion ? Duration.zero : KMotion.tint,
          width: KSetLayout.check,
          height: KSetLayout.check,
          decoration: BoxDecoration(
            color: done ? fill : Colors.transparent,
            borderRadius: BorderRadius.circular(KRadius.sm),
            border: Border.all(
              color: done ? fill : k.lineControl,
              width: KLayout.hairline,
            ),
          ),
          child: Icon(
            KIcons.check,
            size: 20,
            color: done ? mark : Colors.transparent,
          ),
        ),
      ),
    );
  }
}

/// The kg or reps box. Keeps its own text while focused; takes the value
/// from outside otherwise (checking a set fills it from last time).
class _SetField extends StatefulWidget {
  final String? value;
  final String? hint;
  final bool decimal;
  final bool boxed;
  final String semanticsLabel;
  final String semanticsId;
  final ValueChanged<String> onChanged;

  const _SetField({
    required this.value,
    required this.hint,
    required this.decimal,
    required this.boxed,
    required this.semanticsLabel,
    required this.semanticsId,
    required this.onChanged,
  });

  @override
  State<_SetField> createState() => _SetFieldState();
}

class _SetFieldState extends State<_SetField> {
  late final TextEditingController _c = TextEditingController(
    text: widget.value ?? '',
  );
  final FocusNode _focus = FocusNode();

  @override
  void didUpdateWidget(_SetField old) {
    super.didUpdateWidget(old);
    final v = widget.value ?? '';
    if (!_focus.hasFocus && _c.text != v) _c.text = v;
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final style = KType.numMd.copyWith(
      fontSize: KSetLayout.fieldFont,
      color: k.ink,
    );
    return Semantics(
      identifier: widget.semanticsId,
      label: widget.semanticsLabel,
      textField: true,
      child: SizedBox(
        height: KSetLayout.fieldH,
        child: ListenableBuilder(
          listenable: _focus,
          builder: (context, _) {
            final focused = _focus.hasFocus;
            return AnimatedContainer(
              duration: context.reduceMotion ? Duration.zero : KMotion.tint,
              decoration: BoxDecoration(
                color: widget.boxed ? k.bgSunken : Colors.transparent,
                borderRadius: BorderRadius.circular(KRadius.sm),
                border: Border.all(
                  color: focused
                      ? k.focus
                      : (widget.boxed ? k.lineControl : Colors.transparent),
                  width: focused ? 2 : KLayout.hairline,
                ),
              ),
              child: TextField(
                controller: _c,
                focusNode: _focus,
                textAlign: TextAlign.center,
                keyboardType: TextInputType.numberWithOptions(
                  decimal: widget.decimal,
                ),
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    RegExp(widget.decimal ? r'[0-9.,]' : r'[0-9]'),
                  ),
                  LengthLimitingTextInputFormatter(widget.decimal ? 6 : 3),
                ],
                style: style,
                cursorColor: k.focus,
                onChanged: widget.onChanged,
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: KSpace.s3,
                  ),
                  hintText: widget.hint,
                  hintStyle: style.copyWith(color: k.ink3),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
