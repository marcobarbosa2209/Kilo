import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/utils/bounds/validator.dart';
import 'package:opennutritracker/features/onboarding/domain/onboarding_draft.dart';
import 'package:opennutritracker/features/onboarding/presentation/your_goal_screen.dart';

/// First run, step 1 of 2: the body data the calorie goal is worked out from.
class AboutYouScreen extends StatefulWidget {
  final OnboardingDraft draft;

  const AboutYouScreen({super.key, required this.draft});

  @override
  State<AboutYouScreen> createState() => _AboutYouScreenState();
}

class _AboutYouScreenState extends State<AboutYouScreen> {
  static final _dateFormat = DateFormat('d MMM y', 'en_US');
  static const _levels = [
    (UserPALEntity.sedentary, 'Sedentary', 'Mostly sitting'),
    (UserPALEntity.lowActive, 'Lightly active', 'On your feet part of the day'),
    (UserPALEntity.active, 'Active', 'Training 3 to 5 times a week'),
    (
      UserPALEntity.veryActive,
      'Very active',
      'Hard training or physical work most days',
    ),
  ];

  OnboardingDraft get _draft => widget.draft;

  late final _birthday = TextEditingController(
    text: _draft.birthday == null ? '' : _dateFormat.format(_draft.birthday!),
  );
  late final _height = TextEditingController(
    text: _draft.heightCm == null ? '' : KFormat.decimal(_draft.heightCm!),
  );
  late final _weight = TextEditingController(
    text: _draft.weightKg == null ? '' : KFormat.decimal(_draft.weightKg!),
  );

  @override
  void dispose() {
    _birthday.dispose();
    _height.dispose();
    _weight.dispose();
    super.dispose();
  }

  Future<void> _pickBirthday() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final k = context.k;
    final first = ValueValidator.getFirstDate();
    final last = ValueValidator.getLastDate();
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
    var picked = day(
      ValueValidator.clampBirthday(
        _draft.birthday ?? ValueValidator.getInitialBirthdayDate(),
      ),
    );
    final result = await showKSheet<DateTime>(
      context: context,
      title: 'Date of birth',
      builder: (ctx) => SizedBox(
        height: KSpace.s16 * 3.5,
        child: CupertinoTheme(
          data: CupertinoThemeData(
            brightness: Theme.of(ctx).brightness,
            textTheme: CupertinoTextThemeData(
              dateTimePickerTextStyle: KType.body.copyWith(color: k.ink),
            ),
          ),
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.date,
            initialDateTime: picked,
            minimumDate: day(first),
            maximumDate: day(last),
            onDateTimeChanged: (d) => picked = day(d),
          ),
        ),
      ),
      primary: Builder(
        builder: (ctx) => KButton(
          'Set date',
          block: true,
          semanticsId: 'about-you-birthday-set',
          onPressed: () => Navigator.of(ctx).pop(picked),
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _draft.birthday = result;
      _birthday.text = _dateFormat.format(result);
    });
  }

  void _continue() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => YourGoalScreen(draft: _draft)),
    );
  }

  /// Shown once something is typed, so an empty field is not told off.
  String? _error(TextEditingController c, String? Function(double?) check) =>
      c.text.trim().isEmpty ? null : check(OnboardingDraft.parseNumber(c.text));

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final birthday = _draft.birthday;
    return KPage(
      topBar: const KTopBar(),
      actionBar: KActionBar(
        children: [
          KButton(
            'Continue',
            block: true,
            semanticsId: 'about-you-continue',
            onPressed: _draft.aboutYouValid ? _continue : null,
          ),
        ],
      ),
      children: [
        const KScreenTitle(
          'About you',
          label: 'Step 1 of 2. Used to work out your calorie goal.',
        ),
        KCascade(
          gap: KSpace.s6,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Sex', style: KType.label.copyWith(color: k.ink2)),
                const SizedBox(height: KSpace.s2),
                // ONT also stores non-binary with a calories profile; the
                // data layer still supports it, this screen offers two.
                KSegmented<UserGenderEntity>(
                  semanticsId: 'about-you-sex',
                  options: const [
                    (UserGenderEntity.female, 'Female'),
                    (UserGenderEntity.male, 'Male'),
                  ],
                  selected: _draft.gender,
                  onChanged: (g) => setState(() => _draft.gender = g),
                ),
              ],
            ),
            Semantics(
              button: true,
              identifier: 'about-you-birthday',
              label:
                  'Date of birth, '
                  '${birthday == null ? 'not set' : _dateFormat.format(birthday)}',
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _pickBirthday,
                child: AbsorbPointer(
                  child: KField(
                    label: 'Date of birth',
                    controller: _birthday,
                    hint: 'Select a date',
                    leadingIcon: KIcons.calendarBlank,
                    help:
                        birthday != null &&
                            OnboardingDraft.isUnderAdultAge(birthday)
                        ? 'Calories use adult equations, which are less '
                              'exact under 19.'
                        : null,
                  ),
                ),
              ),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: KField(
                    label: 'Height',
                    controller: _height,
                    numeric: true,
                    decimal: false,
                    unit: 'cm',
                    hint: '0',
                    semanticsId: 'about-you-height',
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    error: _error(_height, OnboardingDraft.heightError),
                    onChanged: (v) => setState(
                      () => _draft.heightCm = OnboardingDraft.parseNumber(v),
                    ),
                  ),
                ),
                const SizedBox(width: KSpace.s4),
                Expanded(
                  child: KField(
                    label: 'Weight',
                    controller: _weight,
                    numeric: true,
                    unit: 'kg',
                    hint: '0',
                    semanticsId: 'about-you-weight',
                    inputFormatters: [_decimalFormatter],
                    error: _error(_weight, OnboardingDraft.weightError),
                    onChanged: (v) => setState(
                      () => _draft.weightKg = OnboardingDraft.parseNumber(v),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        KCascade(
          children: [
            const KSectionHead('Activity level'),
            KList(
              children: [
                for (final (pal, title, sub) in _levels)
                  KRow(
                    title: title,
                    sub: sub,
                    semanticsId: 'about-you-activity-${pal.name}',
                    semanticsLabel:
                        '$title, $sub${_draft.pal == pal ? ', selected' : ''}',
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _draft.pal = pal);
                    },
                    trailing: AnimatedOpacity(
                      opacity: _draft.pal == pal ? 1 : 0,
                      duration: context.reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 150),
                      child: Icon(KIcons.check, size: 24, color: k.ink),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// One decimal place, point or comma.
  static final _decimalFormatter = FilteringTextInputFormatter.allow(
    RegExp(r'^\d{0,3}([.,]\d?)?'),
  );
}
