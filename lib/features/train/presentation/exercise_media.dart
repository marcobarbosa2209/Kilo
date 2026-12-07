import 'package:flutter/widgets.dart';
import 'package:opennutritracker/features/log_food/presentation/local_photo.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';

/// The still of an exercise for a list or as the GIF's placeholder: the
/// bundled image, or his own photo; null shows the barbell icon.
ImageProvider? exerciseStill(Exercise e) {
  final image = e.image;
  if (image != null) return AssetImage('assets/exercises/images/$image');
  return LocalPhoto.of(e.localImagePath);
}

/// "Upper back. Barbell": main muscle (else body part), then equipment.
String exerciseSub(Exercise e) {
  final first = Exercise.capitalise(
    (e.target == null || e.target!.isEmpty) ? e.bodyPart : e.target!,
  );
  return '$first. ${Exercise.capitalise(e.equipment)}';
}

/// The ten body parts of the dataset, as stored, in the design's order.
const exerciseBodyParts = [
  'back',
  'chest',
  'shoulders',
  'upper arms',
  'lower arms',
  'upper legs',
  'lower legs',
  'waist',
  'cardio',
  'neck',
];
