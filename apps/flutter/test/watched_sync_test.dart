import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/ui/app.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// what the sync server sends back: the same entries, without the 'w' (watched) flag
Map<String, dynamic> _echo({int later = 0, int p = 0}) => {
      'prog': {
        for (final e in Progress.exportProg().entries)
          e.key: {'p': p, 'd': (e.value as Map)['d'], 'u': ((e.value as Map)['u'] as int) + later},
      },
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final key = Progress.keyFor('demo', season: 1, episode: 1);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    Engine.prefs = await SharedPreferences.getInstance();
    Progress.onChanged = null;
  });

  test('marked by hand: our own push coming back keeps it watched (#127)', () {
    Progress.markWatched('demo', key);
    Progress.applyRemote(_echo());
    expect(Progress.watched(key), isTrue);
  });

  test('played to the end: stays watched after sync', () {
    Progress.save('demo', key, 2400, 2400);
    Progress.applyRemote(_echo());
    expect(Progress.watched(key), isTrue);
  });

  test('marked as not watched: stays off after sync', () {
    Progress.markWatched('demo', key);
    Progress.markUnwatched('demo', key);
    Progress.applyRemote(_echo());
    expect(Progress.watched(key), isFalse);
  });

  test('a newer play on another device still wins', () {
    Progress.save('demo', key, 2400, 2400);
    Progress.applyRemote(_echo(later: 60000, p: 600));
    expect(Progress.watched(key), isFalse);
    expect(Progress.pos(key), 600);
  });
}
