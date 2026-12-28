/// Backup file (#148): history, lists and settings in one small JSON file the viewer keeps, for when every linked
/// device is gone. The same file works in Normal Janala (apps/web/src/lib/backup.ts, same rules).
/// In it: only what is listed here. Never: sync / supporter keys, device ids, theme, servers or playlists added by hand
/// (their links can hold passwords).
/// A file from outside is not trusted: [cleanBackup] keeps only known fields of the right kind and size.
library;

import 'dart:convert';

import 'sync_extras.dart';

const kBackupMaxBytes = 5 * 1024 * 1024;
const _maxProg = 20000;
const _maxList = 5000;
const _maxLive = 1000;

int _int(Object? v, int max) => v is num && v.isFinite ? v.floor().clamp(0, max) : 0;

/// a title key as Janala makes them; links and this device's own files are left out
bool _okKey(Object? k) => k is String && k.isNotEmpty && k.length <= 300 && k != '__proto__' && !k.contains('://') && !k.startsWith('file|');

List<Map<String, dynamic>> _items(Object? v, int now, int max, [bool Function(Object?) ok = _okKey]) => v is! List
    ? []
    : [
        // a time in the future would win over everything the viewer does later
        for (final it in v)
          if (it is Map && ok(it['k'])) {'k': it['k'] as String, 'u': _int(it['u'], now), if (it['del'] == 1) 'del': 1},
      ].take(max).toList();

/// the parts of a backup that are safe to use, or null when it isn't a Janala backup
Map<String, dynamic>? cleanBackup(Object? raw, int now) {
  if (raw is! Map || raw['app'] != 'janala' || raw['kind'] != 'backup' || raw['v'] != 1) return null;
  final rawProg = raw['prog'], rawEp = raw['ep'], rawSet = raw['set'], m = raw['more'];
  final prog = <String, dynamic>{};
  if (rawProg is Map) {
    for (final MapEntry(key: k, value: v) in rawProg.entries) {
      if (!_okKey(k) || v is! Map) continue;
      if (prog.length >= _maxProg) break;
      final l = v['l'];
      prog['$k'] = {
        'p': _int(v['p'], 1000000),
        'd': _int(v['d'], 1000000),
        'u': _int(v['u'], now),
        if (l is String && l.isNotEmpty) 'l': l.length > 32 ? l.substring(0, 32) : l,
        if (v['w'] == 1) 'w': 1,
      };
    }
  }
  final ep = <String, dynamic>{};
  if (rawEp is Map) {
    for (final MapEntry(key: k, value: v) in rawEp.entries) {
      if (!_okKey(k) || v is! Map || v['v'] is! String || !RegExp(r'^\d{1,4}:\d{1,5}$').hasMatch(v['v'] as String)) continue;
      if (ep.length >= _maxList) break;
      ep['$k'] = {'v': v['v'], 'u': _int(v['u'], now)};
    }
  }
  final set = <String, Object>{};
  if (rawSet is Map) {
    for (final k in kSetDefaults.keys) {
      final v = cleanSetVal(k, rawSet[k]);
      if (v != null && jsonEncode(v).length <= 20000) set[k] = v;
    }
  }
  final speed = m is Map ? m['speed'] : null, cam = m is Map ? m['hideCam'] : null;
  return {
    'app': 'janala',
    'kind': 'backup',
    'v': 1,
    'at': _int(raw['at'], now),
    'prog': prog,
    'continue': _items(raw['continue'], now, _maxList),
    'later': _items(raw['later'], now, _maxList),
    'fav': _items(raw['fav'], now, _maxList),
    'ep': ep,
    'live': _items(raw['live'], now, _maxLive, (k) => k is String && syncableLive(k)),
    'set': set,
    'more': {
      if (speed is num && speed >= 0.5 && speed <= 2) 'speed': speed,
      if (cam is bool) 'hideCam': cam,
    },
  };
}

/// Restoring is the viewer's own wish, so what is in the file comes back even when it was removed here after the
/// backup was made (in a sync the later removal wins). [mine] is a backup of this device as it is now.
/// What is here already, and anything watched since, stays as it is. Both come from [cleanBackup].
Map<String, dynamic> reviveBackup(Map<String, dynamic> b, Map<String, dynamic> mine, int now) {
  List<Map<String, dynamic>> items(Map<String, dynamic> x, String name) => (x[name] as List).cast<Map<String, dynamic>>();
  List<Map<String, dynamic>> back(String name) {
    final have = {for (final it in items(mine, name)) if (it['del'] != 1) it['k']};
    final gone = [for (final it in items(b, name)) if (it['del'] != 1 && !have.contains(it['k'])) it]
      ..sort((x, y) => (y['u'] as int).compareTo(x['u'] as int));
    return [for (var i = 0; i < gone.length; i++) {'k': gone[i]['k'], 'u': now - i}]; // same order as before
  }

  Map<String, int> newest(Map<String, dynamic> x) {
    final out = <String, int>{};
    for (final MapEntry(key: k, value: v) in (x['prog'] as Map<String, dynamic>).entries) {
      final tk = k.split('|').first, u = (v as Map)['u'] as int;
      if (u > (out[tk] ?? -1)) out[tk] = u;
    }
    return out;
  }

  // "Continue watching": a title taken off here comes back, unless it was watched here after the backup
  final removed = {for (final it in items(mine, 'continue')) if (it['del'] == 1) it['k'] as String: it['u'] as int};
  final file = newest(b), here = newest(mine);
  final shift = <String, int>{};
  final cont = [
    for (final it in items(b, 'continue'))
      if (it['del'] != 1 && (removed[it['k']] ?? -1) >= (it['u'] as int) && (here[it['k']] ?? 0) <= (file[it['k']] ?? 0))
        () {
          shift[it['k'] as String] = now - (file[it['k']] ?? now);
          return {'k': it['k'], 'u': now};
        }()
      else
        it,
  ];
  return {
    ...b,
    'later': back('later'),
    'fav': back('fav'),
    'live': back('live'),
    'continue': cont,
    'prog': {
      for (final MapEntry(key: k, value: v) in (b['prog'] as Map<String, dynamic>).entries)
        k: shift.containsKey(k.split('|').first) ? {...v as Map<String, dynamic>, 'u': (v['u'] as int) + shift[k.split('|').first]!} : v,
    },
  };
}

/// what is in it, for the question before restoring
({int history, int lists, int live}) backupCounts(Map<String, dynamic> b) {
  int on(String k) => (b[k] as List).where((x) => (x as Map)['del'] != 1).length;
  return (history: (b['prog'] as Map).length, lists: on('later') + on('fav'), live: on('live'));
}

String backupName(DateTime d) => 'janala-backup-${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}.json';
