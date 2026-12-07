import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/you/domain/nutrients.dart';
import 'package:opennutritracker/features/you/domain/nutrients_service.dart';
import 'package:opennutritracker/features/you/presentation/you_routes.dart';

/// Kilo: fibre, sugar, saturated fat and micronutrients for a day or a week
/// against their goals. Only nutrients present in the logged foods count.
class NutrientsScreen extends StatefulWidget {
  final DateTime? day;

  const NutrientsScreen({super.key, this.day});

  @override
  State<NutrientsScreen> createState() => _NutrientsScreenState();
}

class _NutrientsScreenState extends State<NutrientsScreen> {
  final _service = locator<NutrientsService>();
  bool _weekly = false;
  bool _loading = true;
  bool _failed = false;
  NutrientsSnapshot? _data;
  int _token = 0;

  DateTime get _day => NutrientsService.dateOnly(widget.day ?? DateTime.now());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final token = ++_token;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final data = await _service.load(_day, weekly: _weekly);
      if (!mounted || token != _token) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || token != _token) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Future<void> _editGoals() async {
    await YouRoutes.nutrientGoals(context);
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return KPage(
      topBar: KTopBar(
        action: KButton.ghost(
          'Edit goals',
          semanticsId: 'nutrients-edit-goals',
          onPressed: _editGoals,
        ),
      ),
      gap: KSpace.s6,
      children: [
        const KScreenTitle('Nutrients'),
        KSegmented<bool>(
          semanticsId: 'nutrients-range',
          options: const [(false, 'Day'), (true, 'Week')],
          selected: _weekly,
          onChanged: (v) {
            if (v == _weekly) return;
            setState(() => _weekly = v);
            _load();
          },
        ),
        KLoadSwitch(
          loading: _loading && _data == null,
          skeleton: const _NutrientsSkeleton(),
          child: _failed
              ? KErrorState(
                  title: 'Nutrients did not load',
                  text: 'Check that the diary is available, then try again.',
                  onRetry: _load,
                )
              : _content(k),
        ),
      ],
    );
  }

  Widget _content(KiloColors k) {
    final data = _data;
    if (data == null) return const SizedBox.shrink();
    final rows = [
      for (final n in Nutrient.values)
        if (data.totals.has(n))
          _NutrientRow(
            nutrient: n,
            eaten: n.toDisplay(data.totals.of(n)!),
            goal: n.toDisplay(data.goals[n]!),
          ),
    ];
    return KCascade(
      revealKey: '$_weekly-${rows.length}',
      children: [
        if (rows.isEmpty)
          const KEmptyState(
            title: 'No nutrients yet',
            text:
                'Foods you log with nutrient values show up here against '
                'their goals.',
          )
        else
          ...rows,
        Padding(
          padding: const EdgeInsets.only(top: KSpace.s4),
          child: Text(
            _weekly
                ? 'Daily average over the last 7 days. Only nutrients '
                      'present in the foods you logged are counted.'
                : 'Only nutrients present in the foods you logged are '
                      'counted.',
            style: KType.callout.copyWith(color: k.ink2),
          ),
        ),
      ],
    );
  }
}

/// Label left, figure right on one line, bar below.
class _NutrientRow extends StatelessWidget {
  final Nutrient nutrient;
  final double eaten;
  final double goal;

  const _NutrientRow({
    required this.nutrient,
    required this.eaten,
    required this.goal,
  });

  static String _fmt(double v) => v < 10 && v != v.roundToDouble()
      ? KFormat.decimal(v)
      : KFormat.integer(v);

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final over = goal > 0 && eaten > goal;
    final frac = goal <= 0 ? 0.0 : (eaten / goal).clamp(0.0, 1.0);
    final unit = nutrient.displayUnit;
    return Semantics(
      identifier: 'nutrient-${nutrient.key}',
      label:
          '${nutrient.label} ${_fmt(eaten)} of ${_fmt(goal)} $unit'
          '${over ? ', over' : ''}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: KSpace.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    nutrient.label,
                    style: KType.body.copyWith(color: k.ink),
                  ),
                ),
                KOver(
                  value: _fmt(eaten),
                  of: '${_fmt(goal)} $unit',
                  over: over,
                ),
              ],
            ),
            const SizedBox(height: KSpace.s2),
            ClipRRect(
              borderRadius: BorderRadius.circular(KRadius.full),
              child: Container(
                height: KSize.barH,
                color: k.track,
                alignment: Alignment.centerLeft,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: frac),
                  duration: context.reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 500),
                  curve: KMotion.growCurve,
                  builder: (_, v, _) => FractionallySizedBox(
                    widthFactor: v,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: over ? k.over : k.accent,
                        borderRadius: BorderRadius.circular(KRadius.full),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NutrientsSkeleton extends StatelessWidget {
  const _NutrientsSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 6; i++)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: KSpace.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    KSkeleton.line(width: 110),
                    KSkeleton.line(width: 64),
                  ],
                ),
                SizedBox(height: KSpace.s2),
                KSkeleton(height: KSize.barH, radius: KRadius.full),
              ],
            ),
          ),
      ],
    );
  }
}
