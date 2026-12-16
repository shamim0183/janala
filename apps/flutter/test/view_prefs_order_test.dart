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

  test('Home shelves follow the saved order (what Home actually does)', () {
    // Home only has the rows that have titles and are switched on
    final shelves = ['continue', 'trending', 'new-movies', 'hindi', 'english', 'korean', 'action', 'top'];
    final ids = ['continue', 'later', 'fav', 'trending', 'new-movies', 'new-series', 'bangla', 'hindi', 'english', 'korean', 'action', 'top'];
    final saved = moveInList(moveInList(ids, 'korean', -9)!, 'action', -9)!; // korean first, then action
    expect(sortByOrder<String>(shelves, (s) => s, applyOrder(ids, saved)),
        ['korean', 'action', 'continue', 'trending', 'new-movies', 'hindi', 'english', 'top']);
    // unknown shelf ids stay, at the end, in their own order
    expect(sortByOrder<String>(['x', 'top', 'y', 'continue'], (s) => s, ['continue', 'top']), ['continue', 'top', 'x', 'y']);
  });
}
