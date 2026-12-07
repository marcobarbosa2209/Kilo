import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_all_recipes_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_favourite_meals_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/saved_meal_usecases.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/food_bloc.dart';
import 'package:opennutritracker/features/add_meal/presentation/bloc/products_bloc.dart';
import 'package:opennutritracker/features/log_food/domain/food_amount.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';
import 'package:opennutritracker/features/log_food/presentation/kilo_food_routes.dart';
import 'package:opennutritracker/features/log_food/presentation/saved_meal_sheets.dart';
import 'package:opennutritracker/features/saved_meals/domain/entity/saved_meal_entity.dart';

/// Arguments for [AddFoodScreen].
class AddFoodArgs {
  final MealSlotEntity slot;
  final DateTime day;

  const AddFoodArgs({required this.slot, required this.day});
}

/// A food in one of the pick lists, with the amount the + logs.
class _Pick {
  final MealEntity meal;
  final String sub;
  final FoodToLog usual;
  final bool recipe;
  final String? recipeId;

  const _Pick({
    required this.meal,
    required this.sub,
    required this.usual,
    this.recipe = false,
    this.recipeId,
  });

  double get kcal => FoodAmount.totals(meal, usual.amount).kcal;
}

enum _Tab { recent, favourites, mine, meals, recipes }

/// Kilo: find a food and add it to the chosen meal. Search covers Open Food
/// Facts and the food backend; the lists below are local.
class AddFoodScreen extends StatefulWidget {
  final AddFoodArgs args;

  const AddFoodScreen({super.key, required this.args});

  @override
  State<AddFoodScreen> createState() => _AddFoodScreenState();
}

class _AddFoodScreenState extends State<AddFoodScreen> {
  final _search = TextEditingController();
  final _products = locator<ProductsBloc>();
  final _foods = locator<FoodBloc>();
  late MealSlotEntity _slot = widget.args.slot;
  List<MealSlotEntity> _slots = MealSlotEntity.defaults;
  _Tab _tab = _Tab.recent;
  Map<_Tab, List<_Pick>>? _lists;
  List<SavedMealEntity> _saved = const [];
  bool _listError = false;
  StreamSubscription<ProductsState>? _pSub;
  StreamSubscription<FoodState>? _fSub;
  ProductsState? _pState;
  FoodState? _fState;
  final Set<String> _justAdded = {};

  String get _query => _search.text.trim();
  bool get _searching => _query.length >= 2;

  @override
  void initState() {
    super.initState();
    _pSub = _products.stream.listen((s) => setState(() => _pState = s));
    _fSub = _foods.stream.listen((s) => setState(() => _fState = s));
    _loadLists();
  }

  @override
  void dispose() {
    _pSub?.cancel();
    _fSub?.cancel();
    _search.dispose();
    super.dispose();
  }

  FoodToLog _usualFor(MealEntity meal) {
    final units = FoodAmount.unitsFor(meal);
    final u = units.length > 1 && units[1].label != 'package'
        ? units[1]
        : units.first;
    return FoodToLog(
      meal: meal,
      unit: u.storedUnit,
      amount: u.defaultAmount * u.gramsPerUnit,
    );
  }

  /// Words an amount the same way Today does.
  String _subFor(FoodToLog f) => FoodAmount.label(
    IntakeEntity(
      id: '',
      unit: f.unit,
      amount: f.amount,
      type: _slot.legacyType,
      meal: f.meal,
      dateTime: widget.args.day,
    ),
  );

  Future<void> _loadLists() async {
    setState(() => _listError = false);
    try {
      final config = await locator<GetConfigUsecase>().getConfig();
      final recent = await locator<GetIntakeUsecase>().getRecentIntake();
      final seen = <String>{};
      final recentPicks = <_Pick>[];
      for (final i in recent) {
        final key = i.meal.code ?? i.meal.name ?? i.id;
        if (!seen.add(key)) continue;
        final usual = FoodToLog(meal: i.meal, unit: i.unit, amount: i.amount);
        recentPicks.add(
          _Pick(meal: i.meal, sub: FoodAmount.label(i), usual: usual),
        );
        if (recentPicks.length >= 30) break;
      }
      List<_Pick> picks(Iterable<MealEntity> meals) => [
        for (final m in meals)
          _Pick(meal: m, sub: _subFor(_usualFor(m)), usual: _usualFor(m)),
      ];
      final favourites = await locator<GetFavouriteMealsUsecase>()
          .getAllFavourites();
      final mine = locator<CustomMealDataSource>().getAllCustomMeals().map(
        MealEntity.fromMealDBO,
      );
      final recipes = locator<GetAllRecipesUseCase>().getAll();
      final saved = locator<GetSavedMealsUsecase>().getAll();
      if (!mounted) return;
      setState(() {
        _saved = saved;
        _slots = config.mealSlots;
        _slot = _slots.firstWhere((s) => s.id == _slot.id, orElse: () => _slot);
        _lists = {
          _Tab.recent: recentPicks,
          _Tab.favourites: picks(favourites),
          _Tab.mine: picks(mine),
          _Tab.meals: const [],
          _Tab.recipes: [
            for (final r in recipes)
              _Pick(
                meal: r.toMealEntity(),
                sub: 'Recipe, 1 serving',
                usual: FoodToLog(
                  meal: r.toMealEntity(),
                  unit: 'serving',
                  amount: r.toMealEntity().servingQuantity ?? 100,
                ),
                recipe: true,
                recipeId: r.id,
              ),
          ],
        };
      });
    } catch (_) {
      if (mounted) setState(() => _listError = true);
    }
  }

  void _onSearchChanged(String q) {
    setState(() {});
    _products.add(SearchInputChangedEvent(searchString: q));
    _foods.add(SearchFoodInputChangedEvent(searchString: q));
  }

  void _retrySearch() {
    _products.add(LoadProductsEvent(searchString: _query));
    _foods.add(LoadFoodEvent(searchString: _query));
  }

  /// One-tap log of the usual amount. Optimistic: the + turns into a check
  /// at once; a failure puts it back and says so.
  Future<void> _quickLog(_Pick p) async {
    final key = '${p.meal.code}${p.meal.name}';
    HapticFeedback.lightImpact();
    setState(() => _justAdded.add(key));
    try {
      final logged = await locator<LogFoodUsecase>().log(
        p.usual,
        _slot,
        widget.args.day,
      );
      if (!mounted) return;
      showKToast(
        context,
        '${p.meal.name ?? 'Food'} added to ${_slot.name}',
        actionLabel: 'Undo',
        onAction: () {
          if (logged != null) locator<LogFoodUsecase>().remove(logged);
          if (mounted) setState(() => _justAdded.remove(key));
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _justAdded.remove(key));
      showKToast(context, '${p.meal.name ?? 'Food'} not added. Try again.');
    }
  }

  /// Logs every food of a saved meal into the chosen meal. Optimistic: the +
  /// turns into a check at once; a failure puts it back and says so.
  Future<void> _logSaved(SavedMealEntity m) async {
    final key = 'saved:${m.id}';
    final n = m.items.length;
    HapticFeedback.lightImpact();
    setState(() => _justAdded.add(key));
    try {
      final logged = await locator<LogFoodUsecase>().logAll(
        m.toFoodsToLog(),
        _slot,
        widget.args.day,
      );
      if (!mounted) return;
      showKToast(
        context,
        '$n food${n == 1 ? '' : 's'} added to ${_slot.name}',
        actionLabel: 'Undo',
        onAction: () {
          locator<LogFoodUsecase>().removeAll(logged);
          if (mounted) setState(() => _justAdded.remove(key));
        },
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _justAdded.remove(key));
      showKToast(context, '${m.name} not added. Try again.');
    }
  }

  Future<void> _openSaved(SavedMealEntity m) async {
    final action = await showSavedMealSheet(
      context,
      meal: m,
      slot: _slot,
      day: widget.args.day,
    );
    if (!mounted || action == null) return;
    if (action == SavedMealAction.log) {
      await _logSaved(m);
      return;
    }
    // Deleted: drop the row now, write in the background, offer Undo.
    setState(() => _saved = _saved.where((s) => s.id != m.id).toList());
    try {
      await locator<DeleteSavedMealUsecase>().delete(m.id);
      if (!mounted) return;
      showKToast(
        context,
        'Saved meal deleted',
        actionLabel: 'Undo',
        onAction: () async {
          await locator<DeleteSavedMealUsecase>().restore(m.id);
          if (mounted) _loadLists();
        },
      );
    } catch (_) {
      if (!mounted) return;
      _loadLists();
      showKToast(context, 'Saved meal not deleted. Try again.');
    }
  }

  Widget _savedRow(SavedMealEntity m) {
    final added = _justAdded.contains('saved:${m.id}');
    final n = m.items.length;
    return KRow(
      lead: const KFoodThumb(placeholderIcon: KIcons.bookmarkSimple),
      title: m.name,
      sub: 'Saved meal, $n food${n == 1 ? '' : 's'}',
      semanticsId: 'add-food-saved-${m.id}',
      onTap: () => _openSaved(m),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KRowValue(KFormat.integer(m.totalKcal), unit: 'kcal'),
          const SizedBox(width: KSpace.s2),
          AnimatedSwitcher(
            duration: context.reduceMotion ? Duration.zero : KMotion.tint,
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: KIconButton(
              key: ValueKey(added),
              icon: added ? KIcons.check : KIcons.plus,
              label: 'Add ${m.name} to ${_slot.name}',
              variant: KIconButtonVariant.tonal,
              small: true,
              onPressed: added ? null : () => _logSaved(m),
            ),
          ),
        ],
      ),
    );
  }

  void _open(_Pick p) => KiloFoodRoutes.openFood(
    context,
    meal: p.meal,
    slot: _slot,
    day: widget.args.day,
    // Recent foods open at the amount logged last time.
    usual: _tab == _Tab.recent && !_searching ? p.usual : null,
  );

  Future<void> _pickSlot() async {
    final picked = await showKSheet<MealSlotEntity>(
      context: context,
      title: 'Add to',
      builder: (ctx) => KList(
        children: [
          for (final s in _slots)
            KRow(
              title: s.name,
              trailing: s.id == _slot.id
                  ? Icon(KIcons.check, size: 24, color: ctx.k.ink)
                  : null,
              onTap: () => Navigator.of(ctx).pop(s),
            ),
        ],
      ),
    );
    if (picked != null) setState(() => _slot = picked);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return KPage(
      topBar: const KTopBar(),
      gap: KSpace.s6,
      children: [
        Row(
          children: [
            const Expanded(child: KScreenTitle('Add food')),
            Semantics(
              label: 'Meal: ${_slot.name}. Change meal',
              button: true,
              excludeSemantics: true,
              child: KPressable(
                onTap: _pickSlot,
                child: Container(
                  height: KSize.controlHSm,
                  padding: const EdgeInsets.symmetric(horizontal: KSpace.s4),
                  decoration: BoxDecoration(
                    color: k.bgSunken,
                    borderRadius: BorderRadius.circular(KRadius.sm),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _slot.name,
                        style: KType.callout.copyWith(
                          color: k.ink,
                          fontWeight: FontWeight.w600,
                          fontVariations: const [FontVariation('wght', 600)],
                        ),
                      ),
                      const SizedBox(width: KSpace.s2),
                      Icon(KIcons.caretDown, size: 20, color: k.ink),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KField(
              label: 'Search',
              controller: _search,
              hint: 'Search foods',
              leadingIcon: KIcons.magnifyingGlass,
              textInputAction: TextInputAction.search,
              semanticsId: 'add-food-search',
              onChanged: _onSearchChanged,
              onSubmitted: (_) => _retrySearch(),
              trailing: _searching
                  ? KIconButton(
                      icon: KIcons.x,
                      label: 'Clear search',
                      onPressed: () {
                        _search.clear();
                        _onSearchChanged('');
                      },
                    )
                  : KIconButton(
                      icon: KIcons.barcode,
                      label: 'Scan a barcode',
                      onPressed: () => KiloFoodRoutes.scanBarcode(
                        context,
                        slot: _slot,
                        day: widget.args.day,
                      ),
                    ),
            ),
            const SizedBox(height: KSpace.s3),
            KTiles(
              tiles: [
                KTile(
                  icon: KIcons.barcode,
                  label: 'Barcode',
                  semanticsId: 'add-food-barcode',
                  onTap: () => KiloFoodRoutes.scanBarcode(
                    context,
                    slot: _slot,
                    day: widget.args.day,
                  ),
                ),
                KTile(
                  icon: KIcons.scan,
                  label: 'Label',
                  semanticsId: 'add-food-label',
                  onTap: () => KiloFoodRoutes.scanLabel(
                    context,
                    slot: _slot,
                    day: widget.args.day,
                  ),
                ),
                KTile(
                  icon: KIcons.microphone,
                  label: 'Voice',
                  semanticsId: 'add-food-voice',
                  onTap: () => KiloFoodRoutes.voice(
                    context,
                    slot: _slot,
                    day: widget.args.day,
                  ),
                ),
                KTile(
                  icon: KIcons.lightning,
                  label: 'Quick add',
                  semanticsId: 'add-food-quick-add',
                  onTap: () => KiloFoodRoutes.quickAdd(
                    context,
                    slot: _slot,
                    day: widget.args.day,
                  ),
                ),
              ],
            ),
          ],
        ),
        AnimatedSwitcher(
          duration: context.reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          layoutBuilder: kLeftSwitcherLayout,
          child: _searching
              ? KeyedSubtree(
                  key: const ValueKey('search'),
                  child: _buildSearch(),
                )
              : KeyedSubtree(
                  key: const ValueKey('lists'),
                  child: _buildLists(),
                ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Transform.translate(
            offset: const Offset(-KSpace.s3, 0),
            child: KButton.ghost(
              'Create food',
              icon: KIcons.plus,
              semanticsId: 'add-food-create',
              onPressed: () => KiloFoodRoutes.createFood(
                context,
                slot: _slot,
                day: widget.args.day,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLists() {
    const labels = {
      _Tab.recent: 'Recent',
      _Tab.favourites: 'Favourites',
      _Tab.mine: 'My foods',
      _Tab.meals: 'Meals',
      _Tab.recipes: 'Recipes',
    };
    final lists = _lists;
    final list = lists?[_tab] ?? const <_Pick>[];
    final isEmpty = _tab == _Tab.meals ? _saved.isEmpty : list.isEmpty;
    Widget body;
    if (_listError) {
      body = KErrorState(
        title: 'Your foods could not be loaded',
        text: 'Nothing was lost. Try again.',
        onRetry: _loadLists,
      );
    } else if (lists == null) {
      body = Column(
        children: [for (var i = 0; i < 5; i++) const KSkeletonRow()],
      );
    } else if (isEmpty) {
      body = KEmptyState(
        title: switch (_tab) {
          _Tab.recent => 'Nothing logged yet',
          _Tab.favourites => 'No favourites yet',
          _Tab.mine => 'No foods of your own yet',
          _Tab.meals => 'No saved meals yet',
          _Tab.recipes => 'No recipes yet',
        },
        text: switch (_tab) {
          _Tab.recent =>
            'Foods you log show here, so the next time is one tap.',
          _Tab.favourites => 'Star a food on its page to keep it here.',
          _Tab.mine => 'Create a food when search does not have it.',
          _Tab.meals =>
            'Save a meal from Today to log all its foods in one tap.',
          _Tab.recipes => 'Build a recipe once and log it by the serving.',
        },
        button: _tab == _Tab.recipes
            ? KButton.tonal(
                'New recipe',
                onPressed: () =>
                    KiloFoodRoutes.newRecipe(context).then((_) => _loadLists()),
              )
            : null,
      );
    } else {
      body = KCascade(
        revealKey: _tab,
        children: [
          KList(
            children: _tab == _Tab.meals
                ? [for (final m in _saved) _savedRow(m)]
                : [for (final p in list) _row(p)],
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KChipRow(
          chips: [
            for (final t in _Tab.values)
              KChip(
                label: labels[t]!,
                selected: _tab == t,
                onChanged: (_) => setState(() => _tab = t),
              ),
          ],
        ),
        const SizedBox(height: KSpace.s2),
        body,
      ],
    );
  }

  Widget _buildSearch() {
    final p = _pState;
    final f = _fState;
    final loading =
        p is ProductsLoadingState ||
        f is FoodLoadingState ||
        p == null ||
        f == null;
    final results = <MealEntity>[];
    final seen = <String>{};
    void addAll(List<MealEntity> list) {
      for (final m in list) {
        if (seen.add('${m.code}|${(m.name ?? '').toLowerCase()}')) {
          results.add(m);
        }
      }
    }

    // Generic foods (the backend) first, then packaged products.
    if (f is FoodLoadedState) addAll(f.food);
    if (p is ProductsLoadedState) addAll(p.products);
    final failed =
        (p is ProductsFailedState ||
            (p is ProductsLoadedState && p.remoteSourceFailed)) &&
        (f is FoodFailedState ||
            (f is FoodLoadedState && f.remoteSourceFailed));

    if (results.isEmpty && loading) {
      return Column(
        children: [for (var i = 0; i < 6; i++) const KSkeletonRow()],
      );
    }
    if (results.isEmpty && failed) {
      return KErrorState(
        title: 'Search needs a connection',
        text:
            'Food search could not reach Open Food Facts. Your own foods, '
            'favourites and recent foods still work offline.',
        onRetry: _retrySearch,
      );
    }
    if (results.isEmpty) {
      return KEmptyState(
        title: 'No food matches "$_query"',
        text: 'Try fewer words, or create the food yourself.',
        button: KButton.tonal(
          'Create food',
          onPressed: () => KiloFoodRoutes.createFood(
            context,
            slot: _slot,
            day: widget.args.day,
          ),
        ),
      );
    }
    final picks = [
      for (final m in results.take(40))
        _Pick(meal: m, sub: _searchSub(m), usual: _usualFor(m)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (loading) const LinearProgressIndicator(minHeight: 2),
        KCascade(
          revealKey: _query,
          children: [
            KList(children: [for (final p in picks) _row(p)]),
          ],
        ),
      ],
    );
  }

  String _searchSub(MealEntity m) {
    final per = FoodAmount.totals(m, 100).kcal;
    final brand = m.brands?.split(',').first.trim();
    final b = (brand == null || brand.isEmpty) ? '' : '$brand, ';
    return '$b${KFormat.integer(per)} kcal per 100 ${FoodAmount.baseUnit(m)}';
  }

  ImageProvider? _imageOf(MealEntity m) {
    final own = LocalPhoto.of(m.localImagePath);
    if (own != null) return own;
    final url = m.thumbnailImageUrl ?? m.mainImageUrl;
    if (url != null && url.startsWith('http')) {
      return CachedNetworkImageProvider(url);
    }
    return null;
  }

  Widget _row(_Pick p) {
    final key = '${p.meal.code}${p.meal.name}';
    final added = _justAdded.contains(key);
    return KRow(
      lead: KFoodThumb(
        image: _imageOf(p.meal),
        placeholderIcon: KIcons.forkKnife,
      ),
      title: p.meal.name ?? 'Food',
      sub: p.sub,
      onTap: () => _open(p),
      onLongPress: p.recipe && p.recipeId != null
          ? () => KiloFoodRoutes.openRecipe(
              context,
              p.recipeId!,
            ).then((_) => _loadLists())
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KRowValue(KFormat.integer(p.kcal), unit: 'kcal'),
          const SizedBox(width: KSpace.s2),
          AnimatedSwitcher(
            duration: context.reduceMotion ? Duration.zero : KMotion.tint,
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: KIconButton(
              key: ValueKey(added),
              icon: added ? KIcons.check : KIcons.plus,
              label: 'Add ${p.meal.name} to ${_slot.name}',
              variant: KIconButtonVariant.tonal,
              small: true,
              onPressed: added ? null : () => _quickLog(p),
            ),
          ),
        ],
      ),
    );
  }
}
