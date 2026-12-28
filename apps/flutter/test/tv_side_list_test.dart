// TV remote in live TV: ↑ ↓ change the channel at once, a held button jumps far, ← → change the category (Normal: sideSteps.test.ts).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/features/live_tv/presentation/widgets/tv_side_list.dart';
import 'package:shared_preferences/shared_preferences.dart';

Channel _c(String n) => Channel(id: 's|$n', serverId: 's', name: n, url: 'http://x/$n');

void main() {
  test('steps: round on one press, a held button stops at the ends', () {
    expect(sideStepAt(9, 1, 10, held: false), 0);
    expect(sideStepAt(0, -1, 10, held: false), 9);
    expect(sideStepAt(95, 10, 100, held: true), 99);
    expect(sideStepAt(4, -10, 100, held: true), 0);
    expect(sideStepAt(-1, 1, 10, held: false), 0);
    expect(sideStepAt(-1, 1, 0, held: false), -1);
  });

  testWidgets('the remote goes through the side list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Engine.prefs = await SharedPreferences.getInstance();
    final a = [for (var i = 1; i <= 40; i++) _c('Alpha $i')];
    final b = [_c('Sports A'), _c('Sports B')];
    Engine.channels.value = [...a, ...b];
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(960, 540);
    addTearDown(tester.view.reset);
    final key = GlobalKey<TvSideListState>();
    var playing = a[0];
    var tab = 'A';
    final picked = <String>[];
    late StateSetter redraw;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (_, set) {
          redraw = set;
          return TvSideList(
            key: key,
            tabs: () => const ['A', '__fav__', 'B'],
            tab: () => tab,
            listOf: (g) => g == 'A' ? a : (g == 'B' ? b : const []),
            playingId: playing.id,
            isFav: (_) => false,
            onPick: (c, g) => redraw(() {
              picked.add(c.name);
              playing = c;
              tab = g;
            }),
          );
        }),
      ),
    ));
    final side = key.currentState!;
    // three quick presses open one channel, not three
    for (var i = 0; i < 3; i++) {
      side.move(1);
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(picked, isEmpty);
    await tester.pump(TvSideList.rest);
    expect(picked, ['Alpha 4']);
    expect(find.text('LIVE'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // OK doesn't wait
    side.move(-1);
    side.ok();
    expect(picked.last, 'Alpha 3');
    await tester.pump();
    // another category (the empty one is skipped): the channel on screen stays until one is picked there
    side.tab(1);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Sports A'), findsWidgets);
    expect(picked.length, 2);
    side.move(1);
    await tester.pump(TvSideList.rest);
    expect(picked.last, 'Sports A');
    expect(tab, 'B');
    // left alone it goes away
    await tester.pump(TvSideList.idle);
    expect(side.isOpen, isFalse);
    // back in the long list, a held button gets to the end and stops there
    redraw(() {
      tab = 'A';
      playing = a[0];
    });
    await tester.pump();
    for (var i = 0; i < 40; i++) {
      side.move(1, repeat: i > 0);
    }
    await tester.pump(TvSideList.rest);
    expect(picked.last, 'Alpha 40');
    await tester.pump(TvSideList.idle);
  });
}
