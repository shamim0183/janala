// TV remote: the arrows move between posters and buttons, OK (select) / Enter opens them,
// and the hidden tabs never take the remote.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/ui/widgets.dart';

Widget _app(Widget child) => MaterialApp(
      shortcuts: {...WidgetsApp.defaultShortcuts, const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent()},
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('arrows move along a row of posters, OK opens the one in focus', (tester) async {
    final opened = <int>[];
    await tester.pumpWidget(_app(Row(children: [
      for (var i = 0; i < 3; i++)
        SizedBox(width: 100, height: 150, child: Pressable(autofocus: i == 0, onTap: () => opened.add(i), child: Text('p$i'))),
    ])));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.select); // the remote's OK
    await tester.pumpAndSettle();
    expect(opened, [1]);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(opened, [1, 2]);
  });

  testWidgets('a tap still works on a phone', (tester) async {
    var n = 0;
    await tester.pumpWidget(_app(Center(child: Pressable(onTap: () => n++, child: const SizedBox(width: 80, height: 80, child: Text('x'))))));
    await tester.tap(find.text('x'));
    expect(n, 1);
  });

  testWidgets('the remote scrolls a long row to keep the poster in view', (tester) async {
    final ctrl = ScrollController();
    await tester.pumpWidget(_app(SizedBox(
      height: 160,
      child: ListView.builder(
        controller: ctrl,
        scrollDirection: Axis.horizontal,
        itemCount: 30,
        itemBuilder: (_, i) => SizedBox(width: 120, child: Pressable(autofocus: i == 0, onTap: () {}, child: Text('p$i'))),
      ),
    )));
    await tester.pumpAndSettle();
    for (var i = 0; i < 12; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
    }
    expect(ctrl.offset, greaterThan(500));
  });

  testWidgets('hidden tabs do not take the remote', (tester) async {
    final hits = <String>[];
    await tester.pumpWidget(_app(IndexedStack(index: 0, children: [
      ExcludeFocus(excluding: false, child: Pressable(autofocus: true, onTap: () => hits.add('shown'), child: const Text('a'))),
      ExcludeFocus(excluding: true, child: Pressable(onTap: () => hits.add('hidden'), child: const Text('b'))),
    ])));
    await tester.pumpAndSettle();
    for (final k in [LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.tab]) {
      await tester.sendKeyEvent(k);
      await tester.pumpAndSettle();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(hits, ['shown']);
  });
}
