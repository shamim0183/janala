import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/catalog.dart';
import 'package:janala_next/core/search.dart';
import 'package:janala_next/core/types.dart';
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

  testWidgets('TvKeyboard activates focused key on all 4 Android TV OK keys (select, enter, numpadEnter, gameButtonA)', (tester) async {
    final ctrl = TextEditingController();
    final firstKey = FocusNode();
    addTearDown(() {
      ctrl.dispose();
      firstKey.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 800,
            child: TvKeyboard(
              controller: ctrl,
              firstKeyNode: firstKey,
              autofocusFirst: true,
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(firstKey.hasFocus, isTrue);

    for (final key in [
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.numpadEnter,
      LogicalKeyboardKey.gameButtonA,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }
    expect(ctrl.text, 'qqqq');
  });

  test('suggestTitles returns instant deduplicated prefix and word-start matches', () {
    final cat = buildCatalog([
      RawItem(serverId: 's1', ref: '1', title: 'Avengers: Endgame', year: 2019, type: 'movie'),
      RawItem(serverId: 's2', ref: '1b', title: 'Avengers: Endgame', year: 2019, type: 'movie'),
      RawItem(serverId: 's1', ref: '2', title: 'Avengers: Infinity War', year: 2018, type: 'movie'),
      RawItem(serverId: 's1', ref: '3', title: 'The Avengers', year: 2012, type: 'movie'),
      RawItem(serverId: 's1', ref: '4', title: 'Avatar', year: 2009, type: 'movie'),
    ]);

    expect(suggestTitles(cat, 'av'), ['Avengers: Endgame', 'Avengers: Infinity War', 'Avatar', 'The Avengers']);
    expect(suggestTitles(cat, 'aven'), ['Avengers: Endgame', 'Avengers: Infinity War', 'The Avengers']);
    expect(suggestTitles(cat, ''), isEmpty);
  });
}
