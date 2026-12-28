import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/engine/live_switch.dart';
import 'package:janala_next/features/live_tv/presentation/widgets/live_guide.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('phone held sideways: the channels cover less than a third of the picture, search opens in their row', (tester) async {
    final ch = [for (var i = 1; i < 9; i++) Channel(id: 's|$i', serverId: 's', name: 'Channel $i', url: 'http://x/$i')];
    SharedPreferences.setMockInitialValues({'live:favs': [liveKey(ch[0]), liveKey(ch[1])]});
    Engine.prefs = await SharedPreferences.getInstance();
    Engine.channels.value = ch;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(640, 360);
    addTearDown(tester.view.reset);
    Channel? picked;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          const Spacer(),
          LiveGuide(playingId: ch[0].id, onPick: (c) => picked = c, strip: true, compact: true, initialGroup: '__fav__'),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(LiveGuide)).height, lessThan(120));
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Channel 2').last);
    expect(picked?.id, 's|2');
    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.close_rounded).first);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });
}
