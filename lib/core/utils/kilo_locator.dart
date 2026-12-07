import 'package:get_it/get_it.dart';
import 'package:opennutritracker/features/label_scan/data/label_scan_config.dart';
import 'package:opennutritracker/features/progress/data/progress_photo_repository.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/presentation/bloc/active_workout_cubit.dart';
import 'package:opennutritracker/core/data/data_source/saved_meal_data_source.dart';
import 'package:opennutritracker/core/data/repository/saved_meal_repository.dart';
import 'package:opennutritracker/core/domain/usecase/saved_meal_usecases.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/goals/domain/goals_service.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';
import 'package:opennutritracker/features/you/domain/nutrients_service.dart';

/// Kilo registrations, kept out of ONT's locator.dart. Called at the end of
/// `initLocator()`.
void initKiloLocator(GetIt locator) {
  locator.registerLazySingleton<LabelScanSettings>(
    () => LabelScanSettings(locator()),
  );
  locator.registerLazySingleton<TrainRepository>(
    () => TrainRepository(locator()),
  );
  locator.registerLazySingleton<ProgressPhotoRepository>(
    () => ProgressPhotoRepository(locator()),
  );
  locator.registerLazySingleton<ActiveWorkoutCubit>(
    () => ActiveWorkoutCubit(locator()),
  );
  locator.registerLazySingleton<SavedMealDataSource>(
    () => SavedMealDataSource(locator()),
  );
  locator.registerLazySingleton<SavedMealRepository>(
    () => SavedMealRepository(locator()),
  );
  locator.registerLazySingleton<SaveSavedMealUsecase>(
    () => SaveSavedMealUsecase(locator()),
  );
  locator.registerLazySingleton<GetSavedMealsUsecase>(
    () => GetSavedMealsUsecase(locator()),
  );
  locator.registerLazySingleton<DeleteSavedMealUsecase>(
    () => DeleteSavedMealUsecase(locator()),
  );
  locator.registerLazySingleton<RenameSavedMealUsecase>(
    () => RenameSavedMealUsecase(locator()),
  );
  locator.registerLazySingleton<GoalsService>(
    () => GoalsService(
      locator(),
      locator(),
      locator(),
      locator(),
      locator(),
      locator(),
      locator(),
      onChanged: () => refreshAfterFoodWrite(locator),
    ),
  );
  locator.registerLazySingleton<NutrientsService>(
    () => NutrientsService(
      locator(),
      locator(),
      locator(),
      locator(),
      locator(),
      locator(),
      onChanged: () => refreshAfterFoodWrite(locator),
    ),
  );
  locator.registerLazySingleton<LogFoodUsecase>(
    () => LogFoodUsecase(
      locator(),
      locator(),
      locator(),
      locator(),
      locator(),
      locator(),
      onChanged: () => refreshAfterFoodWrite(locator),
    ),
  );
}

/// Refreshes every screen that shows logged food. ONT's blocs stay until
/// their screens are gone; Today reloads directly so it never waits on them.
void refreshAfterFoodWrite(GetIt locator) {
  if (locator.isRegistered<TodayCubit>()) locator<TodayCubit>().load();
  locator<HomeBloc>().add(const LoadItemsEvent());
  locator<DiaryBloc>().add(const LoadDiaryYearEvent());
  locator<CalendarDayBloc>().add(const RefreshCalendarDayEvent());
}
