import 'package:opennutritracker/core/data/repository/saved_meal_repository.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';
import 'package:opennutritracker/features/saved_meals/domain/entity/saved_meal_entity.dart';

class SaveSavedMealUsecase {
  final SavedMealRepository _repository;
  SaveSavedMealUsecase(this._repository);

  Future<SavedMealEntity> save(String name, List<FoodToLog> foods) =>
      _repository.save(name, foods);
}

class GetSavedMealsUsecase {
  final SavedMealRepository _repository;
  GetSavedMealsUsecase(this._repository);

  List<SavedMealEntity> getAll() => _repository.getAll();
}

class DeleteSavedMealUsecase {
  final SavedMealRepository _repository;
  DeleteSavedMealUsecase(this._repository);

  Future<void> delete(String id) => _repository.delete(id);
  Future<void> restore(String id) => _repository.restore(id);
}

class RenameSavedMealUsecase {
  final SavedMealRepository _repository;
  RenameSavedMealUsecase(this._repository);

  Future<void> rename(String id, String name) => _repository.rename(id, name);
}
