import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/features/sync/presentation/widgets/sync_widgets.dart';
import 'package:janala_next/ui/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> show(WidgetTester tester, double width, {double textScale = 1}) async {
    // the card comes a week after the first opening
    SharedPreferences.setMockInitialValues({'first-open-at': 1});
    Engine.prefs = await SharedPreferences.getInstance();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, 800), textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: ListView(children: [
            ValueListenableBuilder(valueListenable: Engine.changed, builder: (_, __, ___) => SupporterNudgeCard(key: UniqueKey())),
          ]),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final lang in ['en', 'bn']) {
    testWidgets('Home Support card fits narrow and wide screens, also with large text ($lang)', (tester) async {
      AppState.lang.value = lang;
      addTearDown(() => AppState.lang.value = 'en');
      for (final width in [320.0, 360.0, 412.0, 800.0, 1280.0]) {
        for (final scale in [1.0, 1.5]) {
          await show(tester, width, textScale: scale);
          expect(tester.takeException(), isNull, reason: '$width x$scale');
          final button = tester.getRect(find.byType(FilledButton));
          final close = tester.getRect(find.byType(IconButton));
          expect(button.right, lessThanOrEqualTo(close.left));
          expect(close.right, lessThanOrEqualTo(width - 16));
        }
      }
    });
  }

  testWidgets('Home Support card: the X closes it', (tester) async {
    await show(tester, 393);
    expect(find.byType(FilledButton), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(FilledButton), findsNothing);
  });
}
