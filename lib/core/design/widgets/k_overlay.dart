import 'dart:async';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo_theme.dart';
import 'package:opennutritracker/core/design/widgets/k_button.dart';
import 'package:opennutritracker/core/design/k_icons.dart';

/// Opens a bottom sheet for one short task: grabber, title on the left,
/// close on the right, content, and at most one primary button.
Future<T?> showKSheet<T>({
  required BuildContext context,
  required String title,
  required WidgetBuilder builder,
  Widget? primary,
  String? subtitle,
  bool scrollable = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: context.k.scrim,
    elevation: 0,
    builder: (ctx) => KSheet(
      title: title,
      subtitle: subtitle,
      primary: primary,
      scrollable: scrollable,
      child: Builder(builder: builder),
    ),
  );
}

class KSheet extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? primary;
  final bool scrollable;

  const KSheet({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.primary,
    this.scrollable = false,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        if (primary != null) ...[const SizedBox(height: KSpace.s4), primary!],
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        decoration: BoxDecoration(
          color: k.bgRaised,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(KRadius.xl),
          ),
          boxShadow: context.shadowSheet,
        ),
        padding: EdgeInsets.fromLTRB(
          KLayout.margin,
          KSpace.s2,
          KLayout.margin,
          KSpace.s6 + (keyboard > 0 ? 0 : bottom),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 5,
                decoration: BoxDecoration(
                  color: k.lineControl,
                  borderRadius: BorderRadius.circular(KRadius.full),
                ),
              ),
            ),
            const SizedBox(height: KSpace.s4),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: KSize.tapMin),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            title,
                            style: KType.title.copyWith(color: k.ink),
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle!,
                            style: KType.label.copyWith(color: k.ink2),
                          ),
                      ],
                    ),
                  ),
                  Transform.translate(
                    offset: const Offset(10, 0),
                    child: KIconButton(
                      icon: KIcons.x,
                      label: 'Close',
                      semanticsId: 'sheet-close',
                      variant: KIconButtonVariant.sunken,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: KSpace.s4),
            if (scrollable)
              Flexible(child: SingleChildScrollView(child: body))
            else
              body,
          ],
        ),
      ),
    );
  }
}

/// Shows an inverted toast above the tab bar for four seconds, in the words
/// of the button that caused it. One action at most ("Undo").
void showKToast(
  BuildContext context,
  String message, {
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late OverlayEntry entry;
  Timer? timer;
  void remove() {
    timer?.cancel();
    if (entry.mounted) entry.remove();
  }

  entry = OverlayEntry(
    builder: (ctx) => _KToast(
      message: message,
      actionLabel: actionLabel,
      onAction: onAction == null
          ? null
          : () {
              remove();
              onAction();
            },
    ),
  );
  _KToast.current?.call();
  _KToast.current = remove;
  overlay.insert(entry);
  timer = Timer(const Duration(seconds: 4), remove);
}

class _KToast extends StatelessWidget {
  static VoidCallback? current;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _KToast({required this.message, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Positioned(
      left: KLayout.margin,
      right: KLayout.margin,
      bottom: bottom + KSize.tabbarH + KSpace.s4,
      child: Align(
        alignment: Alignment.bottomLeft,
        child: Semantics(
          liveRegion: true,
          child: Material(
            color: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: KSpace.s4),
              decoration: BoxDecoration(
                color: k.ink,
                borderRadius: BorderRadius.circular(KRadius.md),
                boxShadow: context.shadowFloat,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      message,
                      style: KType.callout.copyWith(color: k.bg),
                    ),
                  ),
                  if (actionLabel != null) ...[
                    const SizedBox(width: KSpace.s4),
                    GestureDetector(
                      onTap: onAction,
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        height: KSize.tapMin,
                        child: Center(
                          child: Text(
                            actionLabel!,
                            style: KType.callout.copyWith(
                              color: k.bg,
                              fontWeight: FontWeight.w600,
                              fontVariations: const [
                                FontVariation('wght', 600),
                              ],
                              decoration: TextDecoration.underline,
                              decorationColor: k.bg,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A destination of the tab bar.
class KTabItem {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final String semanticsId;

  const KTabItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.semanticsId,
  });
}

/// Four places and one action. The add button is the only accent in the bar
/// and the only element with shadow-float.
class KTabBar extends StatelessWidget {
  final List<KTabItem> items;
  final int current;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;
  final String addLabel;

  const KTabBar({
    super.key,
    required this.items,
    required this.current,
    required this.onSelect,
    required this.onAdd,
    this.addLabel = 'Log food, water, weight or a workout',
  }) : assert(items.length == 4);

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final bottom = MediaQuery.paddingOf(context).bottom;
    Widget tab(int i) {
      final item = items[i];
      final on = i == current;
      final color = on ? k.ink : k.ink2;
      return Expanded(
        child: Semantics(
          identifier: item.semanticsId,
          button: true,
          selected: on,
          label: item.label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onSelect(i),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  on ? item.selectedIcon : item.icon,
                  size: 24,
                  color: color,
                ),
                const SizedBox(height: 2),
                Text(
                  item.label,
                  style: TextStyle(
                    fontFamily: KType.sans,
                    fontSize: 11,
                    height: 14 / 11,
                    color: color,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                    fontVariations: [FontVariation('wght', on ? 600 : 500)],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: k.bgRaised,
        border: Border(
          top: BorderSide(color: k.line, width: KLayout.hairline),
        ),
      ),
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: KSize.tabbarH,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: KSpace.s2),
          child: Row(
            children: [
              tab(0),
              tab(1),
              SizedBox(
                width: 72,
                child: OverflowBox(
                  maxHeight: KSize.tabbarH + 40,
                  alignment: Alignment.center,
                  child: Transform.translate(
                    offset: const Offset(0, -10),
                    child: Semantics(
                      identifier: 'tabbar-add',
                      button: true,
                      label: addLabel,
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: onAdd,
                        child: Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: k.accent,
                            shape: BoxShape.circle,
                            boxShadow: context.shadowFloat,
                          ),
                          child: Icon(KIcons.plus, size: 26, color: k.onAccent),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              tab(2),
              tab(3),
            ],
          ),
        ),
      ),
    );
  }
}
