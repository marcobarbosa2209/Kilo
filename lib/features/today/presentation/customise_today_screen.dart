import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';

/// Kilo: which sections Today shows, in what order, and food photos.
/// Changes apply at once (switches), and are saved straight away.
class CustomiseTodayScreen extends StatefulWidget {
  const CustomiseTodayScreen({super.key});

  static const labels = <String, String>{
    'calories': 'Calories and macros',
    'training': 'Training',
    'meals': 'Meals',
    'water': 'Water',
    'nutrients': 'Nutrients',
    'weight': 'Weight',
    'note': 'Note',
    'photos': 'Progress photos',
  };

  @override
  State<CustomiseTodayScreen> createState() => _CustomiseTodayScreenState();
}

class _CustomiseTodayScreenState extends State<CustomiseTodayScreen> {
  final _cubit = locator<TodayCubit>();
  late List<String> _order;
  late Map<String, bool> _visible;
  late bool _photos;

  @override
  void initState() {
    super.initState();
    final d = _cubit.state.data;
    _order = List.of(d?.sectionOrder ?? ConfigEntity.todaySectionIds);
    _visible = Map.of(
      d?.sectionVisible ??
          {
            for (final id in ConfigEntity.todaySectionIds)
              id: !ConfigEntity.todaySectionsHiddenByDefault.contains(id),
          },
    );
    _photos = d?.showFoodPhotos ?? true;
  }

  void _save() => _cubit.saveSections(List.of(_order), Map.of(_visible));

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return KPage(
      topBar: const KTopBar(),
      gap: KSpace.s6,
      children: [
        const KScreenTitle(
          'Customise Today',
          label: 'Choose what Today shows and in what order.',
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(height: KLayout.hairline, color: k.line),
            Semantics(
              identifier: 'customise-sections',
              container: true,
              child: ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                proxyDecorator: (child, _, animation) => AnimatedBuilder(
                  animation: animation,
                  builder: (_, c) => Material(
                    color: k.bgRaised,
                    elevation: 0,
                    child: Transform.scale(
                      scale: 1 + .02 * animation.value,
                      child: c,
                    ),
                  ),
                  child: child,
                ),
                onReorderItem: (from, to) {
                  setState(() => _order.insert(to, _order.removeAt(from)));
                  _save();
                },
                children: [
                  for (var i = 0; i < _order.length; i++)
                    _SectionRow(
                      key: ValueKey(_order[i]),
                      index: i,
                      label:
                          CustomiseTodayScreen.labels[_order[i]] ?? _order[i],
                      visible: _visible[_order[i]] ?? true,
                      last: i == _order.length - 1,
                      onChanged: (v) {
                        setState(() => _visible[_order[i]] = v);
                        _save();
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const KSectionHead('Display'),
            KRow(
              title: 'Food photos',
              sub: _photos
                  ? 'A small photo beside each food'
                  : 'Foods show without photos',
              semanticsId: 'customise-food-photos',
              onTap: () => _setPhotos(!_photos),
              trailing: KSwitch(
                value: _photos,
                label: 'Show food photos on Today',
                onChanged: _setPhotos,
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _setPhotos(bool v) {
    setState(() => _photos = v);
    _cubit.setShowFoodPhotos(v);
  }
}

class _SectionRow extends StatelessWidget {
  final int index;
  final String label;
  final bool visible;
  final bool last;
  final ValueChanged<bool> onChanged;

  const _SectionRow({
    super.key,
    required this.index,
    required this.label,
    required this.visible,
    required this.last,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: last
            ? null
            : Border(
                bottom: BorderSide(color: k.line, width: KLayout.hairline),
              ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: KLayout.rowMin),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              Transform.translate(
                offset: const Offset(-10, 0),
                child: ReorderableDragStartListener(
                  index: index,
                  child: Semantics(
                    label: 'Reorder $label',
                    button: true,
                    child: SizedBox(
                      width: KSize.tapMin,
                      height: KSize.tapMin,
                      child: Icon(
                        KIcons.dotsSixVertical,
                        size: 24,
                        color: k.ink3,
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: KPressable(
                  onTap: () => onChanged(!visible),
                  child: Row(
                    children: [
                      Expanded(
                        child: Transform.translate(
                          offset: const Offset(-6, 0),
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KType.body.copyWith(color: k.ink),
                          ),
                        ),
                      ),
                      KSwitch(
                        value: visible,
                        label: 'Show $label on Today',
                        onChanged: onChanged,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
