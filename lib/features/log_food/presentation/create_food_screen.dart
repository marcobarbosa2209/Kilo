import 'package:flutter/material.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/edit_meal/presentation/bloc/edit_meal_bloc.dart';
import 'package:opennutritracker/features/log_food/domain/salt_sodium.dart';
import 'package:opennutritracker/features/log_food/presentation/food_detail_screen.dart';
import 'package:opennutritracker/features/log_food/presentation/food_photo_sheet.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/features/scanner/scanner_screen.dart';

/// Values to start Create food with. Label scan (Phase 7) passes the values
/// it read and sets [fromLabel], which shows the banner and the title
/// "Check the label". Nutrition values are per 100 g, or per serving when
/// [perServing] is set.
class CreateFoodArgs {
  final MealSlotEntity slot;
  final DateTime day;
  final bool fromLabel;
  final String? name;
  final String? brand;
  final String? barcode;
  final double? servingG;
  final bool perServing;
  final double? kcal;
  final double? fat;
  final double? saturatedFat;
  final double? carbs;
  final double? sugars;
  final double? fibre;
  final double? protein;
  final double? saltG;

  const CreateFoodArgs({
    required this.slot,
    required this.day,
    this.fromLabel = false,
    this.name,
    this.brand,
    this.barcode,
    this.servingG,
    this.perServing = false,
    this.kcal,
    this.fat,
    this.saturatedFat,
    this.carbs,
    this.sugars,
    this.fibre,
    this.protein,
    this.saltG,
  });
}

/// Kilo: Create food. A custom food, saved to the library through ONT's
/// `EditMealBloc.saveCustomMeal`, then opened in Food detail to log.
class CreateFoodScreen extends StatefulWidget {
  final CreateFoodArgs args;

  const CreateFoodScreen({super.key, required this.args});

  @override
  State<CreateFoodScreen> createState() => _CreateFoodScreenState();
}

class _CreateFoodScreenState extends State<CreateFoodScreen> {
  static final _log = Logger('CreateFoodScreen');

  static const _nameKey = 'name';
  static const _servingKey = 'serving';
  static const _kcalKey = 'kcal';

  late final MealEntity _draft = MealEntity.empty();
  late final _name = TextEditingController(text: widget.args.name);
  late final _brand = TextEditingController(text: widget.args.brand);
  late final _serving = TextEditingController(
    text: _text(widget.args.servingG),
  );
  late final _kcal = TextEditingController(text: _text(widget.args.kcal));
  late final _fat = TextEditingController(text: _text(widget.args.fat));
  late final _satFat = TextEditingController(
    text: _text(widget.args.saturatedFat),
  );
  late final _carbs = TextEditingController(text: _text(widget.args.carbs));
  late final _sugars = TextEditingController(text: _text(widget.args.sugars));
  late final _fibre = TextEditingController(text: _text(widget.args.fibre));
  late final _protein = TextEditingController(text: _text(widget.args.protein));
  late final _salt = TextEditingController(text: _text(widget.args.saltG));

  late bool _perServing = widget.args.perServing;
  String? _barcode;
  String? _photoSlug;
  bool _saved = false;
  bool _saving = false;
  bool _saveFailed = false;
  final _errors = <String, String>{};
  final _keys = <String, GlobalKey>{
    _nameKey: GlobalKey(),
    _servingKey: GlobalKey(),
    _kcalKey: GlobalKey(),
  };

  @override
  void initState() {
    super.initState();
    _barcode = widget.args.barcode;
    LocalPhoto.warmUp().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    // A photo picked for a food that was never saved is not kept.
    final slug = _photoSlug;
    if (!_saved && slug != null) UserImageStorage.delete(slug);
    for (final c in [
      _name,
      _brand,
      _serving,
      _kcal,
      _fat,
      _satFat,
      _carbs,
      _sugars,
      _fibre,
      _protein,
      _salt,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _text(double? v) {
    if (v == null) return '';
    final s = v.toStringAsFixed(2);
    return s.contains('.')
        ? s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
        : s;
  }

  static double? _parse(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  /// Null when empty; NaN when something was typed that is not a number
  /// of 0 or more.
  static double? _optional(TextEditingController c) {
    if (c.text.trim().isEmpty) return null;
    final v = _parse(c.text);
    return (v == null || v.isNaN || v.isInfinite || v < 0) ? double.nan : v;
  }

  static const _numberError = 'Enter a number of 0 or more.';

  bool _validate() {
    final errors = <String, String>{};
    if (_name.text.trim().isEmpty) errors[_nameKey] = 'Enter a name.';
    final kcal = _optional(_kcal);
    if (kcal == null) {
      errors[_kcalKey] = 'Enter the energy in kcal.';
    } else if (kcal.isNaN) {
      errors[_kcalKey] = _numberError;
    }
    final serving = _optional(_serving);
    if (serving != null && (serving.isNaN || serving <= 0)) {
      errors[_servingKey] = 'Enter a serving size above 0 g.';
    } else if (_perServing && serving == null) {
      errors[_servingKey] = 'Enter the serving size in g.';
    }
    for (final (key, c) in [
      ('fat', _fat),
      ('satFat', _satFat),
      ('carbs', _carbs),
      ('sugars', _sugars),
      ('fibre', _fibre),
      ('protein', _protein),
      ('salt', _salt),
    ]) {
      final v = _optional(c);
      if (v != null && v.isNaN) errors[key] = _numberError;
    }
    setState(() {
      _errors
        ..clear()
        ..addAll(errors);
    });
    if (errors.isNotEmpty) {
      final first = [
        _nameKey,
        _kcalKey,
        _servingKey,
      ].firstWhere(errors.containsKey, orElse: () => '');
      final ctx = _keys[first]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: context.reduceMotion ? Duration.zero : KMotion.tint,
        );
      }
    }
    return errors.isEmpty;
  }

  MealEntity _build() {
    final serving = _optional(_serving);
    final scale = _perServing ? 100 / serving! : 1.0;
    double? per100(TextEditingController c) {
      final v = _optional(c);
      return v == null ? null : v * scale;
    }

    final salt = _optional(_salt);
    return MealEntity(
      code: (_barcode == null || _barcode!.isEmpty) ? _draft.code : _barcode,
      name: _name.text.trim(),
      brands: _brand.text.trim().isEmpty ? null : _brand.text.trim(),
      url: null,
      mealQuantity: null,
      mealUnit: 'g',
      servingQuantity: serving,
      servingUnit: 'g',
      servingSize: serving == null ? '' : '${_text(serving)} g',
      nutriments: MealNutrimentsEntity(
        energyKcal100: per100(_kcal),
        carbohydrates100: per100(_carbs),
        fat100: per100(_fat),
        proteins100: per100(_protein),
        sugars100: per100(_sugars),
        saturatedFat100: per100(_satFat),
        fiber100: per100(_fibre),
        sodium100: salt == null ? null : saltToSodiumMgPer100(salt * scale),
      ),
      source: MealSourceEntity.custom,
      localImagePath: _photoSlug,
    );
  }

  Future<void> _save() async {
    if (_saving || !_validate()) return;
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    final meal = _build();
    final navigator = Navigator.of(context);
    final host = Navigator.of(context, rootNavigator: true).context;
    final args = widget.args;
    try {
      await locator<EditMealBloc>().saveCustomMeal(meal, previous: _draft);
    } catch (e, s) {
      _log.warning('Saving the food failed', e, s);
      if (mounted) {
        setState(() {
          _saving = false;
          _saveFailed = true;
        });
      }
      return;
    }
    _saved = true;
    if (host.mounted) showKToast(host, 'Food saved');
    navigator.pushReplacement(
      MaterialPageRoute(
        builder: (_) => FoodDetailScreen(
          args: FoodDetailArgs(meal: meal, slot: args.slot, day: args.day),
          onEditPhoto: showFoodPhotoSheet,
        ),
      ),
    );
  }

  Future<void> _editPhoto() async {
    final draft = _build2();
    final updated = await showFoodPhotoSheet(context, draft, persist: false);
    if (updated == null || !mounted) return;
    setState(() => _photoSlug = updated.localImagePath);
  }

  /// The draft the photo sheet works on: only its id, name and photo matter.
  MealEntity _build2() => MealEntity(
    code: _draft.code,
    name: _name.text.trim().isEmpty ? null : _name.text.trim(),
    url: null,
    mealQuantity: null,
    mealUnit: 'g',
    servingQuantity: null,
    servingUnit: 'g',
    servingSize: '',
    nutriments: MealNutrimentsEntity.empty(),
    source: MealSourceEntity.custom,
    localImagePath: _photoSlug,
  );

  Future<void> _pickBarcode() async {
    final result = await Navigator.of(context).pushNamed(
      NavigationOptions.scannerRoute,
      arguments: ScannerScreenArguments.pick(),
    );
    if (result is MealEntity && mounted) {
      final code = result.code;
      if (code != null && code.isNotEmpty) setState(() => _barcode = code);
    }
  }

  Widget _num(
    String key,
    String label,
    TextEditingController c,
    String unit, {
    String? hint,
  }) => KField(
    key: _keys[key],
    label: label,
    controller: c,
    unit: unit,
    numeric: true,
    hint: hint ?? '0',
    error: _errors[key],
    semanticsId: 'create-food-$key',
    onChanged: (_) {
      if (_errors.containsKey(key)) setState(() => _errors.remove(key));
    },
  );

  Widget _pair(Widget a, Widget b) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: a),
      const SizedBox(width: KSpace.s3),
      Expanded(child: b),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final fromLabel = widget.args.fromLabel;
    final basis = _perServing ? 'serving' : '100 g';
    return KPage(
      gap: 0,
      topBar: const KTopBar(),
      actionBar: KActionBar(
        children: [
          KButton(
            'Save food',
            semanticsId: 'create-food-save',
            onPressed: _saving ? null : _save,
          ),
        ],
      ),
      children: [
        KCascade(
          gap: KSpace.s4,
          children: [
            KScreenTitle(fromLabel ? 'Check the label' : 'Create food'),
            if (fromLabel)
              const KBanner(
                'Filled in from your photo. Check each value before saving.',
              ),
            if (_saveFailed)
              const KBanner(
                'The food was not saved. Check the values and try again.',
                over: true,
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                KPhoto(
                  image: LocalPhoto.of(_photoSlug),
                  onTap: _editPhoto,
                  semanticsLabel: 'Add photo',
                ),
                const SizedBox(width: KSpace.s4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Photo (optional)',
                        style: KType.headline.copyWith(color: k.ink),
                      ),
                      const SizedBox(height: KSpace.s1),
                      Text(
                        'Take one or choose one from your library. '
                        'It is saved small, about 60 KB.',
                        style: KType.callout.copyWith(color: k.ink2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            KField(
              key: _keys[_nameKey],
              label: 'Name',
              controller: _name,
              hint: 'Name this food',
              error: _errors[_nameKey],
              semanticsId: 'create-food-name',
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              onChanged: (_) {
                if (_errors.containsKey(_nameKey)) {
                  setState(() => _errors.remove(_nameKey));
                }
              },
            ),
            KField(
              label: 'Brand (optional)',
              controller: _brand,
              hint: 'Brand',
              semanticsId: 'create-food-brand',
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
            ),
            _num(
              _servingKey,
              _perServing ? 'Serving size' : 'Serving size (optional)',
              _serving,
              'g',
              hint: '30',
            ),
            const SizedBox(height: KSpace.s4),
            const KSectionHead('Nutrition'),
            KSegmented<bool>(
              semanticsId: 'create-food-basis',
              options: const [(false, 'Per 100 g'), (true, 'Per serving')],
              selected: _perServing,
              onChanged: (v) => setState(() => _perServing = v),
            ),
            _num(_kcalKey, 'Energy per $basis', _kcal, 'kcal'),
            _pair(
              _num('fat', 'Fat', _fat, 'g'),
              _num('satFat', 'Saturated fat', _satFat, 'g'),
            ),
            _pair(
              _num('carbs', 'Carbs', _carbs, 'g'),
              _num('sugars', 'Sugars', _sugars, 'g'),
            ),
            _pair(
              _num('fibre', 'Fibre', _fibre, 'g'),
              _num('protein', 'Protein', _protein, 'g'),
            ),
            _pair(_num('salt', 'Salt', _salt, 'g'), const SizedBox.shrink()),
            const SizedBox(height: KSpace.s2),
            KList(
              topRule: true,
              children: [
                KRow(
                  lead: const KLeadIcon(KIcons.barcode),
                  title: _barcode == null ? 'Add barcode' : 'Barcode',
                  sub: _barcode ?? 'Optional. Finds this food faster next time',
                  chevron: _barcode == null,
                  trailing: _barcode == null
                      ? null
                      : KIconButton(
                          icon: KIcons.x,
                          label: 'Remove barcode',
                          small: true,
                          semanticsId: 'create-food-barcode-clear',
                          onPressed: () => setState(() => _barcode = null),
                        ),
                  semanticsId: 'create-food-barcode',
                  onTap: _pickBarcode,
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
