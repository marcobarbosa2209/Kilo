import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/remote_search_cache_data_source.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/id_generator.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';
import 'package:opennutritracker/core/utils/user_image_storage.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/edit_meal/presentation/bloc/edit_meal_bloc.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';

final _log = Logger('FoodPhotoSheet');

/// Kilo: Food photo. Take, choose, switch back to the database photo or
/// remove your own. Returns the food with its photo changed, or null when
/// nothing changed.
///
/// Where the change is kept (when [persist] is true):
/// - a custom food in the library: the library record, through
///   `EditMealBloc.saveCustomMeal` (which also refreshes a star on it);
/// - a database food: the cached copy in `RemoteSearchCacheDataSource`, and
///   the favourite snapshot when it is starred.
/// Foods already logged keep the photo they were logged with.
/// Pass `persist: false` for a food that is not saved yet (Create food):
/// only the file is written and the caller stores the returned slug.
Future<MealEntity?> showFoodPhotoSheet(
  BuildContext context,
  MealEntity meal, {
  bool persist = true,
}) async {
  await LocalPhoto.warmUp();
  if (!context.mounted) return null;
  return showKSheet<MealEntity>(
    context: context,
    title: 'Food photo',
    scrollable: true,
    builder: (_) => _FoodPhotoBody(meal: meal, persist: persist),
  );
}

class _FoodPhotoBody extends StatefulWidget {
  final MealEntity meal;
  final bool persist;

  const _FoodPhotoBody({required this.meal, required this.persist});

  @override
  State<_FoodPhotoBody> createState() => _FoodPhotoBodyState();
}

class _FoodPhotoBodyState extends State<_FoodPhotoBody> {
  late MealEntity _meal = widget.meal;
  bool _busy = false;
  String? _error;

  String? get _remoteUrl {
    final url = _meal.mainImageUrl ?? _meal.thumbnailImageUrl;
    return url != null && url.startsWith('http') ? url : null;
  }

  bool get _hasOwn => _meal.localImagePath != null;

  ImageProvider? get _image {
    if (_hasOwn) return LocalPhoto.of(_meal.localImagePath);
    final url = _remoteUrl;
    return url == null ? null : NetworkImage(url);
  }

  MealEntity _withPhoto(String? slug) => MealEntity(
    code: _meal.code,
    name: _meal.name,
    brands: _meal.brands,
    thumbnailImageUrl: _meal.thumbnailImageUrl,
    mainImageUrl: _meal.mainImageUrl,
    url: _meal.url,
    mealQuantity: _meal.mealQuantity,
    mealUnit: _meal.mealUnit,
    servingQuantity: _meal.servingQuantity,
    servingUnit: _meal.servingUnit,
    servingSize: _meal.servingSize,
    nutriments: _meal.nutriments,
    source: _meal.source,
    backendSource: _meal.backendSource,
    machineTranslatedName: _meal.machineTranslatedName,
    servingSizeIsLocalized: _meal.servingSizeIsLocalized,
    portions: _meal.portions,
    portionsUnavailable: _meal.portionsUnavailable,
    localImagePath: slug,
    detailed: _meal.detailed,
  );

  Future<void> _persist(MealEntity before, MealEntity after) async {
    if (!widget.persist) return;
    if (after.source == MealSourceEntity.custom) {
      final key = before.code ?? before.name;
      final inLibrary = locator<CustomMealDataSource>().getAllCustomMeals().any(
        (m) => (m.code ?? m.name) == key,
      );
      if (inLibrary) {
        await locator<EditMealBloc>().saveCustomMeal(after, previous: before);
      }
      return;
    }
    await locator<RemoteSearchCacheDataSource>().cache(
      MealDBO.fromMealEntity(after),
    );
    await withTrackedDayLock(
      () => locator<FavouriteMealRepository>().moveFavourite(before, after),
    );
  }

  Future<void> _apply(Future<String?> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final before = _meal;
    try {
      final slug = await work();
      final after = _withPhoto(slug);
      await _persist(before, after);
      if (!mounted) return;
      setState(() {
        _meal = after;
        _busy = false;
      });
      Navigator.of(context).pop(_meal);
    } catch (e, s) {
      _log.warning('Food photo change failed', e, s);
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'The photo was not saved. Try again.';
        });
      }
    }
  }

  Future<void> _pick(ImageSource source) async {
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: source);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = source == ImageSource.camera
              ? 'The camera is not available. Allow it in Settings.'
              : 'The library is not available. Allow it in Settings.';
        });
      }
      return;
    }
    if (file == null) return;
    final path = file.path;
    await _apply(
      () => LocalPhoto.import(_meal.code ?? IdGenerator.getUniqueID(), path),
    );
  }

  Future<void> _clear() => _apply(() async {
    final slug = _meal.localImagePath;
    if (slug != null) {
      await LocalPhoto.evict(slug);
      await UserImageStorage.delete(slug);
    }
    return null;
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final image = _image;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KPhoto(
          image: image,
          large: true,
          addLabel: _remoteUrl != null
              ? 'Photo from Open Food Facts'
              : 'No photo yet',
          semanticsLabel: 'Current photo of ${_meal.name ?? 'this food'}',
        ),
        const SizedBox(height: KSpace.s4),
        if (_error != null) ...[
          KBanner(_error!, over: true),
          const SizedBox(height: KSpace.s3),
        ],
        IgnorePointer(
          ignoring: _busy,
          child: Opacity(
            opacity: _busy ? 0.5 : 1,
            child: KList(
              topRule: true,
              children: [
                KRow(
                  lead: const KLeadIcon(KIcons.camera),
                  title: 'Take photo',
                  chevron: true,
                  semanticsId: 'food-photo-take',
                  onTap: () => _pick(ImageSource.camera),
                ),
                KRow(
                  lead: const KLeadIcon(KIcons.image),
                  title: 'Choose from library',
                  chevron: true,
                  semanticsId: 'food-photo-library',
                  onTap: () => _pick(ImageSource.gallery),
                ),
                if (_remoteUrl != null)
                  KRow(
                    lead: const KLeadIcon(KIcons.arrowsClockwise),
                    title: 'Use the database photo',
                    sub: 'From Open Food Facts',
                    semanticsId: 'food-photo-database',
                    trailing: _hasOwn
                        ? null
                        : Icon(KIcons.check, size: 24, color: k.ink),
                    onTap: _hasOwn ? _clear : null,
                  ),
                if (_hasOwn)
                  KRow(
                    lead: Container(
                      width: KLayout.thumbSm,
                      height: KLayout.thumbSm,
                      decoration: BoxDecoration(
                        color: k.bgSunken,
                        borderRadius: BorderRadius.circular(KRadius.sm),
                      ),
                      child: Icon(KIcons.trash, size: 20, color: k.over),
                    ),
                    title: 'Remove photo',
                    titleStyle: KType.body.copyWith(color: k.over),
                    semanticsId: 'food-photo-remove',
                    onTap: _clear,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: KSpace.s4),
        Text(
          'Your own photo replaces the database photo for this food, in '
          'your app only. It is saved small, about 60 KB.',
          style: KType.label.copyWith(color: k.ink2),
        ),
      ],
    );
  }
}
