import 'package:opennutritracker/features/label_scan/domain/label_photo_preparer.dart';

/// The label frame is 4:5 (width : height) on screen.
const labelFrameAspect = 4 / 5;

/// The part of a photo that is visible inside a frame when the photo is shown
/// "cover" style (scaled to fill the frame, centred, overflow cut off).
///
/// [imageAspect] and [frameAspect] are width / height. The result is the
/// fractional rectangle to crop so the saved photo is exactly what the frame
/// showed.
CropRect coverCrop({required double frameAspect, required double imageAspect}) {
  if (imageAspect <= 0 || frameAspect <= 0) return const CropRect(0, 0, 1, 1);
  if (frameAspect > imageAspect) {
    // Frame is wider than the photo: full width, a band of the height.
    final h = imageAspect / frameAspect;
    return CropRect(0, (1 - h) / 2, 1, h);
  }
  final w = frameAspect / imageAspect;
  return CropRect((1 - w) / 2, 0, w, 1);
}
