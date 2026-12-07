import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/user_repository.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_user_usecase.dart';
import 'package:opennutritracker/features/onboarding/domain/onboarding_saver.dart';

import '../helpers/recording_add_weight_log_usecase.dart';

/// Fake repository whose every write returns a Future controlled by an
/// external Completer. Lets us assert that `OnboardingSaver.save`
/// only resolves when the inner Hive writes have actually finished.
class _FakeUserRepository implements UserRepository {
  final Completer<void> writeCompleter = Completer<void>();
  bool writeStarted = false;

  @override
  Future<void> updateUserData(userEntity) async {
    writeStarted = true;
    await writeCompleter.future;
  }

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

class _FakeConfigRepository implements ConfigRepository {
  // The policy acceptance is written right after the user; it's not part of
  // the race under test, so it resolves immediately.
  @override
  Future<void> setConfigHasAcceptedPolicy(bool _) async {}

  // Cleared at the end of real onboarding so a post-demo profile can never
  // keep showing the sample-data banner. Not part of the race under test.
  @override
  Future<void> setIsDemoData(bool _) async {}

  // Stamped alongside the policy acceptance, so someone onboarding now is
  // never told the document they just read has changed (#887). Written after
  // the race under test, resolves immediately.
  @override
  Future<void> setConfigPolicyNoticeRevisionSeen(int _) async {}

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  group('OnboardingSaver.save await chain', () {
    late _FakeUserRepository userRepo;
    late _FakeConfigRepository configRepo;
    late RecordingAddWeightLogUsecase weightLog;
    late OnboardingSaver bloc;

    setUp(() {
      userRepo = _FakeUserRepository();
      configRepo = _FakeConfigRepository();
      bloc = OnboardingSaver(
        AddUserUsecase(userRepo),
        AddConfigUsecase(configRepo),
        weightLog = RecordingAddWeightLogUsecase(),
      );
    });

    UserEntity makeUser() => UserEntity(
      birthday: DateTime(1990, 6, 15),
      heightCM: 165,
      weightKG: 70,
      gender: UserGenderEntity.female,
      goal: UserWeightGoalEntity.loseWeight,
      pal: UserPALEntity.sedentary,
    );

    test('save does not resolve until the user write completes', () async {
      // Regression: save was `void ... async` and did not
      // await `_addUserUsecase.addUser(...)`. The onboarding screen then
      // navigated away before the user had been written to Hive, and the
      // home screen recomputed kcal against the dummy default user.

      final saveFuture = bloc.save(makeUser());

      // Yield once so the bloc has a chance to start the inner write.
      await Future<void>.delayed(Duration.zero);
      expect(
        userRepo.writeStarted,
        isTrue,
        reason: 'bloc must start the user write immediately',
      );

      bool resolved = false;
      // ignore: unawaited_futures
      saveFuture.then((_) => resolved = true);

      // Without completing the user write, save must not be
      // done — proves the bloc actually awaits the write.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(resolved, isFalse, reason: 'save must await the user write');

      // Complete the write; save should now resolve.
      userRepo.writeCompleter.complete();
      await saveFuture;
      expect(resolved, isTrue);
    });

    test('the onboarding weight starts the weight history (#1367)', () async {
      // Without it, Weight history opened empty on a profile that plainly
      // had a weight, and Add entry offered a made-up 70 kg.
      userRepo.writeCompleter.complete();

      await bloc.save(makeUser()..weightKG = 65);

      final now = DateTime.now();
      expect(weightLog.entries, [
        WeightLogEntity(
          date: DateTime(now.year, now.month, now.day),
          weightKg: 65,
        ),
      ]);
    });
  });
}
