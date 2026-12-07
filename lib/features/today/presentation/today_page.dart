import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/features/progress/data/progress_photo_repository.dart';
import 'package:opennutritracker/features/progress/presentation/photos_screen.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/log_food/domain/food_amount.dart';
import 'package:opennutritracker/features/log_food/presentation/kilo_food_routes.dart';
import 'package:opennutritracker/features/log_food/presentation/saved_meal_sheets.dart';
import 'package:opennutritracker/features/log_food/presentation/meal_actions_sheet.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';
import 'package:opennutritracker/features/today/presentation/calendar_screen.dart';
import 'package:opennutritracker/features/today/presentation/customise_today_screen.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/presentation/bloc/active_workout_cubit.dart';
import 'package:opennutritracker/features/train/presentation/train_routes.dart';
import 'package:opennutritracker/features/train/presentation/train_ui.dart';
import 'package:opennutritracker/features/you/presentation/you_routes.dart';

/// Kilo: the Today tab. The day at a glance and where most logging starts.
class TodayPage extends StatefulWidget {
  /// Switches the shell to the Progress tab (the Weight row).
  final VoidCallback? onOpenProgress;

  const TodayPage({super.key, this.onOpenProgress});

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  final _cubit = locator<TodayCubit>();

  @override
  void initState() {
    super.initState();
    if (_cubit.state.data == null) _cubit.load();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<TodayCubit, TodayState>(
      bloc: _cubit,
      listenWhen: (a, b) => b.failure != null && a.failure != b.failure,
      listener: (context, state) => showKToast(context, state.failure!),
      builder: (context, state) {
        final data = state.data;
        if (state.status == TodayStatus.error) {
          return KPage(
            children: [
              _Header(day: state.selectedDay, data: null, cubit: _cubit),
              KErrorState(
                title: 'Today could not be loaded',
                text:
                    'Your data is on this phone and was not changed. '
                    'Try again; if it keeps failing, restart Kilo.',
                onRetry: _cubit.load,
              ),
            ],
          );
        }
        return KPage(
          onRefresh: _cubit.load,
          bottomPadding: KSpace.s10,
          children: [
            _Header(day: state.selectedDay, data: data, cubit: _cubit),
            KLoadSwitch(
              loading: data == null,
              skeleton: const _TodaySkeleton(),
              child: data == null
                  ? const SizedBox.shrink()
                  : _TodayBody(
                      key: ValueKey(data.day),
                      data: data,
                      cubit: _cubit,
                      onOpenProgress: widget.onOpenProgress,
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  final DateTime day;
  final TodayData? data;
  final TodayCubit cubit;

  const _Header({required this.day, required this.data, required this.cubit});

  String _title(DateTime today) {
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff == -1) return 'Tomorrow';
    return DateFormat('EEEE', 'en').format(day);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final today = cubit.today;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: 'Open calendar',
                identifier: 'today-open-calendar',
                child: KPressable(
                  onTap: () => _openCalendar(context),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              _title(today),
                              style: KType.titleLg.copyWith(color: k.ink),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(KIcons.caretDown, size: 24, color: k.ink),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        DateFormat('EEEE d MMMM', 'en').format(day),
                        style: KType.label.copyWith(color: k.ink2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: KSpace.s3),
            KAvatar(
              initials: data?.initials ?? '',
              image: data?.profileImagePath == null
                  ? null
                  : FileImage(File(data!.profileImagePath!)),
              label:
                  'Switch profile. Current profile: '
                  '${data?.profileName ?? ''}',
              onPressed: () => YouRoutes.profiles(context),
            ),
          ],
        ),
        const SizedBox(height: KSpace.s4),
        KWeekStrip(
          selected: day,
          today: today,
          fractionOf: (d) => data?.weekFractions[TodayCubit.dateOnly(d)] ?? 0,
          onSelect: cubit.selectDay,
        ),
      ],
    );
  }

  Future<void> _openCalendar(BuildContext context) async {
    final picked = await Navigator.of(context).push<DateTime>(
      MaterialPageRoute(builder: (_) => CalendarScreen(selected: day)),
    );
    if (picked != null) cubit.selectDay(picked);
  }
}

class _TodayBody extends StatelessWidget {
  final TodayData data;
  final TodayCubit cubit;
  final VoidCallback? onOpenProgress;

  const _TodayBody({
    super.key,
    required this.data,
    required this.cubit,
    this.onOpenProgress,
  });

  @override
  Widget build(BuildContext context) {
    final sections = <Widget>[];
    for (final id in data.sectionOrder) {
      if (!data.isVisible(id)) continue;
      final w = switch (id) {
        'calories' => _CaloriesSection(data: data),
        'meals' => _MealsSection(data: data),
        'water' => _WaterSection(data: data, cubit: cubit),
        'nutrients' || 'weight' => null,
        'training' =>
          _TrainingSection.hasContent()
              ? _TrainingSection(key: const ValueKey('training'))
              : null,
        'note' => _NoteSection(data: data, cubit: cubit),
        'photos' => const _PhotosSection(key: ValueKey('photos')),
        _ => null,
      };
      if (id == 'nutrients' || id == 'weight') {
        // Nutrients and Weight share one hairline list, as in the design;
        // it sits where the first of the two is in the order.
        if (sections.any((s) => s is _NutrientsWeight)) continue;
        sections.add(
          _NutrientsWeight(
            data: data,
            showNutrients: data.isVisible('nutrients'),
            showWeight: data.isVisible('weight'),
            onOpenProgress: onOpenProgress,
          ),
        );
        continue;
      }
      if (w != null) sections.add(w);
    }
    sections.add(
      Align(
        alignment: Alignment.centerLeft,
        child: Transform.translate(
          offset: const Offset(-KSpace.s3, 0),
          child: KButton.ghost(
            'Customise Today',
            icon: KIcons.slidersHorizontal,
            semanticsId: 'today-customise',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CustomiseTodayScreen()),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: KLayout.section),
      child: KCascade(gap: KLayout.section, children: sections),
    );
  }
}

class _CaloriesSection extends StatelessWidget {
  final TodayData data;

  const _CaloriesSection({required this.data});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final over = data.left < 0;
    final fraction = data.kcalGoal <= 0 ? 0.0 : data.eaten / data.kcalGoal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                label:
                    '${over ? 'Calories over' : 'Calories left'} '
                    '${KFormat.integer(data.left.abs())}, of '
                    '${KFormat.kcal(data.kcalGoal)}',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      over ? 'Calories over' : 'Calories left',
                      style: KType.callout.copyWith(color: k.ink2),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: KAnimatedNumber(
                        value: data.left.abs(),
                        style: KType.numHero.copyWith(
                          color: over ? k.over : k.ink,
                        ),
                      ),
                    ),
                    Text(
                      'of ${KFormat.kcal(data.kcalGoal)}',
                      style: KType.callout.copyWith(color: k.ink2),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: KSpace.s4),
            KRing(
              fraction: fraction,
              value: KFormat.integer(data.eaten),
              unit: 'eaten',
              semanticsLabel: '${(fraction * 100).round()} percent eaten',
            ),
          ],
        ),
        const SizedBox(height: KSpace.s5),
        KMacroBar(
          name: 'Carbs',
          eaten: data.carbs,
          goal: data.carbsGoal,
          macro: KMacro.carbs,
        ),
        const SizedBox(height: KSpace.s1),
        KMacroBar(
          name: 'Protein',
          eaten: data.protein,
          goal: data.proteinGoal,
          macro: KMacro.protein,
        ),
        const SizedBox(height: KSpace.s1),
        KMacroBar(
          name: 'Fat',
          eaten: data.fat,
          goal: data.fatGoal,
          macro: KMacro.fat,
        ),
      ],
    );
  }
}

class _MealsSection extends StatelessWidget {
  final TodayData data;

  const _MealsSection({required this.data});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      identifier: 'today-meals',
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < data.meals.length; i++) ...[
            if (i > 0) const SizedBox(height: KSpace.s6),
            _MealBlock(meal: data.meals[i], data: data),
          ],
        ],
      ),
    );
  }
}

class _MealBlock extends StatelessWidget {
  final TodayMeal meal;
  final TodayData data;

  const _MealBlock({required this.meal, required this.data});

  @override
  Widget build(BuildContext context) {
    final empty = meal.intakes.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KMealHeader(
          name: meal.slot.name,
          carbs: meal.carbs,
          protein: meal.protein,
          fat: meal.fat,
          kcal: meal.kcal,
          goalKcal: meal.kcalGoal,
          empty: empty,
          onAdd: () =>
              KiloFoodRoutes.addFood(context, slot: meal.slot, day: data.day),
          onOptions: () => showMealActions(
            context,
            slot: meal.slot,
            intakes: meal.intakes,
            day: data.day,
            slots: data.meals.map((m) => m.slot).toList(),
            onRenameOrReorder: () => showKToast(
              context,
              'Renaming meals arrives with Goals and meals.',
            ),
            onSaveAsMeal: (intakes) => showSaveMealSheet(
              context,
              slot: meal.slot,
              day: data.day,
              intakes: intakes,
            ),
          ),
        ),
        AnimatedSize(
          duration: context.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: empty
              ? const SizedBox(width: double.infinity)
              : KList(
                  children: [
                    for (final intake in meal.intakes)
                      _FoodRow(
                        key: ValueKey(intake.id),
                        intake: intake,
                        showPhoto: data.showFoodPhotos,
                        onTap: () => KiloFoodRoutes.editIntake(
                          context,
                          intake: intake,
                          slot: meal.slot,
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _FoodRow extends StatelessWidget {
  final IntakeEntity intake;
  final bool showPhoto;
  final VoidCallback onTap;

  const _FoodRow({
    super.key,
    required this.intake,
    required this.showPhoto,
    required this.onTap,
  });

  ImageProvider? get _image {
    final meal = intake.meal;
    final own = LocalPhoto.of(meal.localImagePath);
    if (own != null) return own;
    final url = meal.thumbnailImageUrl ?? meal.mainImageUrl;
    if (url != null && url.startsWith('http')) {
      return CachedNetworkImageProvider(url);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return KRow(
      lead: showPhoto ? KFoodThumb(image: _image) : null,
      title: intake.meal.name ?? 'Food',
      sub: FoodAmount.label(intake),
      trailing: KRowValue(KFormat.integer(intake.totalKcal), unit: 'kcal'),
      onTap: onTap,
    );
  }
}

class _WaterSection extends StatelessWidget {
  final TodayData data;
  final TodayCubit cubit;

  const _WaterSection({required this.data, required this.cubit});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Semantics(
      identifier: 'today-water',
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Water', style: KType.headline.copyWith(color: k.ink)),
                    KOver(
                      value: KFormat.litres(data.waterMl),
                      of: '${KFormat.litres(data.waterGoalMl)} L',
                      align: TextAlign.left,
                    ),
                  ],
                ),
              ),
              KIconButton(
                icon: KIcons.minus,
                label: 'Remove 250 ml',
                semanticsId: 'today-water-remove',
                variant: KIconButtonVariant.sunken,
                small: true,
                onPressed: data.waterEntries.isEmpty
                    ? null
                    : cubit.removeLastWater,
              ),
              const SizedBox(width: KSpace.s3),
              KButton.tonal(
                '250 ml',
                icon: KIcons.plus,
                small: true,
                semanticsId: 'today-water-add',
                onPressed: cubit.addWater,
              ),
            ],
          ),
          const SizedBox(height: KSpace.s3),
          KWaterBar(ml: data.waterMl, goalMl: data.waterGoalMl),
        ],
      ),
    );
  }
}

class _NutrientsWeight extends StatelessWidget {
  final TodayData data;
  final bool showNutrients;
  final bool showWeight;
  final VoidCallback? onOpenProgress;

  const _NutrientsWeight({
    required this.data,
    required this.showNutrients,
    required this.showWeight,
    this.onOpenProgress,
  });

  String get _weightSub {
    final c = data.weightChangeWeekKg;
    if (data.weightKg == null) return 'Log your weight to see the trend';
    if (c == null || c.abs() < 0.05) return 'No change this week';
    return '${KFormat.decimal(c.abs())} kg ${c < 0 ? 'down' : 'up'} this week';
  }

  @override
  Widget build(BuildContext context) {
    String g(double v) => KFormat.decimal(v);
    return KList(
      topRule: true,
      children: [
        if (showNutrients)
          KRow(
            title: 'Nutrients',
            sub:
                'Fibre ${KFormat.integer(data.fibreG)} of '
                '${KFormat.integer(data.fibreGoalG)} g, sodium '
                '${g(data.sodiumG)} of ${g(data.sodiumGoalG)} g',
            chevron: true,
            semanticsId: 'today-nutrients',
            onTap: () => YouRoutes.nutrients(context, day: data.day),
          ),
        if (showWeight)
          KRow(
            title: 'Weight',
            sub: _weightSub,
            semanticsId: 'today-weight',
            trailing: data.weightKg == null
                ? null
                : KRowValue(KFormat.decimal(data.weightKg!), unit: 'kg'),
            onTap: onOpenProgress,
          ),
      ],
    );
  }
}

class _NoteSection extends StatelessWidget {
  final TodayData data;
  final TodayCubit cubit;

  const _NoteSection({required this.data, required this.cubit});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final empty = data.note == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Note', style: KType.headline.copyWith(color: k.ink)),
        const SizedBox(height: KSpace.s3),
        KPressable(
          onTap: () => _edit(context),
          child: KWell(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: context.reduceMotion
                        ? Duration.zero
                        : KMotion.tint,
                    layoutBuilder: kLeftSwitcherLayout,
                    child: Text(
                      data.note ?? 'How was the day? Sleep, energy, anything.',
                      key: ValueKey(data.note),
                      style: KType.body.copyWith(color: empty ? k.ink3 : k.ink),
                    ),
                  ),
                ),
                Transform.translate(
                  offset: const Offset(8, -8),
                  child: KIconButton(
                    icon: KIcons.pencilSimple,
                    label: empty ? 'Add note' : 'Edit note',
                    semanticsId: 'today-note-edit',
                    small: true,
                    onPressed: () => _edit(context),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _edit(BuildContext context) async {
    final controller = TextEditingController(text: data.note);
    await showKSheet<void>(
      context: context,
      title: 'Note',
      subtitle: DateFormat('EEEE d MMMM', 'en').format(data.day),
      builder: (ctx) => KField(
        controller: controller,
        hint: 'Low energy before training. Slept 6 hours.',
        maxLines: 5,
        autofocus: true,
        semanticsId: 'note-field',
      ),
      primary: Builder(
        builder: (ctx) => KButton(
          'Save note',
          block: true,
          semanticsId: 'note-save',
          onPressed: () {
            cubit.saveNote(controller.text);
            Navigator.of(ctx).pop();
          },
        ),
      ),
    );
  }
}

/// The shape of Today while it loads.
class _TodaySkeleton extends StatelessWidget {
  const _TodaySkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: KLayout.section),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KSkeleton.line(width: 96),
                    SizedBox(height: KSpace.s3),
                    KSkeleton(width: 170, height: 64, radius: KRadius.sm),
                    SizedBox(height: KSpace.s3),
                    KSkeleton.line(width: 110),
                  ],
                ),
              ),
              const KSkeleton.circle(size: KLayout.ringLg),
            ],
          ),
          const SizedBox(height: KSpace.s5),
          for (var i = 0; i < 3; i++) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 13),
              child: KSkeleton(height: 6, radius: KRadius.full),
            ),
          ],
          const SizedBox(height: KLayout.section),
          const KSkeleton.line(width: 120, height: 18),
          const SizedBox(height: KSpace.s3),
          const KSkeletonRow(),
          const KSkeletonRow(titleWidth: 120),
          const SizedBox(height: KSpace.s6),
          const KSkeleton.line(width: 90, height: 18),
          const SizedBox(height: KSpace.s3),
          const KSkeletonRow(titleWidth: 140),
        ],
      ),
    );
  }
}

/// The next routine to train (or the workout in progress) with a one-tap
/// start. Hidden when there are no routines and no workout in progress.
class _TrainingSection extends StatefulWidget {
  const _TrainingSection({super.key});

  static bool hasContent() {
    final repo = locator<TrainRepository>();
    return repo.routines().isNotEmpty ||
        locator<ActiveWorkoutCubit>().state.workout != null;
  }

  @override
  State<_TrainingSection> createState() => _TrainingSectionState();
}

class _TrainingSectionState extends State<_TrainingSection> {
  final _repo = locator<TrainRepository>();
  final _active = locator<ActiveWorkoutCubit>();
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = _repo.changes.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _start(Routine routine) async {
    await _active.start(routine: routine);
    if (mounted) await TrainRoutes.workout(context);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ActiveWorkoutCubit, ActiveWorkoutState>(
      bloc: _active,
      builder: (context, state) {
        final running = state.workout;
        final routines = _repo.routines();
        if (running == null && routines.isEmpty) {
          return const SizedBox.shrink();
        }
        final Widget row;
        if (running != null) {
          row = KRow(
            lead: const KLeadIcon(KIcons.barbell),
            title: 'Resume',
            sub: '${running.name}, ${TrainUi.elapsed(running.duration)}',
            semanticsId: 'today-training-row',
            onTap: () => TrainRoutes.workout(context),
            trailing: KButton.tonal(
              'Resume',
              small: true,
              semanticsId: 'today-training-resume',
              onPressed: () => TrainRoutes.workout(context),
            ),
          );
        } else {
          final finished = _repo.finishedWorkouts();
          final next = NextRoutine.pick(routines, finished)!;
          final last = TrainUi.workoutsOf(next.id, finished).firstOrNull;
          final n = next.exercises.length;
          final count = '$n ${n == 1 ? 'exercise' : 'exercises'}';
          row = KRow(
            lead: const KLeadIcon(KIcons.barbell),
            title: next.name,
            sub: last == null
                ? count
                : 'Last time ${TrainUi.shortDay(last.startedAt)}: '
                      '${TrainUi.minutes(last)} min, $count',
            semanticsId: 'today-training-row',
            onTap: () => TrainRoutes.routine(context, next.id),
            trailing: KButton.tonal(
              'Start',
              small: true,
              semanticsId: 'today-training-start',
              onPressed: () => _start(next),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [const KSectionHead('Training'), row],
        );
      },
    );
  }
}

/// Progress photos: one row to the Photos screen. Hidden by default; shown
/// only when switched on in Customise Today.
class _PhotosSection extends StatefulWidget {
  const _PhotosSection({super.key});

  @override
  State<_PhotosSection> createState() => _PhotosSectionState();
}

class _PhotosSectionState extends State<_PhotosSection> {
  final _repo = locator<ProgressPhotoRepository>();
  StreamSubscription<void>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = _repo.changes.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    DateTime? last;
    try {
      last = _repo.latest()?.takenOn;
    } catch (_) {}
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const KSectionHead('Progress photos'),
        KRow(
          lead: const KLeadIcon(KIcons.images),
          title: 'Progress photos',
          sub: last == null
              ? 'No photos yet'
              : 'Last added ${DateFormat('d MMM', 'en').format(last)}',
          chevron: true,
          semanticsId: 'today-photos-row',
          onTap: () => PhotosScreen.open(context),
        ),
      ],
    );
  }
}
