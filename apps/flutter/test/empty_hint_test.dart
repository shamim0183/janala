import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/ui/widgets.dart';

void main() {
  testWidgets('an empty Home says "no server" only after the saved lists are open and the check has ended', (tester) async {
    final none = find.textContaining('No movie server answered');
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: EmptyHint()))));
    expect(none, findsNothing); // the app has just opened
    expect(find.textContaining('Opening your movies'), findsOneWidget);

    Engine.building.value = true; // a big saved list is being put together
    Engine.opening.value = false;
    await tester.pump();
    expect(none, findsNothing);

    Engine.building.value = false;
    await tester.pump();
    expect(none, findsNothing); // the server check is still running, between two steps (status idle)
    expect(find.textContaining('Finding the movie servers'), findsOneWidget);

    Engine.starting.value = false;
    await tester.pump();
    expect(none, findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);

    Engine.status.value = const EngineStatus('checking', total: 5); // Check again
    await tester.pump();
    expect(none, findsNothing);
  });
}
