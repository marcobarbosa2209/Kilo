import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/recipe_entity.dart';
import 'package:opennutritracker/core/domain/entity/recipe_ingredient_entity.dart';
import 'package:opennutritracker/core/domain/usecase/delete_recipe_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_recipe_by_id_usecase.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/log_food/domain/food_amount.dart';
import 'package:opennutritracker/features/recipes/presentation/bloc/recipe_builder_bloc.dart';
import 'package:opennutritracker/features/recipes/presentation/bloc/recipes_bloc.dart';
import 'package:opennutritracker/features/recipes/presentation/widgets/food_search_tab_view.dart';
import 'package:opennutritracker/features/scanner/scanner_screen.dart';

/// Arguments for [RecipeScreen]: a recipe id to edit, or none to build one.
class RecipeArgs {
  final String? recipeId;

  const RecipeArgs({this.recipeId});
}

/// Kilo: build or edit a recipe. Presentation only: the work is done by
/// [RecipeBuilderBloc] (ingredients, nutrition, save).
class RecipeScreen extends StatefulWidget {
  final RecipeArgs args;

  const RecipeScreen({super.key, this.args = const RecipeArgs()});

  @override
  State<RecipeScreen> createState() => _RecipeScreenState();
}

class _RecipeScreenState extends State<RecipeScreen> {
  late final RecipeBuilderBloc _bloc = locator<RecipeBuilderBloc>();
  final _name = TextEditingController();
  ImageProvider? _image;
  String? _imageSlug;
  bool _loadFailed = false;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  void _init() {
    final id = widget.args.recipeId;
    RecipeEntity? existing;
    if (id != null) {
      try {
        existing = locator<GetRecipeByIdUseCase>().getById(id);
      } catch (_) {
        existing = null;
      }
      if (existing == null) {
        setState(() => _loadFailed = true);
        return;
      }
    }
    setState(() => _loadFailed = false);
    _bloc.add(InitializeBuilderEvent(existing: existing));
    if (existing != null) {
      _name.text = existing.name;
      _resolveImage(existing.imagePath);
    } else {
      _bloc.add(const UpdateServingsCountEvent(1));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _bloc.close();
    super.dispose();
  }

  Future<void> _resolveImage(String? slug) async {
    if (slug == _imageSlug) return;
    _imageSlug = slug;
    if (slug == null) {
      if (mounted) setState(() => _image = null);
      return;
    }
    final path = await UserImageStorage.absolutePath(slug);
    final provider = FileImage(File(path));
    await provider.evict();
    if (mounted && _imageSlug == slug) setState(() => _image = provider);
  }

  // --- derived values ----------------------------------------------------

  static String _baseUnit(MealEntity m) => FoodAmount.baseUnit(m);

  double _kcalOf(RecipeIngredientEntity i) =>
      FoodAmount.totals(i.snapshotMeal, i.convertedAmountG).kcal;

  String _amountOf(RecipeIngredientEntity i) {
    final unit = _baseUnit(i.snapshotMeal);
    return '${KFormat.decimal(i.convertedAmountG)} $unit';
  }

  ({double kcal, double carbs, double protein, double fat}) _perServing(
    RecipeBuilderState s,
  ) {
    final servings = (s.servingsCount ?? 1).clamp(1, 1000);
    final n = s.aggregatedNutrimentsPer100;
    final factor = s.totalWeightG / 100 / servings;
    return (
      kcal: (n.energyKcal100 ?? 0) * factor,
      carbs: (n.carbohydrates100 ?? 0) * factor,
      protein: (n.proteins100 ?? 0) * factor,
      fat: (n.fat100 ?? 0) * factor,
    );
  }

  bool _valid(RecipeBuilderState s) =>
      s.name.trim().isNotEmpty && s.ingredients.isNotEmpty;

  bool _dirty(RecipeBuilderState s) {
    if (s.didSave || s.isSaving || _leaving) return false;
    if (s.isExistingRecipe) {
      final loaded = _bloc.loadedState;
      return loaded == null ||
          !const DeepCollectionEquality().equals(
            s.savedContent,
            loaded.savedContent,
          );
    }
    return s.name.trim().isNotEmpty ||
        s.ingredients.isNotEmpty ||
        s.imagePath != null ||
        (s.servingsCount ?? 1) != 1;
  }

  // --- actions -----------------------------------------------------------

  void _onState(BuildContext context, RecipeBuilderState s) {
    _resolveImage(s.imagePath);
    if (s.didSave) {
      _leaving = true;
      locator<RecipesBloc>().add(const LoadRecipesEvent());
      showKToast(context, 'Recipe saved');
      Navigator.of(context).pop();
    } else if (s.saveError != null) {
      showKToast(context, switch (s.saveError!) {
        SaveError.nameRequired => 'Give the recipe a name.',
        SaveError.needsIngredients => 'Add at least one ingredient.',
        SaveError.invalidTotalWeight =>
          'The ingredients need a weight above 0 g.',
        SaveError.unknown => 'Recipe not saved. Try again.',
      });
    }
  }

  Future<void> _addIngredient() async {
    final meal = await Navigator.of(context).push<MealEntity>(
      MaterialPageRoute(
        builder: (searchContext) => Scaffold(
          appBar: AppBar(title: const Text('Add ingredient')),
          body: FoodSearchTabView(
            onMealSelected: (m) => Navigator.of(searchContext).pop(m),
            onBarcodePressed: () async {
              final scanned = await Navigator.of(searchContext).pushNamed(
                NavigationOptions.scannerRoute,
                arguments: ScannerScreenArguments.pick(),
              );
              if (scanned is MealEntity && searchContext.mounted) {
                Navigator.of(searchContext).pop(scanned);
              }
            },
          ),
        ),
      ),
    );
    if (meal == null || !mounted) return;
    final base = _baseUnit(meal);
    final amount = await _amountSheet(
      meal: meal,
      initial: FoodAmount.unitsFor(meal).first.defaultAmount,
      confirm: 'Add ingredient',
    );
    if (amount == null || amount.remove) return;
    _bloc.add(AddIngredientEvent(meal: meal, amount: amount.value, unit: base));
  }

  Future<void> _editIngredient(int index) async {
    final i = _bloc.state.ingredients[index];
    final result = await _amountSheet(
      meal: i.snapshotMeal,
      initial: i.convertedAmountG,
      confirm: 'Save amount',
      canRemove: true,
    );
    if (result == null) return;
    if (result.remove) {
      _bloc.add(RemoveIngredientEvent(index));
      if (!mounted) return;
      showKToast(
        context,
        '${i.snapshotMeal.name ?? 'Ingredient'} removed',
        actionLabel: 'Undo',
        onAction: () => _bloc.add(
          AddIngredientEvent(
            meal: i.snapshotMeal,
            amount: i.convertedAmountG,
            unit: _baseUnit(i.snapshotMeal),
          ),
        ),
      );
      return;
    }
    _bloc.add(
      UpdateIngredientEvent(
        index: index,
        amount: result.value,
        unit: _baseUnit(i.snapshotMeal),
      ),
    );
  }

  Future<({double value, bool remove})?> _amountSheet({
    required MealEntity meal,
    required double initial,
    required String confirm,
    bool canRemove = false,
  }) async {
    final unit = _baseUnit(meal);
    final controller = TextEditingController(text: KFormat.decimal(initial));
    double? parse() =>
        double.tryParse(controller.text.trim().replaceAll(',', '.'));
    final result = await showKSheet<({double value, bool remove})>(
      context: context,
      title: meal.name ?? 'Ingredient',
      subtitle: 'Amount in $unit',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KField(
            label: 'Amount',
            controller: controller,
            unit: unit,
            numeric: true,
            decimal: true,
            autofocus: true,
            semanticsId: 'recipe-ingredient-amount',
            onSubmitted: (_) {
              final v = parse();
              if (v != null && v > 0) {
                Navigator.of(ctx).pop((value: v, remove: false));
              }
            },
          ),
          if (canRemove) ...[
            const SizedBox(height: KSpace.s3),
            Align(
              alignment: Alignment.centerLeft,
              child: KButton.ghost(
                'Remove ingredient',
                icon: KIcons.trash,
                semanticsId: 'recipe-ingredient-remove',
                onPressed: () =>
                    Navigator.of(ctx).pop((value: 0.0, remove: true)),
              ),
            ),
          ],
        ],
      ),
      primary: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (ctx, _, _) {
          final v = parse();
          return KButton(
            confirm,
            block: true,
            semanticsId: 'recipe-ingredient-confirm',
            onPressed: v == null || v <= 0
                ? null
                : () => Navigator.of(ctx).pop((value: v, remove: false)),
          );
        },
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _photoSheet(RecipeBuilderState s) async {
    final choice = await showKSheet<String>(
      context: context,
      title: 'Recipe photo',
      subtitle: 'Saved small, about 60 KB. It stays on this phone.',
      builder: (ctx) => KList(
        topRule: true,
        children: [
          KRow(
            lead: const KLeadIcon(KIcons.camera),
            title: 'Take photo',
            semanticsId: 'recipe-photo-take',
            onTap: () => Navigator.of(ctx).pop('camera'),
          ),
          KRow(
            lead: const KLeadIcon(KIcons.image),
            title: 'Choose from library',
            semanticsId: 'recipe-photo-library',
            onTap: () => Navigator.of(ctx).pop('gallery'),
          ),
          if (s.imagePath != null)
            KRow(
              lead: const KLeadIcon(KIcons.trash),
              title: 'Remove photo',
              semanticsId: 'recipe-photo-remove',
              onTap: () => Navigator.of(ctx).pop('remove'),
            ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'remove') {
      final current = _bloc.state.imagePath;
      if (current != null) await UserImageStorage.delete(current);
      _bloc.add(const UpdateImagePathEvent(null));
      return;
    }
    final id = _bloc.state.id;
    if (id == null) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
      );
      if (picked == null) return;
      final slug = await UserImageStorage.importFrom(
        kind: UserImageKind.recipe,
        ownerId: id,
        sourcePath: picked.path,
      );
      _imageSlug = null; // force a reload of the replaced file
      _bloc.add(UpdateImagePathEvent(slug));
      _resolveImage(slug);
    } catch (_) {
      if (mounted) showKToast(context, 'Photo not added. Try again.');
    }
  }

  Future<void> _options() async {
    final choice = await showKSheet<String>(
      context: context,
      title: 'Recipe options',
      builder: (ctx) => KList(
        topRule: true,
        children: [
          KRow(
            lead: const KLeadIcon(KIcons.trash),
            title: 'Delete recipe',
            semanticsId: 'recipe-options-delete',
            onTap: () => Navigator.of(ctx).pop('delete'),
          ),
        ],
      ),
    );
    if (choice != 'delete' || !mounted) return;
    final ok = await showKSheet<bool>(
      context: context,
      title: 'Delete recipe',
      subtitle:
          '"${_bloc.state.name}" is removed from Recipes. Food already '
          'logged stays.',
      builder: (_) => const SizedBox.shrink(),
      primary: Builder(
        builder: (ctx) => KButton.danger(
          'Delete recipe',
          block: true,
          semanticsId: 'recipe-delete-confirm',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final id = _bloc.state.id;
    if (id == null) return;
    try {
      await locator<DeleteRecipeUseCase>().delete(id);
      locator<RecipesBloc>().add(const LoadRecipesEvent());
      if (!mounted) return;
      _leaving = true;
      showKToast(context, 'Recipe deleted');
      Navigator.of(context).pop();
    } catch (_) {
      if (mounted) showKToast(context, 'Recipe not deleted. Try again.');
    }
  }

  Future<bool> _confirmDiscard() async {
    final ok = await showKSheet<bool>(
      context: context,
      title: 'Discard changes',
      subtitle: 'This recipe has changes that are not saved.',
      builder: (_) => const SizedBox.shrink(),
      primary: Builder(
        builder: (ctx) => KButton.danger(
          'Discard changes',
          block: true,
          semanticsId: 'recipe-discard-confirm',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ),
    );
    return ok == true;
  }

  // --- build -------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (_loadFailed) {
      return KPage(
        topBar: const KTopBar(),
        children: [
          KErrorState(
            title: 'This recipe could not be opened',
            text: 'It may have been deleted. Try again.',
            onRetry: _init,
          ),
        ],
      );
    }
    return BlocConsumer<RecipeBuilderBloc, RecipeBuilderState>(
      bloc: _bloc,
      listener: _onState,
      builder: (context, s) {
        final k = context.k;
        final per = _perServing(s);
        final servings = s.servingsCount ?? 1;
        return PopScope(
          canPop: !_dirty(s),
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            if (await _confirmDiscard() && context.mounted) {
              _leaving = true;
              Navigator.of(context).pop();
            }
          },
          child: KPage(
            topBar: KTopBar(
              action: s.isExistingRecipe
                  ? KIconButton(
                      icon: KIcons.dotsThree,
                      label: 'More recipe options',
                      semanticsId: 'recipe-options',
                      onPressed: _options,
                    )
                  : null,
            ),
            gap: KSpace.s6,
            actionBar: KActionBar(
              children: [
                KButton(
                  s.isSaving ? 'Saving recipe' : 'Save recipe',
                  block: true,
                  semanticsId: 'recipe-save',
                  onPressed: _valid(s) && !s.isSaving
                      ? () => _bloc.add(const SaveRecipeEvent())
                      : null,
                ),
              ],
            ),
            children: [
              KCascade(
                gap: KSpace.s6,
                children: [
                  KScreenTitle(
                    s.name.trim().isEmpty ? 'New recipe' : s.name.trim(),
                    trailing: Semantics(
                      identifier: 'recipe-photo',
                      child: KPhoto(
                        image: _image,
                        semanticsLabel: 'Recipe photo. Change photo',
                        addLabel: 'Photo',
                        onTap: () => _photoSheet(s),
                      ),
                    ),
                  ),
                  KField(
                    label: 'Name',
                    controller: _name,
                    hint: 'Chicken and rice bowl',
                    semanticsId: 'recipe-name',
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    onChanged: (v) => _bloc.add(UpdateNameEvent(v)),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Servings',
                        style: KType.label.copyWith(color: k.ink2),
                      ),
                      const SizedBox(height: KSpace.s2),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: KStepper(
                          value: servings,
                          min: 1,
                          step: 1,
                          noun: 'servings',
                          semanticsId: 'recipe-servings',
                          format: (v) => v.round().toString(),
                          onChanged: (v) =>
                              _bloc.add(UpdateServingsCountEvent(v.round())),
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const KSectionHead('Ingredients'),
                      if (s.ingredients.isNotEmpty)
                        KList(
                          children: [
                            for (var i = 0; i < s.ingredients.length; i++)
                              KRow(
                                title:
                                    s.ingredients[i].snapshotMeal.name ??
                                    'Ingredient',
                                sub: _amountOf(s.ingredients[i]),
                                semanticsId: 'recipe-ingredient-$i',
                                onTap: () => _editIngredient(i),
                                trailing: KRowValue(
                                  KFormat.integer(_kcalOf(s.ingredients[i])),
                                  unit: 'kcal',
                                ),
                              ),
                          ],
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: KSpace.s4,
                          ),
                          child: Text(
                            'No ingredients yet. Add what goes in the pot.',
                            style: KType.callout.copyWith(color: k.ink2),
                          ),
                        ),
                      const SizedBox(height: KSpace.s4),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: KButton.tonal(
                          'Add ingredient',
                          icon: KIcons.plus,
                          semanticsId: 'recipe-add-ingredient',
                          onPressed: _addIngredient,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const KSectionHead('Per serving'),
                      const SizedBox(height: KSpace.s3),
                      KStat(
                        label: 'Calories',
                        value: KFormat.integer(per.kcal),
                        unit: 'kcal',
                        style: KType.numXl,
                      ),
                      const SizedBox(height: KSpace.s3),
                      Row(
                        children: [
                          KSwatch(
                            macro: KMacro.carbs,
                            value: per.carbs.round().toString(),
                          ),
                          const SizedBox(width: KSpace.s3),
                          KSwatch(
                            macro: KMacro.protein,
                            value: per.protein.round().toString(),
                          ),
                          const SizedBox(width: KSpace.s3),
                          KSwatch(
                            macro: KMacro.fat,
                            value: '${per.fat.round()} g',
                          ),
                        ],
                      ),
                      const SizedBox(height: KSpace.s1),
                      Text(
                        'Carbs, protein, fat',
                        style: KType.caption.copyWith(color: k.ink2),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
