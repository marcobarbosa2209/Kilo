import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:opennutritracker/core/data/data_source/config_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_activity_template_data_source.dart';
import 'package:opennutritracker/core/data/data_source/custom_activity_template_dbo.dart';
import 'package:opennutritracker/core/data/data_source/custom_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/favourite_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/intake_data_source.dart';
import 'package:opennutritracker/core/data/data_source/recipe_data_source.dart';
import 'package:opennutritracker/core/data/data_source/saved_meal_data_source.dart';
import 'package:opennutritracker/core/data/data_source/tracked_day_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_data_source.dart';
import 'package:opennutritracker/core/data/data_source/user_activity_dbo.dart';
import 'package:opennutritracker/core/data/data_source/weight_log_data_source.dart';
import 'package:opennutritracker/core/data/dbo/config_dbo.dart';
import 'package:opennutritracker/core/data/dbo/favourite_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/intake_dbo.dart';
import 'package:opennutritracker/core/data/dbo/meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/recipe_dbo.dart';
import 'package:opennutritracker/core/data/dbo/saved_meal_dbo.dart';
import 'package:opennutritracker/core/data/dbo/tracked_day_dbo.dart';
import 'package:opennutritracker/core/data/dbo/weight_log_dbo.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/custom_activity_template_repository.dart';
import 'package:opennutritracker/core/data/repository/favourite_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/intake_repository.dart';
import 'package:opennutritracker/core/data/repository/recipe_repository.dart';
import 'package:opennutritracker/core/data/repository/saved_meal_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/weight_log_repository.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/settings/domain/usecase/export_data_usecase.dart';
import 'package:opennutritracker/features/settings/domain/usecase/import_data_usecase.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/export_import_bloc.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import '../helpers/fake_hive_db_provider.dart';
import '../helpers/hive_test_setup.dart';

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root;
}

final class _PickedFile extends PlatformFile {
  _PickedFile(this.name, this.uri);

  @override
  final String name;

  @override
  final Uri uri;

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => null;

  @override
  Future<int> length() => File(path!).length();

  @override
  Future<Uint8List> readAsBytes() => File(path!).readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() => File(path!).openRead().cast();
}

final _boxless = FakeHiveDBProvider();

class _EmptyUserActivityRepository extends UserActivityRepository {
  _EmptyUserActivityRepository() : super(UserActivityDataSource(_boxless));
  @override
  Future<List<UserActivityDBO>> getAllUserActivityDBO() async => [];
  @override
  Future<void> upsertAllUserActivityDBOs(List<UserActivityDBO> dbos) async {}
}

class _EmptyIntakeRepository extends IntakeRepository {
  _EmptyIntakeRepository() : super(IntakeDataSource(_boxless));
  @override
  Future<List<IntakeDBO>> getAllIntakesDBO() async => [];
  @override
  Future<void> upsertAllIntakeDBOs(List<IntakeDBO> intakeDBOs) async {}
}

class _EmptyTrackedDayRepository extends TrackedDayRepository {
  _EmptyTrackedDayRepository() : super(TrackedDayDataSource(_boxless));
  @override
  Future<List<TrackedDayDBO>> getAllTrackedDaysDBO() async => [];
  @override
  Future<void> addAllTrackedDays(List<TrackedDayDBO> trackedDaysDBO) async {}
}

class _EmptyRecipeRepository extends RecipeRepository {
  _EmptyRecipeRepository() : super(RecipeDataSource(_boxless));
  @override
  List<RecipeDBO> getAllRecipesDBO() => [];
  @override
  Future<void> addAllRecipeDBOs(List<RecipeDBO> recipes) async {}
}

class _EmptyCustomMealDataSource extends CustomMealDataSource {
  _EmptyCustomMealDataSource() : super(_boxless);
  @override
  List<MealDBO> getAllCustomMeals() => [];
}

class _EmptyWeightLogRepository extends WeightLogRepository {
  _EmptyWeightLogRepository() : super(WeightLogDataSource(_boxless));
  @override
  Future<List<WeightLogDBO>> getAllEntriesDBO() async => [];
  @override
  Future<void> addAllEntries(List<WeightLogDBO> entries) async {}
}

class _EmptyTemplateRepository extends CustomActivityTemplateRepository {
  _EmptyTemplateRepository()
    : super(CustomActivityTemplateDataSource(_boxless));
  @override
  Future<List<CustomActivityTemplateDBO>> allTemplateDBOs() async => [];
  @override
  Future<void> upsertAllTemplateDBOs(
    List<CustomActivityTemplateDBO> templates,
  ) async {}
}

class _EmptyConfigRepository extends ConfigRepository {
  _EmptyConfigRepository() : super(ConfigDataSource(_boxless));
  @override
  Future<ConfigDBO> getConfigDBO() async => ConfigDBO.empty();
  @override
  Future<void> setConfigGoalSettings({
    required double? kcalAdjustment,
    required double? carbGoalPct,
    required double? proteinGoalPct,
    required double? fatGoalPct,
    required Map<String, int>? mealKcalSharesPct,
    required int? dailyWaterGoalMl,
  }) async {}
}

class _EmptyFavouriteRepository extends FavouriteMealRepository {
  _EmptyFavouriteRepository()
    : super(
        FavouriteMealDataSource(_boxless),
        _EmptyCustomMealDataSource(),
        RecipeDataSource(_boxless),
      );

  @override
  Future<List<FavouriteMealDBO>> getAllFavouritesDBO() async => [];

  @override
  Future<void> addAllFavouriteDBOs(List<FavouriteMealDBO> favourites) async {}
}

MealDBO _mealDbo(String code, String name, double kcal) =>
    MealDBO.fromMealEntity(
      MealEntity(
        code: code,
        name: name,
        url: null,
        mealQuantity: '100',
        mealUnit: 'g',
        servingQuantity: null,
        servingUnit: null,
        servingSize: null,
        nutriments: MealNutrimentsEntity(
          energyKcal100: kcal,
          carbohydrates100: null,
          fat100: null,
          proteins100: null,
          sugars100: null,
          saturatedFat100: null,
          fiber100: null,
        ),
        source: MealSourceEntity.custom,
      ),
    );

SavedMealDBO _saved(String id, String name, {DateTime? deletedAt}) {
  final at = DateTime(2026, 5, 13, 8, 15);
  return SavedMealDBO(
    id: id,
    name: name,
    items: [
      SavedMealItemDBO(
        meal: _mealDbo('c1', 'Oats', 380),
        unit: 'g',
        amount: 60,
      ),
      SavedMealItemDBO(
        meal: _mealDbo('c2', 'Milk', 64),
        unit: 'ml',
        amount: 200,
      ),
    ],
    createdAt: at,
    updatedAt: at,
    deletedAt: deletedAt,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late PathProviderPlatform originalPathProvider;
  late Box<SavedMealDBO> sourceBox;
  late Box<SavedMealDBO> targetBox;

  SavedMealRepository repoOver(Box<SavedMealDBO> box) => SavedMealRepository(
    SavedMealDataSource(FakeHiveDBProvider(savedMealBox: box)),
  );

  setUpAll(() {
    Hive.init('.');
    registerHiveAdaptersOnce();
  });

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('kilo_saved_meals_');
    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(tempRoot.path);
    final tag = DateTime.now().microsecondsSinceEpoch;
    sourceBox = await Hive.openBox<SavedMealDBO>('sm_export_$tag');
    targetBox = await Hive.openBox<SavedMealDBO>('sm_import_$tag');
  });

  tearDown(() async {
    PathProviderPlatform.instance = originalPathProvider;
    await sourceBox.deleteFromDisk();
    await targetBox.deleteFromDisk();
    if (await tempRoot.exists()) await tempRoot.delete(recursive: true);
  });

  Future<Archive> exportFrom(SavedMealRepository saved) =>
      ExportDataUsecase(
        _EmptyUserActivityRepository(),
        _EmptyIntakeRepository(),
        _EmptyTrackedDayRepository(),
        _EmptyRecipeRepository(),
        _EmptyCustomMealDataSource(),
        _EmptyWeightLogRepository(),
        _EmptyTemplateRepository(),
        _EmptyConfigRepository(),
        _EmptyFavouriteRepository(),
        savedMealRepository: saved,
      ).assembleArchive(
        format: ExportFormat.json,
        userActivityJsonFileName: ExportImportBloc.userActivityJsonFileName,
        userIntakeJsonFileName: ExportImportBloc.userIntakeJsonFileName,
        trackedDayJsonFileName: ExportImportBloc.trackedDayJsonFileName,
        recipeJsonFileName: ExportImportBloc.recipeJsonFileName,
        weightLogJsonFileName: ExportImportBloc.weightLogJsonFileName,
        customActivityTemplateJsonFileName:
            ExportImportBloc.customActivityTemplateJsonFileName,
        savedMealJsonFileName: ExportImportBloc.savedMealJsonFileName,
      );

  Future<bool> importInto(SavedMealRepository saved, File zip) =>
      ImportDataUsecase(
        _EmptyUserActivityRepository(),
        _EmptyIntakeRepository(),
        _EmptyTrackedDayRepository(),
        _EmptyRecipeRepository(),
        _EmptyWeightLogRepository(),
        _EmptyTemplateRepository(),
        _EmptyConfigRepository(),
        _EmptyFavouriteRepository(),
        savedMealRepository: saved,
        pickFile: () async => _PickedFile('backup.zip', zip.uri),
      ).importData(
        ExportImportBloc.userActivityJsonFileName,
        ExportImportBloc.userIntakeJsonFileName,
        ExportImportBloc.trackedDayJsonFileName,
        ExportImportBloc.recipeJsonFileName,
        ExportImportBloc.weightLogJsonFileName,
        ExportImportBloc.customActivityTemplateJsonFileName,
        savedMealJsonFileName: ExportImportBloc.savedMealJsonFileName,
      );

  File zipOf(Archive archive) =>
      File('${tempRoot.path}/backup.zip')
        ..writeAsBytesSync(ZipEncoder().encode(archive));

  test('export writes saved_meals.json with the live meals', () async {
    final source = repoOver(sourceBox);
    await source.addAllDBOs([
      _saved('a', 'Breakfast'),
      _saved('b', 'Snack'),
      _saved('gone', 'Deleted', deletedAt: DateTime(2026, 6, 1)),
    ]);

    final archive = await exportFrom(source);

    final entry = archive.findFile('saved_meals.json');
    expect(entry, isNotNull);
    final json =
        jsonDecode(utf8.decode(entry!.content as List<int>)) as List<dynamic>;
    expect(json.map((m) => m['id']), unorderedEquals(['a', 'b']));
    final first =
        json.firstWhere((m) => m['id'] == 'a') as Map<String, dynamic>;
    expect(
      first.keys,
      containsAll(['id', 'name', 'items', 'createdAt', 'updatedAt']),
    );
    expect((first['items'] as List).first['unit'], 'g');
    expect((first['items'] as List).first['meal']['name'], 'Oats');
  });

  test(
    'import restores saved meals and does not duplicate on re-import',
    () async {
      final source = repoOver(sourceBox);
      await source.addAllDBOs([_saved('a', 'Breakfast'), _saved('b', 'Snack')]);
      final zip = zipOf(await exportFrom(source));

      final target = repoOver(targetBox);
      expect(await importInto(target, zip), isTrue);
      expect(await importInto(target, zip), isTrue);

      expect(targetBox.length, 2);
      final restored = target.getAll();
      expect(
        restored.map((m) => m.name),
        unorderedEquals(['Breakfast', 'Snack']),
      );
      final breakfast = restored.firstWhere((m) => m.id == 'a');
      expect(breakfast.items, hasLength(2));
      expect(breakfast.items.last.meal.name, 'Milk');
      expect(breakfast.items.last.amount, 200);
    },
  );

  test('import of a backup without saved_meals.json still succeeds', () async {
    final full = await exportFrom(repoOver(sourceBox));
    final archive = Archive();
    for (final f in full.files) {
      if (f.name != 'saved_meals.json') archive.addFile(f);
    }
    expect(archive.findFile('saved_meals.json'), isNull);

    final target = repoOver(targetBox);
    await target.addAllDBOs([_saved('keep', 'Existing')]);

    expect(await importInto(target, zipOf(archive)), isTrue);
    expect(target.getAll().map((m) => m.id), ['keep']);
  });
}
