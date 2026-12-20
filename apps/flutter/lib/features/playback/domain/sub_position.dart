/// Subtitle position (#120): how far the subtitles sit above their normal place, as a share of the picture
/// height (0 = normal bottom, [subLiftMax] = high up). Kept for every video, moved by press-and-drag on the
/// subtitles or with the ▲ / ▼ buttons in the Subtitles sheet (TV remote).
const subLiftMax = 0.7;
const subLiftStep = 0.05;

/// the bottom gap under the subtitles in the picture, in pixels
double subBottomPx(double lift, double height) => 24 + lift.clamp(0.0, subLiftMax) * height;

/// a press at [y] (from the top of a picture [height] tall) lands on the subtitles: a band from a quarter of the
/// picture above their bottom edge to a little below it
bool onSubtitles(double y, double height, double lift) {
  if (height <= 0) return false;
  final bottom = height - subBottomPx(lift, height);
  return y >= bottom - height * 0.25 && y <= bottom + height * 0.08;
}

/// the lift after dragging from [startY] to [y]: up = higher
double liftAfterDrag(double startLift, double startY, double y, double height) {
  if (height <= 0) return startLift;
  return (startLift + (startY - y) / height).clamp(0.0, subLiftMax).toDouble();
}

/// ▲ / ▼ on the remote: one step up or down
double liftStep(double lift, bool up) =>
    double.parse((lift + (up ? subLiftStep : -subLiftStep)).clamp(0.0, subLiftMax).toStringAsFixed(2));

/// mpv's `sub-pos` (100 = bottom, 0 = top) for the subtitles mpv draws itself
int mpvSubPos(double lift) => (100 - lift.clamp(0.0, subLiftMax) * 100).round();
