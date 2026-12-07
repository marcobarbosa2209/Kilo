import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/add_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/add_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/url_const.dart';

/// Writes what first run collected: the profile, its first weight and the
/// flags the rest of the app reads.
class OnboardingSaver {
  final AddUserUsecase _addUserUsecase;
  final AddConfigUsecase _addConfigUsecase;
  final AddWeightLogUsecase _addWeightLogUsecase;

  OnboardingSaver(
    this._addUserUsecase,
    this._addConfigUsecase,
    this._addWeightLogUsecase,
  );

  Future<void> save(UserEntity userEntity) async {
    await _addUserUsecase.addUser(userEntity);
    // The weight given here is the first reading, not only the profile's
    // current value: without it Weight history opened empty on a profile
    // that plainly has a weight (#1367). The log is keyed by day and every
    // path back into onboarding wipes it first, so this never doubles up.
    final now = DateTime.now();
    await _addWeightLogUsecase.addEntry(
      WeightLogEntity(
        date: DateTime(now.year, now.month, now.day),
        weightKg: userEntity.weightKG,
      ),
    );
    // Config flags older parts of ONT still read: the policy acceptance and
    // its revision (so no change notice is shown to a new user), and demo
    // data off so a real profile is never treated as seeded.
    await _addConfigUsecase.setConfigHasAcceptedPolicy(true);
    await _addConfigUsecase.setConfigPolicyNoticeRevisionSeen(
      URLConst.policyRevision,
    );
    await _addConfigUsecase.setConfigIsDemoData(false);
  }
}
