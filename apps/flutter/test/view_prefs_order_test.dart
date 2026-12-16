import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/ui/view_prefs.dart';

void main() {
  const defaults = ['continue', 'trending', 'bangla', 'hindi', 'korean', 'top'];

  test('no saved order keeps the default order', () {
    expect(applyOrder(defaults, const []), defaults);
  });

  test('saved order wins (Korean first)', () {
    final saved = moveInList(defaults, 'korean', -4)!;
    expect(saved.first, 'korean');
    expect(applyOrder(defaults, saved), ['korean', 'continue', 'trending', 'bangla', 'hindi', 'top']);
  });

  test('a row added in a later update appears after its default neighbour', () {
    final saved = ['korean', 'continue', 'trending', 'bangla', 'hindi', 'top'];
    final withNew = ['continue', 'trending', 'bangla', 'hindi', 'korean', 'anime', 'top'];
    expect(applyOrder(withNew, saved), ['korean', 'anime', 'continue', 'trending', 'bangla', 'hindi', 'top']);
  });

  test('a removed row is dropped, nothing else changes', () {
    final saved = ['top', 'korean', 'gone', 'continue'];
    expect(applyOrder(['continue', 'korean', 'top'], saved), ['top', 'korean', 'continue']);
  });

  test('moving past the ends does nothing', () {
    expect(moveInList(defaults, 'continue', -1), isNull);
    expect(moveInList(defaults, 'top', 1), isNull);
    expect(moveInList(defaults, 'missing', 1), isNull);
    expect(moveInList(defaults, 'bangla', 1), ['continue', 'trending', 'hindi', 'bangla', 'korean', 'top']);
  });
}
