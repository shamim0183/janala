import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/features/playback/domain/sub_position.dart';

void main() {
  test('press lands on the subtitles only near them', () {
    // 1000 px tall, normal place: bottom edge at 976
    expect(onSubtitles(950, 1000, 0), isTrue);
    expect(onSubtitles(800, 1000, 0), isTrue);
    expect(onSubtitles(400, 1000, 0), isFalse);
    // lifted 0.3: bottom edge at 676
    expect(onSubtitles(650, 1000, 0.3), isTrue);
    expect(onSubtitles(950, 1000, 0.3), isFalse);
  });

  test('drag moves and stays inside the picture', () {
    expect(liftAfterDrag(0, 900, 700, 1000), closeTo(0.2, 1e-9));
    expect(liftAfterDrag(0.2, 700, 900, 1000), closeTo(0, 1e-9));
    expect(liftAfterDrag(0, 900, 0, 1000), subLiftMax);
    expect(liftAfterDrag(0.1, 500, 900, 1000), 0);
  });

  test('remote steps and mpv position', () {
    expect(liftStep(0, true), 0.05);
    expect(liftStep(0, false), 0);
    expect(liftStep(0.7, true), 0.7);
    expect(mpvSubPos(0), 100);
    expect(mpvSubPos(0.3), 70);
    expect(subBottomPx(0.5, 1000), 524);
  });
}
