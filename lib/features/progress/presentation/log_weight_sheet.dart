import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_weight_log_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/delete_weight_log_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/progress/presentation/progress_ui.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';

/// Opens the Log weight sheet. Saves optimistically: the sheet closes, the
/// write runs in the background, and a toast offers Undo (or says it failed).
Future<void> showLogWeightSheet(BuildContext context) async {
  final messenger = context;
  final result = await showKSheet<_Saved>(
    context: context,
    title: 'Log weight',
    builder: (_) => const _LogWeightBody(),
  );
  if (result == null || !messenger.mounted) return;
  await _save(messenger, result);
}

class _Saved {
  final DateTime day;
  final double kg;
  final String? photoPath;
  const _Saved(this.day, this.kg, this.photoPath);
}

Future<void> _save(BuildContext context, _Saved s) async {
  final add = locator<AddWeightLogUsecase>();
  final entry = WeightLogEntity(date: s.day, weightKg: s.kg);
  try {
    await add.addEntry(entry);
    if (s.photoPath != null) {
      await ProgressUi.addPhoto(s.photoPath!, s.day, weightKg: s.kg);
    }
    locator<TodayCubit>().load();
  } catch (_) {
    if (context.mounted) {
      showKToast(
        context,
        'Weight not saved',
        actionLabel: 'Try again',
        onAction: () => _save(context, s),
      );
    }
    return;
  }
  if (!context.mounted) return;
  showKToast(
    context,
    'Weight saved',
    actionLabel: 'Undo',
    onAction: () async {
      await locator<DeleteWeightLogUsecase>().deleteEntry(entry);
      locator<TodayCubit>().load();
    },
  );
}

class _LogWeightBody extends StatefulWidget {
  const _LogWeightBody();

  @override
  State<_LogWeightBody> createState() => _LogWeightBodyState();
}

class _LogWeightBodyState extends State<_LogWeightBody> {
  static const _fallbackKg = 70.0;
  double? _kg;
  bool _error = false;
  bool _editing = false;
  DateTime _day = ProgressUi.dateOnly(DateTime.now());
  String? _photoPath;
  String? _photoError;
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final all = await locator<GetWeightLogUsecase>().getAllEntries()
        ..sort((a, b) => a.date.compareTo(b.date));
      double? kg = all.isEmpty ? null : all.last.weightKg;
      if (kg == null) {
        final user = await locator<GetUserUsecase>().getUserData();
        kg = user.weightKG;
      }
      if (!mounted) return;
      setState(() => _kg = _round(kg ?? _fallbackKg));
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  static double _round(double v) => (v * 10).round() / 10;

  void _commitText() {
    final v = double.tryParse(_controller.text.replaceAll(',', '.'));
    setState(() {
      if (v != null && v >= 20 && v <= 400) _kg = _round(v);
      _editing = false;
    });
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() => _day = ProgressUi.dateOnly(picked));
    }
  }

  Future<void> _pickPhoto() async {
    try {
      final path = await ProgressUi.pickPath(context);
      if (path != null && mounted) {
        setState(() {
          _photoPath = path;
          _photoError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _photoError =
              'The camera or library is not available. '
              'Allow it in Settings.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    if (_error) {
      return KErrorState(
        title: 'Your last weight could not be read',
        text: 'Nothing was changed. Try again.',
        onRetry: _load,
      );
    }
    final kg = _kg;
    if (kg == null) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KSkeleton(height: KSize.controlH, radius: KRadius.md),
          SizedBox(height: KSpace.s4),
          KSkeleton(height: KSize.controlH, radius: KRadius.md),
        ],
      );
    }
    return KCascade(
      gap: KSpace.s4,
      children: [
        if (_editing)
          KField(
            controller: _controller,
            numeric: true,
            unit: 'kg',
            autofocus: true,
            semanticsId: 'log-weight-field',
            onSubmitted: (_) => _commitText(),
          )
        else
          KStepper(
            value: kg,
            step: 0.1,
            min: 20,
            max: 400,
            unit: 'kg',
            noun: 'weight, 0.1 kg',
            semanticsId: 'log-weight-stepper',
            onChanged: (v) => setState(() => _kg = _round(v.toDouble())),
            onTapValue: () {
              _controller.text = KFormat.decimal(kg);
              setState(() => _editing = true);
            },
          ),
        KRow(
          title: 'Date',
          trailing: Text(
            ProgressUi.dayLong(_day),
            style: KType.body.copyWith(color: k.ink2),
          ),
          chevron: true,
          semanticsId: 'log-weight-date',
          onTap: _pickDay,
        ),
        if (_photoPath != null)
          KRow(
            lead: const KLeadIcon(KIcons.camera),
            title: 'Photo added',
            sub: 'Saved with this weight',
            trailing: KButton.ghost(
              'Remove',
              small: true,
              semanticsId: 'log-weight-photo-remove',
              onPressed: () => setState(() => _photoPath = null),
            ),
          )
        else
          KButton.tonal(
            'Add photo',
            icon: KIcons.camera,
            block: true,
            semanticsId: 'log-weight-add-photo',
            onPressed: _pickPhoto,
          ),
        if (_photoError != null)
          Text(_photoError!, style: KType.callout.copyWith(color: k.over)),
        KButton(
          'Save weight',
          block: true,
          semanticsId: 'log-weight-save',
          onPressed: () {
            if (_editing) _commitText();
            Navigator.of(context).pop(_Saved(_day, _kg!, _photoPath));
          },
        ),
      ],
    );
  }
}
