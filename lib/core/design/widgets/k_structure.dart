import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';
import 'package:opennutritracker/core/design/widgets/k_button.dart';
import 'package:opennutritracker/core/design/widgets/k_motion.dart';
import 'package:opennutritracker/core/design/k_icons.dart';

/// The basic line of every list: optional lead tile, title, second line,
/// and a value, chevron or switch on the right. 56 px or taller, one target.
class KRow extends StatelessWidget {
  final Widget? lead;
  final String title;
  final String? sub;
  final Widget? subWidget;
  final Widget? trailing;
  final bool chevron;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final TextStyle? titleStyle;
  final int titleMaxLines;
  final String? semanticsId;
  final String? semanticsLabel;

  const KRow({
    super.key,
    required this.title,
    this.lead,
    this.sub,
    this.subWidget,
    this.trailing,
    this.chevron = false,
    this.onTap,
    this.onLongPress,
    this.titleStyle,
    this.titleMaxLines = 1,
    this.semanticsId,
    this.semanticsLabel,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: KLayout.rowMin),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            if (lead != null) ...[lead!, const SizedBox(width: KSpace.s3)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: titleMaxLines,
                    overflow: TextOverflow.ellipsis,
                    style: titleStyle ?? KType.body.copyWith(color: k.ink),
                  ),
                  if (subWidget != null)
                    subWidget!
                  else if (sub != null)
                    Text(
                      sub!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KType.label.copyWith(color: k.ink2),
                    ),
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: KSpace.s3),
              trailing!,
            ],
            if (chevron) ...[
              const SizedBox(width: KSpace.s3),
              Icon(KIcons.caretRight, size: 24, color: k.ink3),
            ],
          ],
        ),
      ),
    );
    if (onTap == null && onLongPress == null) return row;
    return Semantics(
      button: true,
      identifier: semanticsId,
      label: semanticsLabel,
      child: KPressable(onTap: onTap, onLongPress: onLongPress, child: row),
    );
  }
}

/// The value at the right of a row: a figure in num-sm with a small unit.
class KRowValue extends StatelessWidget {
  final String value;
  final String? unit;
  final Color? color;

  const KRowValue(this.value, {super.key, this.unit, this.color});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: value,
            style: KType.numSm.copyWith(color: color ?? k.ink),
          ),
          if (unit != null)
            TextSpan(
              text: ' $unit',
              style: KType.label.copyWith(color: k.ink2),
            ),
        ],
      ),
      maxLines: 1,
    );
  }
}

/// A 36 px sunken tile holding a 20 px icon, at the start of a row.
class KLeadIcon extends StatelessWidget {
  final IconData icon;

  const KLeadIcon(this.icon, {super.key});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      width: KLayout.thumbSm,
      height: KLayout.thumbSm,
      decoration: BoxDecoration(
        color: k.bgSunken,
        borderRadius: BorderRadius.circular(KRadius.sm),
      ),
      child: Icon(icon, size: 20, color: k.ink),
    );
  }
}

/// Rows with a hairline between them (not boxed). [topRule] draws one
/// above the first row too (used under a section heading).
class KList extends StatelessWidget {
  final List<Widget> children;
  final bool topRule;

  const KList({super.key, required this.children, this.topRule = false});

  @override
  Widget build(BuildContext context) {
    final line = Container(height: KLayout.hairline, color: context.k.line);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (topRule && children.isNotEmpty) line,
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) line,
          children[i],
        ],
      ],
    );
  }
}

/// Section heading (headline) with a hairline under it and an optional
/// trailing action.
class KSectionHead extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final bool rule;

  const KSectionHead(this.title, {super.key, this.trailing, this.rule = true});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: const EdgeInsets.only(bottom: KSpace.s2),
      decoration: BoxDecoration(
        border: rule
            ? Border(
                bottom: BorderSide(color: k.line, width: KLayout.hairline),
              )
            : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: KType.headline.copyWith(color: k.ink)),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Top of a pushed screen: Back on the left, at most one action on the
/// right. The title sits under it (see [KScreenTitle]).
class KTopBar extends StatelessWidget {
  final VoidCallback? onBack;
  final IconData backIcon;
  final String backLabel;
  final Widget? action;

  const KTopBar({
    super.key,
    this.onBack,
    this.backIcon = KIcons.caretLeft,
    this.backLabel = 'Back',
    this.action,
  });

  const KTopBar.close({super.key, this.onBack, this.action})
    : backIcon = KIcons.x,
      backLabel = 'Close';

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: const Offset(-10, 0),
      child: SizedBox(
        height: KSize.tapMin,
        child: Row(
          children: [
            KIconButton(
              icon: backIcon,
              label: backLabel,
              semanticsId: 'top-bar-back',
              onPressed: onBack ?? () => Navigator.of(context).maybePop(),
            ),
            const Spacer(),
            if (action != null)
              Transform.translate(offset: const Offset(20, 0), child: action),
          ],
        ),
      ),
    );
  }
}

/// The title of a pushed screen (title, 22 px) with an optional label line.
/// Never centred, never truncated.
class KScreenTitle extends StatelessWidget {
  final String title;
  final String? label;
  final Widget? trailing;

  const KScreenTitle(this.title, {super.key, this.label, this.trailing});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: KType.title.copyWith(color: k.ink)),
        ),
        if (label != null)
          Text(label!, style: KType.label.copyWith(color: k.ink2)),
      ],
    );
    if (trailing == null) return text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: text),
        const SizedBox(width: KSpace.s4),
        trailing!,
      ],
    );
  }
}

/// Bottom action bar of a pushed screen. Holds the one primary button.
class KActionBar extends StatelessWidget {
  final List<Widget> children;
  final bool stacked;

  const KActionBar({super.key, required this.children, this.stacked = false});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(
        KLayout.margin,
        KSpace.s3,
        KLayout.margin,
        bottom > 0 ? bottom : KSpace.s3,
      ),
      decoration: BoxDecoration(
        color: k.bgRaised,
        border: Border(
          top: BorderSide(color: k.line, width: KLayout.hairline),
        ),
      ),
      child: stacked
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(height: KSpace.s2),
                  children[i],
                ],
              ],
            )
          : Row(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0) const SizedBox(width: KSpace.s3),
                  Expanded(child: children[i]),
                ],
              ],
            ),
    );
  }
}

/// A Kilo screen: a scrolling column with 20 px side margins and a
/// section gap between children. A pushed screen passes [topBar] (kept
/// 8 px above the first child) and optionally [actionBar].
class KPage extends StatelessWidget {
  final Widget? topBar;
  final List<Widget> children;
  final Widget? actionBar;
  final double gap;
  final ScrollController? controller;
  final double bottomPadding;
  final Future<void> Function()? onRefresh;

  const KPage({
    super.key,
    this.topBar,
    required this.children,
    this.actionBar,
    this.gap = KLayout.section,
    this.controller,
    this.bottomPadding = KSpace.s10,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final top = MediaQuery.paddingOf(context).top;
    final items = <Widget>[];
    if (topBar != null) {
      items
        ..add(topBar!)
        ..add(const SizedBox(height: KLayout.topBarToTitle));
    }
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(SizedBox(height: gap));
      items.add(children[i]);
    }
    Widget list = ListView(
      controller: controller,
      padding: EdgeInsets.fromLTRB(
        KLayout.margin,
        // The design reserves 54 pt for the status bar on every screen.
        top < KLayout.statusBar ? KLayout.statusBar : top,
        KLayout.margin,
        bottomPadding,
      ),
      children: items,
    );
    if (onRefresh != null) {
      list = RefreshIndicator(onRefresh: onRefresh!, child: list);
    }
    return Scaffold(
      backgroundColor: k.bg,
      body: Column(
        children: [
          Expanded(child: list),
          ?actionBar,
        ],
      ),
    );
  }
}

/// A sunken well (inputs, the note block).
class KWell extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const KWell({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(KSpace.s4),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: context.k.bgSunken,
        borderRadius: BorderRadius.circular(KRadius.lg),
      ),
      child: child,
    );
  }
}

/// One or two sentences at the top of a screen about what you are looking
/// at. Never holds a button. One per screen.
class KBanner extends StatelessWidget {
  final String text;
  final bool over;

  /// Replaces the default info / warning icon.
  final IconData? icon;

  const KBanner(this.text, {super.key, this.over = false, this.icon});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: KSpace.s4,
        vertical: KSpace.s3,
      ),
      decoration: BoxDecoration(
        color: over ? k.overSoft : k.accentSoft,
        borderRadius: BorderRadius.circular(KRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon ?? (over ? KIcons.warning : KIcons.info),
            size: 20,
            color: over ? k.over : k.accentInk,
          ),
          const SizedBox(width: KSpace.s3),
          Expanded(
            child: Text(
              text,
              style: KType.callout.copyWith(
                fontSize: 14,
                height: 20 / 14,
                color: k.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a list says before it has anything: title, one sentence, a button.
class KEmptyState extends StatelessWidget {
  final String title;
  final String text;
  final Widget? button;

  const KEmptyState({
    super.key,
    required this.title,
    required this.text,
    this.button,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: KSpace.s6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: KType.headline.copyWith(color: k.ink)),
          const SizedBox(height: KSpace.s2),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(
              text,
              style: KType.callout.copyWith(
                fontWeight: FontWeight.w400,
                fontVariations: const [FontVariation('wght', 400)],
                color: k.ink2,
              ),
            ),
          ),
          if (button != null) ...[const SizedBox(height: KSpace.s4), button!],
        ],
      ),
    );
  }
}

/// Four equal shortcuts in one line (the ways to log a food).
class KTiles extends StatelessWidget {
  final List<KTile> tiles;

  const KTiles({super.key, required this.tiles});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: KSpace.s2),
          Expanded(child: tiles[i]),
        ],
      ],
    );
  }
}

class KTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final String? semanticsId;

  const KTile({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.semanticsId,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Semantics(
      button: true,
      label: label,
      identifier: semanticsId,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.all(KSpace.s2),
          decoration: BoxDecoration(
            color: k.bgSunken,
            borderRadius: BorderRadius.circular(KRadius.md),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 24, color: k.ink),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: KType.label.copyWith(height: 16 / 13, color: k.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
