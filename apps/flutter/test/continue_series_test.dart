// "Continue watching": a series stays until its last episode (same checks as packages/core/test/continueRow.test.ts).
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/features/catalog/presentation/screens/title_screen.dart';
import 'package:janala_next/ui/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  String key(int s, int e) => Progress.keyFor('show', season: s, episode: e);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Engine.prefs = await SharedPreferences.getInstance();
    Progress.onChanged = null;
  });

  test('the title played last comes first', () {
    Progress.save('film', 'film|movie', 500, 3000);
    Progress.save('show', key(1, 1), 500, 3000, more: true);
    expect(Progress.continueKeys(), ['show', 'film']);
    Progress.save('film', 'film|movie', 510, 3000);
    expect(Progress.continueKeys(), ['film', 'show']);
  });

  test('a series stays between two episodes, and goes after its last one', () {
    Progress.save('show', key(1, 1), 3000, 3000, more: true);
    Progress.markWatched('show', key(1, 1), more: true);
    expect(Progress.continueKeys(), ['show']);
    expect(Progress.exportContinue().single.containsKey('del'), isFalse);
    Progress.save('show', key(1, 2), 5, 3000); // the next one opened for a moment
    expect(Progress.continueKeys(), ['show']);
    Progress.markWatched('show', key(1, 2));
    expect(Progress.continueKeys(), isEmpty);
    expect(Progress.exportContinue().single['del'], 1);
  });

  test('a moment puts nothing in, and a watched film goes', () {
    Progress.save('film', 'film|movie', 20, 3000);
    expect(Progress.continueKeys(), isEmpty);
    Progress.save('film', 'film|movie', 900, 3000);
    Progress.save('film', 'film|movie', 3000, 3000);
    expect(Progress.continueKeys(), isEmpty);
  });

  test('the episode to go on with: the half-watched one, else the next unwatched one, also in the next season', () {
    final eps = [for (final (s, e) in [(1, 1), (1, 2), (2, 1), (2, 2)]) Episode(season: s, episode: e, title: '', files: const [])];
    (int, int)? on() => switch (goOnWith('show', eps)) { final e? => (e.season, e.episode), null => null };
    expect(on(), isNull);
    Progress.setLastEpisode('show', 1, 2);
    Progress.save('show', key(1, 2), 400, 3000);
    expect(on(), (1, 2));
    Progress.markWatched('show', key(1, 2), more: true);
    expect(on(), (2, 1));
    Progress.markWatched('show', key(2, 1), more: true);
    expect(on(), (2, 2));
    Progress.setLastEpisode('show', 2, 2);
    Progress.markWatched('show', key(2, 2));
    expect(on(), isNull);
  });
}
