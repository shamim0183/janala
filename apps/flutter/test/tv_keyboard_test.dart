import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/ui/tv_keyboard.dart';

void main() {
  testWidgets('TvKeyboard inserts letters, digits, space, backspace, clear, and triggers onDone', (tester) async {
    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);
    final seen = <String>[];
    var doneCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            child: TvKeyboard(
              controller: ctrl,
              onChanged: seen.add,
              onDone: () => doneCalls++,
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('k'));
    await tester.tap(find.text('g'));
    await tester.tap(find.text('f'));
    await tester.tap(find.byIcon(Icons.space_bar_rounded));
    await tester.tap(find.text('2'));
    await tester.pump();
    expect(ctrl.text, 'kgf 2');

    await tester.tap(find.byIcon(Icons.backspace_outlined));
    await tester.pump();
    expect(ctrl.text, 'kgf ');

    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pump();
    expect(doneCalls, 1);

    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    await tester.pump();
    expect(ctrl.text, '');
    expect(seen.last, '');
  });
}
