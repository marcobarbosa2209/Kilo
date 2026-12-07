import 'package:flutter/widgets.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/presentation/exercise_media.dart';

/// The 36 or 48 pt still of an exercise looked up by id (cached after the
/// first read). The barbell icon shows until it is known.
class WorkoutStill extends StatefulWidget {
  final String exerciseId;
  final bool small;

  const WorkoutStill(this.exerciseId, {super.key, this.small = true});

  @override
  State<WorkoutStill> createState() => _WorkoutStillState();
}

class _WorkoutStillState extends State<WorkoutStill> {
  static final Map<String, Exercise?> _cache = {};

  Exercise? _exercise;

  @override
  void initState() {
    super.initState();
    _exercise = _cache[widget.exerciseId];
    if (!_cache.containsKey(widget.exerciseId)) _load();
  }

  Future<void> _load() async {
    final id = widget.exerciseId;
    final e = await locator<TrainRepository>().exerciseById(id);
    _cache[id] = e;
    if (mounted) setState(() => _exercise = e);
  }

  @override
  Widget build(BuildContext context) {
    final e = _exercise;
    return KExerciseThumb(
      small: widget.small,
      image: e == null ? null : exerciseStill(e),
    );
  }
}
