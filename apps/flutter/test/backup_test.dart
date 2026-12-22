import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/engine/backup.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/engine/live_switch.dart';
import 'package:janala_next/engine/sync.dart';
import 'package:janala_next/ui/app.dart';
import 'package:janala_next/ui/view_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _now = 1800000000000;
const _base = {'app': 'janala', 'kind': 'backup', 'v': 1, 'at': _now};

Future<void> _device([Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues(prefs);
  Engine.prefs = await SharedPreferences.getInstance();
  Progress.onChanged = null;
  AppState.lang.value = 'en';
  ViewPrefs.copyLayout(home: [], live: [], order: []);
}

Channel _ch(String name, [String server = 's']) => Channel(id: '$server|$name', serverId: server, name: name, url: 'http://x/$server/$name');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('backup file (#148)', () {
    test('other files are refused', () {
      for (final x in [null, [], 'x', {}, {..._base, 'app': 'x'}, {..._base, 'v': 2}, {..._base, 'kind': 'sync'}]) {
        expect(cleanBackup(x, _now), isNull);
      }
    });

    test('unknown fields, links and wrong kinds are dropped; a future time is cut back', () {
      final b = cleanBackup({
        ..._base,
        'syncKey': 'secret', 'supporter': true, 'theme': {'v': 'gold', 'u': _now}, 'servers': ['x'],
        'set': {'lang': 'fr', 'directoryUrl': 'https://evil.example'},
        'more': {'speed': 9, 'hideCam': 'yes'},
        'prog': {'file|x': {'p': 1, 'd': 2, 'u': 3}, 'http://u:p@host/a': {'p': 1, 'd': 2, 'u': 3}, 'ok': {'p': '1', 'd': -5, 'u': _now * 2}, 'no': 5},
        'live': [{'k': 'http://x/y', 'u': 1}, {'k': 5}, null],
        'later': 'x',
      }, _now)!;
      expect(b.keys.toSet(), {'app', 'kind', 'v', 'at', 'prog', 'continue', 'later', 'fav', 'ep', 'live', 'set', 'more'});
      expect(b['set'], isEmpty);
      expect(b['more'], isEmpty);
      expect(b['prog'], {'ok': {'p': 0, 'd': 0, 'u': _now}});
      expect(b['live'], isEmpty);
    });

    test('a file saved by Normal Janala restores here', () async {
      await _device();
      final raw = jsonDecode(File('test/normal_backup.json').readAsStringSync());
      SyncEngine.restoreBackup(cleanBackup(raw, DateTime.now().millisecondsSinceEpoch + 86400000 * 400)!);
      expect(Progress.pos('movie:x|2020'), 500);
      expect(Progress.watched('tv:y|1x2'), isTrue);
      expect(MyLists.keys('later'), ['movie:x']);
      expect(MyLists.keys('fav'), ['tv:y']);
      expect(Engine.prefs.getStringList('live:favs'), ['ch3', 'ch7', 'ch9']);
      expect(AppState.audioLangs, ['eng']);
      expect(AppState.defaultSpeed, 1.5);
      expect(Engine.hideCam, isTrue);
    });

    test('save here, restore on a fresh device: also layout and old watched marks; nothing private inside', () async {
      await _device({
        'w:tv:old|1x1': true,
        'sync:key': 'SECRETKEY',
        'live:favs': ['somoy', 'http://u:p@host/1'],
      });
      MyLists.toggle('later', 'movie:a');
      ViewPrefs.copyLayout(home: ['anime'], live: [], order: []);
      AppState.setLang('bn');
      final json = jsonEncode(SyncEngine.makeBackup());
      expect(json.contains('SECRETKEY') || json.contains('http'), isFalse);
      await _device();
      SyncEngine.restoreBackup(cleanBackup(jsonDecode(json), DateTime.now().millisecondsSinceEpoch)!);
      expect(Progress.watched('tv:old|1x1'), isTrue);
      expect(MyLists.keys('later'), ['movie:a']);
      expect(Engine.prefs.getStringList('live:favs'), ['somoy']);
      expect(ViewPrefs.homeHidden.value, {'anime'});
      expect(AppState.lang.value, 'bn');
    });

    test('what was removed after the backup comes back; what was added since stays', () async {
      await _device({'live:favs': ['ch1', 'ch2', 'ch3']});
      MyLists.toggle('later', 'movie:a');
      MyLists.toggle('fav', 'movie:b');
      Progress.applyRemote({
        'prog': {'tv:s|1x1': {'p': 300, 'd': 1000, 'u': 1000}},
        'continue': [{'k': 'tv:s', 'u': 1000}],
      });
      final file = jsonDecode(jsonEncode(SyncEngine.makeBackup()));
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await Engine.prefs.setStringList('live:favs', ['ch2', 'ch9']);
      MyLists.toggle('later', 'movie:a');
      MyLists.toggle('later', 'movie:new');
      MyLists.toggle('fav', 'movie:b');
      Progress.applyRemote({'continue': [{'k': 'tv:s', 'u': 2000, 'del': 1}]});
      SyncEngine.makeBackup(); // the removals are noted now
      expect(Progress.continueKeys(), isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 5));

      SyncEngine.restoreBackup(cleanBackup(file, DateTime.now().millisecondsSinceEpoch)!);
      expect(Engine.prefs.getStringList('live:favs')!.toSet(), {'ch1', 'ch2', 'ch3', 'ch9'});
      expect(MyLists.keys('later').toSet(), {'movie:a', 'movie:new'});
      expect(MyLists.keys('fav'), ['movie:b']);
      expect(Progress.continueKeys(), ['tv:s']);
      expect(Progress.pos('tv:s|1x1'), 300);
      // and it stays: the next look at the lists doesn't take them away again
      final after = SyncEngine.makeBackup();
      expect((after['live'] as List).where((x) => x['del'] != 1).length, 4);
    });

    test('an old file never undoes newer history here', () async {
      await _device({'sync:prog': jsonEncode({'m|1': {'p': 900, 'd': 1000, 'u': 50}})});
      SyncEngine.restoreBackup(cleanBackup({..._base, 'prog': {'m|1': {'p': 10, 'd': 1000, 'u': 40}}}, _now)!);
      expect(Progress.pos('m|1'), 900);
    });
  });

  test('⏮ ⏭ go round the open list and count copies of a channel once (#173)', () {
    final l = [_ch('T Sports HD'), _ch('T Sports', 'b'), _ch('Somoy TV'), _ch('Jamuna TV')];
    expect(stepChannel(l, 's|T Sports HD', 1)!.name, 'Somoy TV');
    expect(stepChannel(l, 'b|T Sports', 1)!.name, 'Somoy TV');
    expect(stepChannel(l, 's|T Sports HD', -1)!.name, 'Jamuna TV');
    expect(stepChannel(l, 's|Jamuna TV', 1)!.name, 'T Sports HD');
    expect(stepChannel(l, 'gone', 1)!.name, 'T Sports HD');
    expect(stepChannel(const [], 'x', 1), isNull);
  });
}
