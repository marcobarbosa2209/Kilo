import 'package:hive_ce/hive.dart';

part 'progress_photo_dbo.g.dart';

/// Kilo: one progress photo. Hive type id 40. [localPath] is relative to the
/// documents directory; [weightKg] is the weight logged that day, kept as a
/// caption. Carries id/updatedAt/deletedAt for sync.
@HiveType(typeId: 40)
class ProgressPhotoDBO extends HiveObject {
  @HiveField(0)
  String id;
  @HiveField(1)
  DateTime takenOn;
  @HiveField(2)
  String localPath;
  @HiveField(3)
  double? weightKg;
  @HiveField(4)
  DateTime updatedAt;
  @HiveField(5)
  DateTime? deletedAt;

  ProgressPhotoDBO({
    required this.id,
    required this.takenOn,
    required this.localPath,
    this.weightKg,
    required this.updatedAt,
    this.deletedAt,
  });
}
