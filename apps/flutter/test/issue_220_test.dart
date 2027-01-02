import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/catalog.dart';
import 'package:janala_next/core/search.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/ui/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<RawItem> _raws(String title, int year, {int sources = 1, int? addedAt}) => [
      for (var i = 0; i < sources; i++)
        RawItem(serverId: 's$i', ref: 's$i-$title-$year', title: title, year: year, type: 'movie', addedAt: addedAt),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Engine.prefs = await SharedPreferences.getInstance();
  });

  test('search always shows latest first within each match tier', () {
    final cat = buildCatalog([
      ..._raws('King', 2008, sources: 5),
      ..._raws('King', 2002, sources: 4),
      ..._raws('King', 2022, sources: 2),
      ..._raws('King', 2026, sources: 1),
      ..._raws('King Kong', 2005, sources: 5),
      ..._raws('Kingdom of the Planet of the Apes', 2024, sources: 5),
      ..._raws('King Kaew', 2026, sources: 1),
    ]);
    final hits = search(cat, 'king');
    expect(
      hits.map((t) => '${t.title} (${t.year})').toList(),
      [
        'King (2026)',
        'King (2022)',
        'King (2008)',
        'King (2002)',
        'King Kaew (2026)',
        'Kingdom of the Planet of the Apes (2024)',
        'King Kong (2005)',
      ],
    );
    // explicit year in query still brings that year to the top
    expect(search(cat, 'king 2008').first.year, 2008);
  });

  test('defaultBrightness defaults to system and toggles to max (#220)', () {
    expect(AppState.defaultBrightness, 'system');
    AppState.defaultBrightness = 'max';
    expect(AppState.defaultBrightness, 'max');
    AppState.defaultBrightness = 'invalid';
    expect(AppState.defaultBrightness, 'system');
  });

  test('titleBrightness remembers per title, rejects out-of-range, and caps at 200 (#220)', () {
    expect(AppState.titleBrightness('m:1'), isNull);
    AppState.saveTitleBrightness('m:1', 0.7254);
    expect(AppState.titleBrightness('m:1'), 0.725);

    // out-of-range and empty keys are ignored
    AppState.saveTitleBrightness('', 0.5);
    AppState.saveTitleBrightness('m:bad-low', 0.0);
    AppState.saveTitleBrightness('m:bad-high', 1.5);
    expect(AppState.titleBrightness('m:bad-low'), isNull);
    expect(AppState.titleBrightness('m:bad-high'), isNull);

    // LRU cap at 200 entries
    for (var i = 0; i < 205; i++) {
      AppState.saveTitleBrightness('title:$i', 0.5);
    }
    expect(AppState.titleBrightness('m:1'), isNull);
    expect(AppState.titleBrightness('title:0'), isNull);
    expect(AppState.titleBrightness('title:4'), isNull);
    expect(AppState.titleBrightness('title:5'), 0.5);
    expect(AppState.titleBrightness('title:204'), 0.5);
  });

  test('finds series when searching with season markers or trailing season number (#220)', () {
    final cat = buildCatalog([
      RawItem(serverId: 's1', ref: 'sig', title: 'Signal', year: 2016, type: 'series', categories: ['Korean']),
      RawItem(serverId: 's1', ref: 'sig-m', title: 'The Signal', year: 2014, type: 'movie', categories: ['English']),
      RawItem(serverId: 's1', ref: 'p1', title: 'Pushpa', year: 2021, type: 'movie', categories: ['South Indian']),
      RawItem(serverId: 's1', ref: 'p2', title: 'Pushpa 2', year: 2024, type: 'movie', categories: ['South Indian']),
      RawItem(serverId: 's1', ref: 'lc', title: 'Link Click', year: 2021, type: 'series', categories: ['Anime']),
      RawItem(serverId: 's1', ref: 'clk', title: 'Click', year: 2006, type: 'movie', categories: ['English']),
    ]);

    expect(search(cat, 'Signal season 2').first.title, 'Signal');
    expect(search(cat, 'Signal S02').first.title, 'Signal');
    expect(search(cat, 'signal 2').first.title, 'Signal');
    expect(search(cat, 'Pushpa 2').first.title, 'Pushpa 2');
    expect(search(cat, 'Link Click').first.title, 'Link Click');
  });
}
