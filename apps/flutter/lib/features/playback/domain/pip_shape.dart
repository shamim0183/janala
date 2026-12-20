/// Shape of the picture-in-picture window (#40). It used to be 16:9 for every video, so the picture looked
/// squeezed or stretched there. Now it keeps the picture size chosen in the player
/// (`mode`: 0 Fit, 1 Crop, 2 Stretch, 3 16:9, 4 4:3):
/// Fit → the video's own shape (no bars, nothing stretched); Crop / Stretch → the full-screen shape, so the small
/// window shows the same picture as full screen; 16:9 and 4:3 → that shape.
/// Android refuses shapes wider than 2.39:1 or taller than 1:2.39, so the answer stays inside those.
double pipAspect(int mode, double videoW, double videoH, double screenW, double screenH) {
  final video = videoW > 0 && videoH > 0 ? videoW / videoH : 0.0;
  final screen = screenW > 0 && screenH > 0 ? screenW / screenH : 0.0;
  var r = switch (mode) {
    3 => 16 / 9,
    4 => 4 / 3,
    1 || 2 => screen > 0 ? screen : video,
    _ => video,
  };
  if (r <= 0) r = 16 / 9; // size not known yet
  return r.clamp(pipMin, pipMax).toDouble();
}

const pipMax = 2.389, pipMin = 0.419;
