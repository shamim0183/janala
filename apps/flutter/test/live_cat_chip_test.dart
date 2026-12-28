import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/features/live_tv/domain/live_cats.dart';
import 'package:janala_next/features/live_tv/presentation/widgets/live_cat_chip.dart';

void main() {
  testWidgets('category buttons: name and count badge, no badge at 0, the exact number', (tester) async {
    var tapped = '';
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SizedBox(
          height: 54,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.only(top: 11, bottom: 6), children: [
            LiveCatChip(id: '', count: 4909, on: true, light: true, onTap: () {}),
            LiveCatChip(id: '__fav__', count: 0, on: false, onTap: () {}),
            LiveCatChip(id: liveCats.first.$1, count: 64, on: false, onTap: () => tapped = 'bd'),
          ]),
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    // the exact number, and the badge doesn't cover the name
    final badge = tester.getRect(find.textContaining(RegExp('^(4909|৪৯০৯)\$')));
    final name = tester.getRect(find.textContaining(RegExp('^(All|সব)\$')));
    expect(badge.left, greaterThanOrEqualTo(name.right));
    expect(find.byType(Positioned), findsNWidgets(2));
    await tester.tap(find.byType(LiveCatChip).last);
    expect(tapped, 'bd');
  });
}
