import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/tracked_day_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_tracked_day_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';

/// Kilo: month view to jump to another day. Pops with the chosen day.
class CalendarScreen extends StatefulWidget {
  final DateTime selected;

  const CalendarScreen({super.key, required this.selected});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month = DateTime(widget.selected.year, widget.selected.month);
  late DateTime _selected = widget.selected;
  Map<DateTime, TrackedDayEntity>? _days;
  bool _error = false;
  int _token = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = ++_token;
    setState(() => _error = false);
    try {
      final start = DateTime(_month.year, _month.month);
      final end = DateTime(_month.year, _month.month + 1, 0);
      final list = await locator<GetTrackedDayUsecase>().getTrackedDaysByRange(
        start,
        end,
      );
      if (!mounted || token != _token) return;
      setState(() {
        _days = {for (final d in list) TodayCubit.dateOnly(d.day): d};
      });
    } catch (_) {
      if (!mounted || token != _token) return;
      setState(() => _error = true);
    }
  }

  void _shift(int months) {
    setState(() {
      _month = DateTime(_month.year, _month.month + months);
      _days = null;
    });
    _load();
  }

  double _fraction(DateTime d) {
    final t = _days?[TodayCubit.dateOnly(d)];
    if (t == null || t.calorieGoal <= 0) return 0;
    return t.caloriesTracked / t.calorieGoal;
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final today = TodayCubit.dateOnly(DateTime.now());
    final day = _days?[TodayCubit.dateOnly(_selected)];
    return KPage(
      topBar: const KTopBar(),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: AnimatedSwitcher(
                      duration: context.reduceMotion
                          ? Duration.zero
                          : KMotion.tint,
                      layoutBuilder: kLeftSwitcherLayout,
                      child: Text(
                        DateFormat('MMMM y', 'en').format(_month),
                        key: ValueKey(_month),
                        style: KType.title.copyWith(color: k.ink),
                      ),
                    ),
                  ),
                ),
                KIconButton(
                  icon: KIcons.caretLeft,
                  label: 'Previous month',
                  semanticsId: 'calendar-previous',
                  onPressed: () => _shift(-1),
                ),
                Transform.translate(
                  offset: const Offset(10, 0),
                  child: KIconButton(
                    icon: KIcons.caretRight,
                    label: 'Next month',
                    semanticsId: 'calendar-next',
                    onPressed: () => _shift(1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: KSpace.s6),
            if (_error)
              KErrorState(
                title: 'This month could not be loaded',
                text: 'Your days are still on this phone. Try again.',
                onRetry: _load,
              )
            else
              AnimatedOpacity(
                opacity: _days == null ? .4 : 1,
                duration: const Duration(milliseconds: 200),
                child: KCalendar(
                  month: _month,
                  selected: _selected,
                  today: today,
                  fractionOf: _fraction,
                  onSelect: (d) => setState(() => _selected = d),
                ),
              ),
          ],
        ),
        KCascade(
          revealKey: _selected,
          children: [
            KSectionHead(DateFormat('EEEE d', 'en').format(_selected)),
            const SizedBox(height: KSpace.s4),
            if (day == null || !day.hasConsumed)
              Text(
                _selected.isAfter(today)
                    ? 'This day has not happened yet.'
                    : 'Nothing logged on this day.',
                style: KType.callout.copyWith(color: k.ink2),
              )
            else ...[
              KStat(
                label: 'Eaten',
                value: KFormat.integer(day.caloriesTracked),
                sub: 'of ${KFormat.kcal(day.calorieGoal)}',
                over: day.caloriesTracked > day.calorieGoal,
                style: KType.numLg,
              ),
              const SizedBox(height: KSpace.s4),
              KMacroBar(
                name: 'Carbs',
                eaten: day.carbsTracked ?? 0,
                goal: day.carbsGoal ?? 0,
                macro: KMacro.carbs,
              ),
              const SizedBox(height: KSpace.s1),
              KMacroBar(
                name: 'Protein',
                eaten: day.proteinTracked ?? 0,
                goal: day.proteinGoal ?? 0,
                macro: KMacro.protein,
              ),
              const SizedBox(height: KSpace.s1),
              KMacroBar(
                name: 'Fat',
                eaten: day.fatTracked ?? 0,
                goal: day.fatGoal ?? 0,
                macro: KMacro.fat,
              ),
            ],
            const SizedBox(height: KSpace.s4),
            Align(
              alignment: Alignment.centerLeft,
              child: KButton.tonal(
                'Open day',
                semanticsId: 'calendar-open-day',
                onPressed: () => Navigator.of(context).pop(_selected),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
