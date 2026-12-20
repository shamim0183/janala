import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/features/playback/domain/pip_shape.dart';

void main() {
  const sw = 2400.0, sh = 1080.0; // 20:9 phone

  test('Fit and unknown sizes', () {
    expect(pipAspect(0, 1920, 1080, sw, sh), closeTo(16 / 9, 0.001));
    expect(pipAspect(0, 1440, 1080, sw, sh), closeTo(4 / 3, 0.001));
    expect(pipAspect(0, 1080, 1920, sw, sh), closeTo(0.5625, 0.001)); // upright phone video
    expect(pipAspect(0, 0, 0, sw, sh), closeTo(16 / 9, 0.001));
  });

  test('Crop / Stretch follow the full screen, 16:9 and 4:3 are fixed', () {
    expect(pipAspect(1, 1920, 800, sw, sh), closeTo(sw / sh, 0.001));
    expect(pipAspect(2, 1440, 1080, sw, sh), closeTo(sw / sh, 0.001));
    expect(pipAspect(3, 1920, 800, sw, sh), closeTo(16 / 9, 0.001));
    expect(pipAspect(4, 1920, 800, sw, sh), closeTo(4 / 3, 0.001));
  });

  test('stays inside Android limits', () {
    expect(pipAspect(0, 1920, 800, sw, sh), pipMax); // 2.4:1 movie
    expect(pipAspect(0, 500, 2000, sw, sh), pipMin);
  });
}
