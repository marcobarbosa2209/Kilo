import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/goals/domain/goals_service.dart';

/// Kilo: Body, the inputs of the calorie goal (sex, date of birth, height,
/// weight, activity level). Saving shows the goal that results.
class BodyScreen extends StatefulWidget {
  const BodyScreen({super.key});

  @override
  State<BodyScreen> createState() => _BodyScreenState();
}

class _BodyScreenState extends State<BodyScreen> {
  static const _activity = <UserPALEntity, (String, String)>{
    UserPALEntity.sedentary: ('Sedentary', 'Mostly sitting'),
    UserPALEntity.lowActive: ('Lightly active', 'On your feet part of the day'),
    UserPALEntity.active: ('Active', 'Training 3 to 5 times a week'),
    UserPALEntity.veryActive: (
      'Very active',
      'Hard training or physical work most days',
    ),
  };

  final _goals = locator<GoalsService>();
  final _height = TextEditingController();
  final _weight = TextEditingController();
  UserEntity? _user;
  UserGenderEntity _gender = UserGenderEntity.female;
  UserPALEntity _pal = UserPALEntity.sedentary;
  DateTime _birthday = DateTime(1990);
  bool _loading = true;
  bool _failed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _height.dispose();
    _weight.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final snap = await _goals.load();
      if (!mounted) return;
      final u = snap.user;
      setState(() {
        _user = u;
        _gender = u.gender;
        _pal = u.pal;
        _birthday = u.birthday;
        _height.text = KFormat.decimal(u.heightCM);
        _weight.text = KFormat.decimal(u.weightKG);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  double? _num(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  String? get _heightError {
    final v = _num(_height);
    return v == null || v < 100 || v > 250
        ? 'Enter a height between 100 and 250 cm.'
        : null;
  }

  String? get _weightError {
    final v = _num(_weight);
    return v == null || v < 20 || v > 400
        ? 'Enter a weight between 20 and 400 kg.'
        : null;
  }

  bool get _valid => _heightError == null && _weightError == null;

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthday,
      firstDate: DateTime(now.year - 110),
      lastDate: DateTime(now.year - 10, now.month, now.day),
    );
    if (picked != null && mounted) setState(() => _birthday = picked);
  }

  Future<void> _save() async {
    final old = _user;
    if (old == null || !_valid) return;
    setState(() => _saving = true);
    try {
      await _goals.saveUser(
        UserEntity(
          birthday: _birthday,
          heightCM: _num(_height)!,
          weightKG: _num(_weight)!,
          gender: _gender,
          goal: old.goal,
          pal: _pal,
          weeklyWeightGoalKg: old.weeklyWeightGoalKg,
          caloriesProfile: old.caloriesProfile,
          targetWeightKg: old.targetWeightKg,
          caloriesTaperEnabled: old.caloriesTaperEnabled,
        ),
      );
      final now = await _goals.load();
      if (!mounted) return;
      showKToast(context, 'Goal now ${KFormat.kcal(now.kcalGoal)}');
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showKToast(context, 'Body not saved. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return KPage(
      topBar: const KTopBar(),
      gap: KSpace.s6,
      actionBar: KActionBar(
        children: [
          KButton(
            'Save body',
            block: true,
            semanticsId: 'body-save',
            onPressed: !_loading && !_failed && _valid && !_saving
                ? _save
                : null,
          ),
        ],
      ),
      children: [
        const KScreenTitle(
          'Body',
          label: 'Height, activity level, date of birth.',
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
              KSkeletonRow(lead: false),
              KSkeletonRow(lead: false),
            ],
          ),
          child: _failed
              ? KErrorState(
                  title: 'Body did not load',
                  text: 'Check that the app data is available, then try again.',
                  onRetry: _load,
                )
              : KCascade(
                  gap: KSpace.s5,
                  children: [
                    KSegmented<UserGenderEntity>(
                      semanticsId: 'body-sex',
                      options: [
                        (UserGenderEntity.female, 'Female'),
                        (UserGenderEntity.male, 'Male'),
                        if (_user?.gender == UserGenderEntity.nonBinary)
                          (UserGenderEntity.nonBinary, 'Non-binary'),
                      ],
                      selected: _gender,
                      onChanged: (v) => setState(() => _gender = v),
                    ),
                    KList(
                      topRule: true,
                      children: [
                        KRow(
                          title: 'Date of birth',
                          semanticsId: 'body-birthday',
                          trailing: KRowValue(
                            DateFormat('d MMM yyyy', 'en').format(_birthday),
                          ),
                          onTap: _pickBirthday,
                        ),
                      ],
                    ),
                    KField(
                      label: 'Height',
                      controller: _height,
                      unit: 'cm',
                      numeric: true,
                      semanticsId: 'body-height',
                      error: _heightError,
                      onChanged: (_) => setState(() {}),
                    ),
                    KField(
                      label: 'Weight',
                      controller: _weight,
                      unit: 'kg',
                      numeric: true,
                      semanticsId: 'body-weight',
                      error: _weightError,
                      onChanged: (_) => setState(() {}),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const KSectionHead('Activity level'),
                        KList(
                          children: [
                            for (final e in _activity.entries)
                              KRow(
                                title: e.value.$1,
                                sub: e.value.$2,
                                semanticsId: 'body-activity-${e.key.name}',
                                onTap: () => setState(() => _pal = e.key),
                                trailing: _pal == e.key
                                    ? Icon(KIcons.check, size: 24, color: k.ink)
                                    : null,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}
