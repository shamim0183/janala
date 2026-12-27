import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/sleep_timer.dart';
import 'package:janala_next/ui/app.dart';
import 'package:janala_next/ui/sleep_ui.dart';

void main() {
  final player = Object();
  var stopped = 0;

  Future<void> open(WidgetTester tester) async {
    SleepTimer.clock = () => Duration(microseconds: tester.binding.clock.now().microsecondsSinceEpoch);
    stopped = 0;
    SleepTimer.wake();
    SleepTimer.add(player, plays: () => true, stop: () => stopped++);
    addTearDown(() {
      SleepTimer.set(0);
      SleepTimer.remove(player);
      AppState.tv = false;
    });
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => Stack(children: [child!, const SleepCard()]),
      home: Scaffold(body: Builder(builder: (context) => TextButton(autofocus: true, onPressed: () => pickSleep(context), child: SleepBuilder(builder: (_) => Text(sleepShort() ?? 'timer'))))),
    ));
  }

  testWidgets('pick 30 minutes: a card in the last minute, then the player stops', (tester) async {
    await open(tester);
    await tester.tap(find.text('timer'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).at(1));
    await tester.pumpAndSettle();
    expect(SleepTimer.minutes, 30);
    await tester.pump(const Duration(minutes: 28));
    expect(find.byType(FilledButton), findsNothing);
    await tester.pump(const Duration(seconds: 70));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(FilledButton), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    await tester.pump();
    expect(stopped, 1);
    expect(SleepTimer.asleep, isTrue);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('TV remote: OK keeps playing, Back only puts the card away', (tester) async {
    await open(tester);
    AppState.tv = true;
    SleepTimer.set(1);
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('(OK)'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(SleepTimer.minutes, SleepTimer.more);
    expect(find.byType(ListTile), findsNothing); // the button under the cursor was not pressed
    expect(find.textContaining('(OK)'), findsNothing);
    SleepTimer.set(1);
    await tester.pump(const Duration(seconds: 2));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.textContaining('(OK)'), findsNothing);
    await tester.pump(const Duration(minutes: 1));
    expect(stopped, 1);
  });

  testWidgets('nothing plays: no card, and nobody is asleep', (tester) async {
    await open(tester);
    SleepTimer.remove(player);
    SleepTimer.set(1);
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(FilledButton), findsNothing);
    await tester.pump(const Duration(minutes: 1));
    expect((SleepTimer.minutes, SleepTimer.asleep, stopped), (0, false, 0));
  });
}
