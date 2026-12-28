import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/features/playback/domain/spot_guard.dart';

Duration s(int n) => Duration(seconds: n);

void main() {
  test('locking and unlocking never sends a film back to the start', () {
    final g = SpotGuard();
    expect(g.jumped(s(600), 0), false);
    g.hidden();
    expect(g.jumped(Duration.zero, 1000), true);
    expect(g.spot, s(600));
    expect(g.lost, true);
    expect(g.ask(1000), true);
    expect(g.ask(1300), false);
    expect(g.jumped(s(600), 1500), false);
    expect(g.lost, false);
    g.shown(60000);
    expect(g.jumped(Duration.zero, 62000), true); // the new surface
    expect(g.ask(62000), true);
    expect(g.jumped(s(601), 63000), false);
  });

  test('going to the start by hand, and the next video, stay as they are', () {
    final g = SpotGuard();
    g.jumped(s(600), 0);
    expect(g.jumped(Duration.zero, 1000), false); // never away
    g.jumped(s(600), 2000);
    g.hidden();
    g.shown(3000);
    expect(g.jumped(Duration.zero, 3000 + SpotGuard.settleMs), false); // back for a while
    g.jumped(s(600), 20000);
    g.hidden();
    g.reset(); // next episode while the screen is off
    expect(g.jumped(Duration.zero, 21000), false);
  });
}
