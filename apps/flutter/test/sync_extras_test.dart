import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/engine.dart';
import 'package:janala_next/engine/sync.dart';
import 'package:janala_next/engine/sync_extras.dart';
import 'package:janala_next/features/local/data/local_videos.dart';
import 'package:janala_next/ui/app.dart';
import 'package:janala_next/ui/view_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _now = 1800000000000;
final _def = Map<String, Object>.from(kSetDefaults);
const _devs = [
  {'id': 'a', 'name': 'Phone', 'plat': 'android', 'at': 1},
  {'id': 'b', 'name': 'TV', 'plat': 'tv', 'at': 2},
];

Future<void> _device([Map<String, Object> prefs = const {}]) async {
  SharedPreferences.setMockInitialValues(prefs);
  Engine.prefs = await SharedPreferences.getInstance();
  Progress.onChanged = null;
  AppState.lang.value = prefs['lang'] as String? ?? 'en';
  ViewPrefs.copyLayout(
    home: prefs['home:hidden'] as List<String>? ?? [],
    live: [],
    order: [],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('rules (same as Normal Janala)', () {
    test('before linking a choice counts a little, an untouched default not at all', () {
      final (meta, changed) = touchSet({..._def, 'lang': 'bn'}, null, _now, justLinked: true);
      expect(changed, isTrue);
      expect(exportSet(meta), {'lang': {'v': 'bn', 'u': 1}});
    });

    test('linked before this version: the app language stays until somebody changes it', () {
      final (meta, _) = touchSet(_def, null, _now, justLinked: false);
      expect(planSet({'lang': {'v': 'bn', 'u': 1}}, _def, meta, copy: false), isEmpty);
      expect(planSet({'lang': {'v': 'bn', 'u': _now}}, _def, meta, copy: false).keys, ['lang']);
    });

    test('layout and subtitle look: once on a new device, never over a choice, never later', () {
      final (meta, _) = touchSet(_def, null, _now, justLinked: true);
      final remote = {'hhide': {'v': ['hindi'], 'u': _now}, 'ssize': {'v': 125, 'u': _now}};
      expect(planSet(remote, _def, meta, copy: true).keys, ['hhide', 'ssize']);
      expect(planSet(remote, _def, meta, copy: false), isEmpty);
      expect(planSet(remote, {..._def, 'hhide': ['anime']}, meta, copy: true).keys, ['ssize']);
    });

    test('unknown keys and wrong kinds are ignored', () {
      final (meta, _) = touchSet(_def, null, _now, justLinked: true);
      final bad = {'lang': {'v': 'xx', 'u': _now}, 'aud': {'v': 'eng', 'u': _now}, 'ssize': {'v': '9', 'u': _now}, 'hub': {'v': 'http://x', 'u': _now}, 'sub': null};
      expect(planSet(bad, _def, meta, copy: true), isEmpty);
      expect(planSet(null, _def, meta, copy: true), isEmpty);
    });

    test('hearts: old ones join, a removal wins and travels, playlist ids stay here', () {
      final (meta, _) = touchLive(['somoy', 'jamuna', 'http://u:p@host/1'], null, _now);
      expect(exportLive(meta), [{'k': 'somoy', 'u': 1000}, {'k': 'jamuna', 'u': 999}]);
      final r = applyLive([{'k': 'jamuna', 'u': _now, 'del': 1}, {'k': 'tsports', 'u': 5}], ['somoy', 'jamuna'], meta)!;
      expect(r.$1, ['tsports', 'somoy']);
      final (after, _) = touchLive([], meta, _now);
      expect(after['somoy'], {'u': _now, 'del': 1});
      expect(applyLive(exportLive(meta), ['somoy', 'jamuna'], meta), isNull);
    });

    test('a long history keeps its newest entries and fits', () {
      final prog = {for (var i = 0; i < 400; i++) 'title-$i|1x1': {'p': 1, 'd': 2, 'u': i + 1}};
      expect(newestProg(prog, 150, 99999).length, 150);
      final small = newestProg(prog, 150, 5000);
      expect(small.length, lessThan(150));
      expect(small.containsKey('title-399|1x1'), isTrue);
    });
  });

  test('a set-up phone fills a fresh TV; later the layout stays apart and the language travels', () async {
    await _device({
      'lang': 'bn',
      'lang:audio': ['ben', 'eng'],
      'fav-servers': ['s1'],
      'live:favs': ['somoy'],
      'home:hidden': ['hindi'],
      'local:subscale': 1.3,
      'sync:copy': DateTime.now().millisecondsSinceEpoch,
    });
    final fromPhone = SyncEngine.exportExtras();
    expect(fromPhone['set'].containsKey('fsrv'), isFalse, reason: 'server list not loaded yet');

    await _device({'live:favs': ['tsports'], 'sync:copy': DateTime.now().millisecondsSinceEpoch});
    SyncEngine.applyExtras({...fromPhone, 'devs': _devs});
    expect(AppState.lang.value, 'bn');
    expect(AppState.audioLangs, ['ben', 'eng']);
    expect(Engine.prefs.getStringList('live:favs')!.toSet(), {'somoy', 'tsports'});
    expect(ViewPrefs.homeHidden.value, {'hindi'});
    expect(LocalVideos.subScale, 1.3);
    expect(Engine.prefs.containsKey('sync:copy'), isFalse, reason: 'the one-time copy is over');

    // taking over is not a change made here
    final echo = SyncEngine.exportExtras();
    expect(echo['set']['lang'], {'v': 'bn', 'u': 1});

    final later = DateTime.now().millisecondsSinceEpoch + 1000;
    SyncEngine.applyExtras({
      'set': {'lang': {'v': 'en', 'u': later}, 'hhide': {'v': ['anime'], 'u': later}},
      'live': [{'k': 'somoy', 'u': later, 'del': 1}],
      'devs': _devs,
    });
    expect(AppState.lang.value, 'en');
    expect(ViewPrefs.homeHidden.value, {'hindi'});
    expect(Engine.prefs.getStringList('live:favs'), ['tsports']);
  });

  test("today's server answers without the new parts: nothing changes", () async {
    await _device({'lang': 'bn', 'live:favs': ['somoy'], 'sync:copy': DateTime.now().millisecondsSinceEpoch});
    SyncEngine.applyExtras({'v': 1, 'devs': _devs});
    expect(AppState.lang.value, 'bn');
    expect(Engine.prefs.getStringList('live:favs'), ['somoy']);
    expect(Engine.prefs.containsKey('sync:copy'), isTrue);
  });

  test('watched arrives later for a play this device already has', () async {
    await _device();
    final key = Progress.keyFor('demo', season: 1, episode: 1);
    Progress.applyRemote({'prog': {key: {'p': 0, 'd': 2400, 'u': _now}}});
    expect(Progress.watched(key), isFalse);
    Progress.applyRemote({'prog': {key: {'p': 0, 'd': 2400, 'u': _now, 'w': 1}}});
    expect(Progress.watched(key), isTrue);
  });
}
