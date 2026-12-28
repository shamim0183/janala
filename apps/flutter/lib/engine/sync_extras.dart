/// Device sync, part 2: settings and Live TV favourites (same rules as Normal Janala: apps/web/src/lib/syncExtras.ts).
///  - SYNC keys follow the newest change on any linked device.
///  - COPY keys (Home layout, subtitle look) are only filled in once, on a newly linked device that still has the
///    default; later changes never touch another device.
///  - Never sent: servers / playlists the viewer added (their links can hold passwords), external player choice.
/// Changes are found by comparing with what was last synced, so the settings screens need no extra code.
/// Pure functions (no storage here), so they can be tested.
library;

import 'dart:convert';
import 'dart:math';

/// key → {'v': value, 'u': when it was changed}
typedef SyncMeta = Map<String, Map<String, dynamic>>;

/// every key Next has, with its default (Normal also has 'subl' and 'hpin'; the server keeps those)
const kSetDefaults = <String, Object>{
  'lang': 'en', // app language
  'aud': <String>[], 'audx': <String>[], 'sub': <String>[], 'subx': <String>[], // audio / subtitle language order, blocked
  'fsrv': <String>[], // favourite servers (ids)
  'hhide': <String>[], 'horder': <String>[], 'lhide': <String>[], // Home rows hidden / order, Live TV categories hidden
  'ssize': 100, 'scol': 0, 'slift': 0, // subtitle size %, colour index, height %
};
const kCopyKeys = {'hhide', 'horder', 'lhide', 'ssize', 'scol', 'slift'};
const kCopyWindowMs = 86400000;
const _liveMax = 200;
const _tombstoneMs = 90 * 86400000;

bool _same(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);
int _u(Object? m) => m is Map && m['u'] is num ? (m['u'] as num).toInt() : 0;

/// saved meta as it was read back from JSON; null = never synced
SyncMeta? readSyncMeta(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    final j = jsonDecode(raw);
    if (j is! Map) return null;
    return {for (final e in j.entries) if (e.value is Map) '${e.key}': Map<String, dynamic>.from(e.value as Map)};
  } catch (_) {
    return null;
  }
}

/// a value from outside, or null when it isn't the kind this key holds
Object? cleanSetVal(String k, Object? v) {
  final d = kSetDefaults[k];
  if (d == null) return null;
  if (d is List) return v is List ? v.whereType<String>().where((x) => x.isNotEmpty).take(100).toList() : null;
  if (d is int) return v is num && v.isFinite ? v.round() : null;
  return v == 'bn' || v == 'en' ? v : null;
}

/// Notes what changed since the last sync. The first time (meta = null) nothing has a real time yet: a choice made
/// before linking counts as 1 and an untouched default as 0, so linking a fresh TV never resets a set-up phone.
/// [justLinked] false = linked before this version: its app language stays as it is until somebody changes it.
(SyncMeta, bool) touchSet(Map<String, Object> cur, SyncMeta? meta, int now, {required bool justLinked}) {
  final out = <String, Map<String, dynamic>>{...?meta};
  var changed = false;
  for (final e in cur.entries) {
    final m = out[e.key];
    if (m == null) {
      final u = _same(e.value, kSetDefaults[e.key]) && !(e.key == 'lang' && !justLinked) ? 0 : 1;
      out[e.key] = {'v': e.value, 'u': u};
      if (u > 0) changed = true;
    } else if (!_same(m['v'], e.value)) {
      out[e.key] = {'v': e.value, 'u': max(now, _u(m) + 1)};
      changed = true;
    }
  }
  return (out, changed);
}

SyncMeta exportSet(SyncMeta meta) => {for (final e in meta.entries) if (_u(e.value) > 0) e.key: e.value};

/// what to change on this device; [copy] = this device was just linked, the one-time copy is still open
SyncMeta planSet(Object? remote, Map<String, Object> cur, SyncMeta meta, {required bool copy}) {
  final out = <String, Map<String, dynamic>>{};
  if (remote is! Map) return out;
  for (final k in cur.keys) {
    final r = remote[k];
    if (r is! Map) continue;
    final v = cleanSetVal(k, r['v']);
    final u = _u(r);
    if (v == null || u <= 0) continue;
    final take = kCopyKeys.contains(k)
        ? copy && _same(cur[k], kSetDefaults[k]) && !_same(v, cur[k])
        : u > _u(meta[k]);
    if (take) out[k] = {'v': v, 'u': u};
  }
  return out;
}

final _liveKeyRe = RegExp(r'^[a-z0-9\u0980-\u09ff]+$');

/// only plain channel names travel: other keys hold a server / playlist id and mean nothing elsewhere
bool syncableLive(String k) => k.length <= 80 && _liveKeyRe.hasMatch(k);

(SyncMeta, bool) touchLive(List<String> favs, SyncMeta? meta, int now) {
  final out = <String, Map<String, dynamic>>{
    for (final e in (meta ?? const <String, Map<String, dynamic>>{}).entries)
      if (e.value['del'] != 1 || now - _u(e.value) < _tombstoneMs) e.key: e.value,
  };
  var changed = false;
  final cur = favs.where(syncableLive).toList();
  for (var i = 0; i < cur.length; i++) {
    final m = out[cur[i]];
    if (m != null && m['del'] != 1) continue;
    // hearts from before linking get a small number: they join the list, but never undo a later removal
    out[cur[i]] = {'u': meta == null ? max(1, 1000 - i) : max(now - i, _u(m) + 1)};
    changed = true;
  }
  final on = cur.toSet();
  for (final k in out.keys.toList()) {
    if (out[k]!['del'] == 1 || on.contains(k)) continue;
    out[k] = {'u': max(now, _u(out[k]) + 1), 'del': 1};
    changed = true;
  }
  return (out, changed);
}

List<Map<String, dynamic>> exportLive(SyncMeta meta) {
  final l = [
    for (final e in meta.entries) <String, dynamic>{'k': e.key, 'u': _u(e.value), if (e.value['del'] == 1) 'del': 1},
  ]..sort((a, b) => _u(b).compareTo(_u(a)));
  return l.take(_liveMax).toList();
}

/// the new favourites after the other devices' changes; null = nothing to do
(List<String>, SyncMeta)? applyLive(Object? remote, List<String> favs, SyncMeta meta) {
  if (remote is! List) return null;
  final m = <String, Map<String, dynamic>>{...meta};
  final list = [...favs];
  final add = <Map<String, dynamic>>[];
  var dirty = false;
  for (final it in remote) {
    if (it is! Map || it['k'] is! String) continue;
    final k = it['k'] as String;
    final u = _u(it);
    if (!syncableLive(k) || u <= _u(m[k])) continue;
    final del = it['del'] == 1;
    m[k] = {'u': u, if (del) 'del': 1};
    dirty = true;
    if (del) {
      list.remove(k);
    } else if (!list.contains(k)) {
      add.add({'k': k, 'u': u});
    }
  }
  if (!dirty) return null;
  add.sort((a, b) => _u(b).compareTo(_u(a)));
  return ([for (final a in add) a['k'] as String, ...list], m);
}

/// the newest [maxCount] entries that fit: the server refuses a whole sync that is too big
Map<String, dynamic> newestProg(Map<String, dynamic> prog, int maxCount, int room) {
  final sorted = prog.entries.toList()..sort((a, b) => _u(b.value).compareTo(_u(a.value)));
  final out = <String, dynamic>{};
  var used = 2;
  for (final e in sorted.take(maxCount)) {
    used += jsonEncode(e.key).length + jsonEncode(e.value).length + 2;
    if (used > room) break;
    out[e.key] = e.value;
  }
  return out;
}
