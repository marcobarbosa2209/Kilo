import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/you/domain/nutrients.dart';
import 'package:opennutritracker/features/you/domain/nutrients_service.dart';

/// Kilo: the daily goal of each nutrient. Saved to today and carried
/// forward to later days (see [NutrientsService]).
class NutrientGoalsScreen extends StatefulWidget {
  const NutrientGoalsScreen({super.key});

  @override
  State<NutrientGoalsScreen> createState() => _NutrientGoalsScreenState();
}

class _NutrientGoalsScreenState extends State<NutrientGoalsScreen> {
  final _service = locator<NutrientsService>();
  final _controllers = {
    for (final n in Nutrient.values) n: TextEditingController(),
  };
  final _edited = <Nutrient>{};
  Map<Nutrient, double?> _explicit = {};
  Map<Nutrient, double> _recommended = {};
  bool _loading = true;
  bool _failed = false;
  bool _saving = false;
  bool _reset = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  static String _text(double v) => v == v.roundToDouble()
      ? v.round().toString()
      : double.parse(v.toStringAsFixed(2)).toString();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final explicit = await _service.explicitGoals();
      final recommended = await _service.recommended();
      if (!mounted) return;
      setState(() {
        _explicit = explicit;
        _recommended = recommended;
        _loading = false;
      });
      _fill();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _fill() {
    _edited.clear();
    for (final n in Nutrient.values) {
      _controllers[n]!.text = _text(
        n.toDisplay(_explicit[n] ?? _recommended[n]!),
      );
    }
  }

  void _resetToRecommended() {
    setState(() {
      _explicit = {for (final n in Nutrient.values) n: null};
      _reset = true;
    });
    _fill();
    showKToast(context, 'Recommended goals restored. Save goals to keep them.');
  }

  Future<void> _save() async {
    final goals = Map<Nutrient, double?>.of(_explicit);
    for (final n in _edited) {
      final shown = double.tryParse(
        _controllers[n]!.text.trim().replaceAll(',', '.'),
      );
      goals[n] = shown == null || shown <= 0 ? null : n.fromDisplay(shown);
    }
    setState(() => _saving = true);
    try {
      await _service.saveGoals(goals);
      if (!mounted) return;
      showKToast(context, 'Goals saved');
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showKToast(context, 'Goals not saved. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSave = !_loading && !_failed && !_saving;
    return KPage(
      topBar: const KTopBar(),
      gap: KSpace.s6,
      actionBar: KActionBar(
        children: [
          KButton(
            'Save goals',
            block: true,
            semanticsId: 'nutrient-goals-save',
            onPressed: canSave && (_edited.isNotEmpty || _reset) ? _save : null,
          ),
        ],
      ),
      children: [
        const KScreenTitle(
          'Nutrient goals',
          label: 'Your daily goal for each nutrient.',
        ),
        KLoadSwitch(
          loading: _loading,
          skeleton: const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KSkeleton(height: KSize.controlH, radius: KRadius.md),
              SizedBox(height: KSpace.s4),
              KSkeleton(height: KSize.controlH, radius: KRadius.md),
              SizedBox(height: KSpace.s4),
              KSkeleton(height: KSize.controlH, radius: KRadius.md),
            ],
          ),
          child: _failed
              ? KErrorState(
                  title: 'Goals did not load',
                  text: 'Check that the app data is available, then try again.',
                  onRetry: _load,
                )
              : KCascade(
                  gap: KSpace.s4,
                  children: [
                    for (final n in Nutrient.values)
                      KField(
                        label: n.label,
                        controller: _controllers[n],
                        unit: n.displayUnit,
                        numeric: true,
                        semanticsId: 'nutrient-goal-${n.key}',
                        help: n.isLimit ? 'A limit: stay under it.' : null,
                        onChanged: (_) => setState(() => _edited.add(n)),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: KButton.ghost(
                        'Reset to the recommended',
                        semanticsId: 'nutrient-goals-reset',
                        onPressed: _resetToRecommended,
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
