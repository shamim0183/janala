import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/ui/widgets.dart';

/// A finger near the ♥ of a channel tile must hit the ♥, not start the channel (#206).
void main() {
  testWidgets('the ♥ has a 44 px touch area in the corner of the tile, the rest plays', (tester) async {
    var fav = 0, play = 0;
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 120,
          height: 110,
          child: Stack(fit: StackFit.expand, children: [
            GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => play++),
            Positioned(top: 0, right: 0, child: FavCorner(isFav: false, onTap: () => fav++)),
          ]),
        ),
      ),
    ));
    expect(tester.getSize(find.byType(FavCorner)), const Size(44, 44));
    final corner = tester.getTopRight(find.byType(FavCorner));
    await tester.tapAt(corner + const Offset(-40, 40)); // beside the circle
    expect((fav, play), (1, 0));
    await tester.tapAt(corner + const Offset(-60, 60));
    expect((fav, play), (1, 1));
  });
}
