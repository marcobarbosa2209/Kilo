import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/physical_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/usecase/delete_user_activity_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_physical_activity_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/log_user_activity_usecase.dart';
import 'package:opennutritracker/core/utils/calc/met_calc.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';

/// The five activities offered as chips, by ONT compendium code.
const _quickCodes = <(String, String)>[
  ('12150', 'Running'),
  ('01015', 'Cycling'),
  ('02080', 'Rowing'),
  ('17160', 'Walking'),
  ('18350', 'Swimming'),
];

/// Kilo: log a cardio session through ONT's activity usecases. A logged
/// session never changes the calorie goal.
Future<void> showCardioSheet(BuildContext context) => showKSheet<void>(
  context: context,
  title: 'Log cardio',
  builder: (_) => const _CardioForm(),
);

class _CardioForm extends StatefulWidget {
  const _CardioForm();

  @override
  State<_CardioForm> createState() => _CardioFormState();
}

class _CardioFormState extends State<_CardioForm> {
  final _duration = TextEditingController(text: '30');
  final _distance = TextEditingController();
  List<PhysicalActivityEntity> _all = const [];
  PhysicalActivityEntity? _selected;
  UserEntity? _user;
  bool _loadFailed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _duration.dispose();
    _distance.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final all = await locator<GetPhysicalActivityUsecase>()
          .getAllPhysicalActivities();
      final user = await locator<GetUserUsecase>().getUserData();
      if (!mounted) return;
      setState(() {
        _all = all;
        _user = user;
        _loadFailed = false;
        _selected = all
            .where((a) => a.code == _quickCodes.first.$1)
            .firstOrNull;
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  double? get _minutes {
    final v = double.tryParse(_duration.text.trim().replaceAll(',', '.'));
    return v == null || v <= 0 ? null : v;
  }

  /// Null when empty (optional); -1 when present but not a number.
  double? get _km {
    final raw = _distance.text.trim().replaceAll(',', '.');
    if (raw.isEmpty) return null;
    final v = double.tryParse(raw);
    return v == null || v < 0 ? -1 : v;
  }

  bool get _distanceBad => _km != null && _km! < 0;

  double? get _kcal {
    final user = _user;
    final a = _selected;
    final m = _minutes;
    if (user == null || a == null || m == null) return null;
    return METCalc.getTotalBurnedKcal(user, a, m);
  }

  bool get _valid => _selected != null && _minutes != null && !_distanceBad;

  Future<void> _more() async {
    final picked = await showKSheet<PhysicalActivityEntity>(
      context: context,
      title: 'More activities',
      builder: (_) => _ActivityPicker(all: _all),
    );
    if (picked != null && mounted) setState(() => _selected = picked);
  }

  Future<void> _save() async {
    final activity = _selected;
    final minutes = _minutes;
    final kcal = _kcal;
    if (!_valid || _saving || activity == null || minutes == null) return;
    setState(() => _saving = true);
    final navigator = Navigator.of(context);
    final toastContext = navigator.context;
    final now = DateTime.now();
    final entity = UserActivityEntity(
      IdGenerator.getUniqueID(),
      minutes,
      kcal ?? 0,
      now,
      activity,
      distanceKm: _km,
    );
    navigator.pop();
    try {
      await locator<LogUserActivityUsecase>().logActivity(
        entity,
        day: DateTime(now.year, now.month, now.day),
      );
      locator<TodayCubit>().load();
      // The navigator's context outlives the popped screen.
      // ignore: use_build_context_synchronously
      showKToast(
        // ignore: use_build_context_synchronously
        toastContext,
        'Cardio saved',
        actionLabel: 'Undo',
        onAction: () async {
          await locator<DeleteUserActivityUsecase>().deleteUserActivity(entity);
          locator<TodayCubit>().load();
        },
      );
    } catch (_) {
      // The navigator's context outlives the popped screen.
      // ignore: use_build_context_synchronously
      showKToast(toastContext, 'Cardio could not be saved. Try again.');
    }
  }

  String _name(PhysicalActivityEntity a) => a.getName(context);

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    if (_loadFailed) {
      return KErrorState(
        title: 'Activities could not be loaded',
        text: 'Your data was not changed. Try again.',
        onRetry: _load,
      );
    }
    final quick = <PhysicalActivityEntity?>[
      for (final q in _quickCodes)
        _all.where((a) => a.code == q.$1).firstOrNull,
    ];
    final selected = _selected;
    final extra =
        selected != null && !_quickCodes.any((q) => q.$1 == selected.code);
    final kcal = _kcal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: KSpace.s2),
        if (_all.isEmpty)
          const Row(
            children: [
              KSkeleton(width: 90, height: 40, radius: KRadius.full),
              SizedBox(width: KSpace.s2),
              KSkeleton(width: 90, height: 40, radius: KRadius.full),
              SizedBox(width: KSpace.s2),
              KSkeleton(width: 90, height: 40, radius: KRadius.full),
            ],
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (extra)
                  Padding(
                    padding: const EdgeInsets.only(right: KSpace.s2),
                    child: KChip(
                      label: _name(selected),
                      selected: true,
                      onChanged: (_) {},
                    ),
                  ),
                for (var i = 0; i < _quickCodes.length; i++)
                  if (quick[i] != null)
                    Padding(
                      padding: const EdgeInsets.only(right: KSpace.s2),
                      child: KChip(
                        label: _quickCodes[i].$2,
                        selected: selected?.code == quick[i]!.code,
                        onChanged: (_) => setState(() => _selected = quick[i]),
                      ),
                    ),
                KChip(
                  label: 'More',
                  selected: false,
                  icon: KIcons.magnifyingGlass,
                  onChanged: (_) => _more(),
                ),
              ],
            ),
          ),
        const SizedBox(height: KSpace.s3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: KField(
                label: 'Duration',
                controller: _duration,
                unit: 'min',
                numeric: true,
                decimal: false,
                semanticsId: 'cardio-duration',
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: KSpace.s3),
            Expanded(
              child: KField(
                label: 'Distance (optional)',
                controller: _distance,
                unit: 'km',
                numeric: true,
                semanticsId: 'cardio-distance',
                error: _distanceBad ? 'Enter km, like 5.2' : null,
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: KSpace.s4),
        if (kcal != null)
          Padding(
            padding: const EdgeInsets.only(bottom: KSpace.s2),
            child: Text(
              'About ${KFormat.kcal(kcal)} burned',
              style: KType.body.copyWith(color: k.ink),
            ),
          ),
        Text(
          'Saved to your training history. It does not change your calorie '
          'goal.',
          style: KType.callout.copyWith(
            fontWeight: FontWeight.w400,
            color: k.ink2,
          ),
        ),
        const SizedBox(height: KSpace.s5),
        KButton(
          'Save cardio',
          block: true,
          semanticsId: 'cardio-save',
          onPressed: _valid && !_saving ? _save : null,
        ),
      ],
    );
  }
}

/// ONT's full bundled activity list, searchable by name.
class _ActivityPicker extends StatefulWidget {
  final List<PhysicalActivityEntity> all;

  const _ActivityPicker({required this.all});

  @override
  State<_ActivityPicker> createState() => _ActivityPickerState();
}

class _ActivityPickerState extends State<_ActivityPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final named = [for (final a in widget.all) (a, a.getName(context))]
      ..sort((x, y) => x.$2.compareTo(y.$2));
    final q = _query.trim().toLowerCase();
    final shown = [
      for (final n in named)
        if (q.isEmpty || n.$2.toLowerCase().contains(q)) n,
    ];
    final height = MediaQuery.sizeOf(context).height * 0.5;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: KSpace.s2),
        KField(
          hint: 'Search activities',
          leadingIcon: KIcons.magnifyingGlass,
          semanticsId: 'cardio-search',
          onChanged: (v) => setState(() => _query = v),
        ),
        const SizedBox(height: KSpace.s2),
        SizedBox(
          height: height,
          child: shown.isEmpty
              ? const KEmptyState(
                  title: 'No activity found',
                  text: 'Try another word, like run or swim.',
                )
              : ListView.separated(
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => Container(
                    height: KLayout.hairline,
                    color: context.k.line,
                  ),
                  itemBuilder: (ctx, i) => KRow(
                    title: shown[i].$2,
                    sub: shown[i].$1.getDescription(ctx),
                    semanticsId: 'cardio-activity-${shown[i].$1.code}',
                    onTap: () => Navigator.of(ctx).pop(shown[i].$1),
                  ),
                ),
        ),
      ],
    );
  }
}
