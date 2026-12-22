/// Which live TV channels really play on THIS internet (ISP).
///
/// The channel list is the union of every live server's playlist (6000+ channels), but most streams
/// only answer inside one ISP's network or are dead. This checks them on the device, quietly in the
/// background, and remembers the result per network (ASN), so Live TV shows only what works here.
///
/// • Servers first: all channels of one host share a fate, so a dead / other-ISP host (e.g. a
///   10.x.x.x box of another ISP) is ruled out with 2 quick checks instead of hundreds.
/// • Then each channel on the living hosts: a 4 KB GET of its playlist.
/// • Results last 14 days (working) / 7 days (not working); only expired or new ones are re-checked.
/// • A channel that fails to play is marked "not working" at once.
/// • Waits while something plays: the picture gets the whole phone and the whole line.
/// • Fail-open: if nothing at all passes (e.g. a broken check on an old phone), nothing is hidden.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/types.dart';
import 'store.dart';

class ChannelHealth {
  ChannelHealth._();

  static const _okTtl = Duration(days: 14);
  static const _badTtl = Duration(days: 7);

  /// (checked, total) while a check runs; null when idle
  static final progress = ValueNotifier<(int, int)?>(null);

  /// bumps whenever results change (Live TV rebuilds its list)
  static final version = ValueNotifier<int>(0);

  /// a video or channel is playing: no new checks until it stops
  static final paused = ValueNotifier<bool>(false);

  static Future<void> _whenIdle() {
    if (!paused.value) return Future.value();
    final c = Completer<void>();
    void on() {
      if (paused.value) return;
      paused.removeListener(on);
      c.complete();
    }

    paused.addListener(on);
    return c.future;
  }

  static int _asn = 0;
  static Map<String, List<int>> _m = {}; // key → [ok 1/0, checkedAt ms]
  static bool _fullPass = false; // every channel has a fresh result on this network
  static bool _running = false;
  static bool _dirty = false;
  static Timer? _saveT;

  static String _store(int asn) => 'chhealth-$asn';

  static final _secretParam = RegExp(r'^(sess|session|sessionid|sid|token|auth|key|hash|sig|sign|signature|exp|expire|expires|wmsauthsign|hdnts|st|e|ts|nonce)=', caseSensitive: false);

  /// the address without its session code: the code changes with every new list, the channel doesn't
  static String stableUrl(String url) {
    final q = url.indexOf('?');
    if (q < 0) return url;
    final parts = url.substring(q + 1).split('&');
    final keep = parts.where((p) => !_secretParam.hasMatch(p)).toList();
    if (keep.length == parts.length) return url;
    return keep.isEmpty ? url.substring(0, q) : '${url.substring(0, q)}?${keep.join('&')}';
  }

  /// stable short key for one copy of a channel (its playlist URL)
  static String keyOf(Channel c) {
    var h = 0x811c9dc5;
    for (final u in stableUrl(c.url).codeUnits) {
      h ^= u;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h.toRadixString(36);
  }

  static Future<void> load(int asn) async {
    _asn = asn;
    _m = {};
    _fullPass = false;
    try {
      final j = await Store.read(_store(asn));
      if (j is Map) {
        final m = j['m'];
        if (m is Map) {
          for (final e in m.entries) {
            final v = e.value;
            if (v is List && v.length == 2) _m['${e.key}'] = [(v[0] as num).toInt(), (v[1] as num).toInt()];
          }
        }
        _fullPass = j['full'] == true;
      }
    } catch (_) {}
    version.value++;
  }

  /// a different network: its own results (checked again where none are saved)
  static Future<void> switchAsn(int asn) async {
    if (asn == _asn) return;
    await _flush();
    await load(asn);
  }

  static bool _fresh(List<int> v) {
    final age = DateTime.now().millisecondsSinceEpoch - v[1];
    return age < (v[0] == 1 ? _okTtl : _badTtl).inMilliseconds;
  }

  /// true = plays here · false = does not · null = not checked yet (or result too old)
  static bool? state(Channel c) {
    final v = _m[keyOf(c)];
    if (v == null) return null;
    // an old "works" still counts until re-checked; an old "doesn't work" gets another chance
    if (!_fresh(v)) return v[0] == 1 ? true : null;
    return v[0] == 1;
  }

  /// once every channel was checked on this network, unchecked (new) ones wait for their check
  static bool get fullPass => _fullPass;

  /// nothing passed at all → the check itself is suspect: hide nothing
  static bool get anyOk => _m.values.any((v) => v[0] == 1);

  static void mark(Channel c, bool ok) {
    _m[keyOf(c)] = [ok ? 1 : 0, DateTime.now().millisecondsSinceEpoch];
    _dirty = true;
    _saveT ??= Timer(const Duration(seconds: 4), () {
      _saveT = null;
      unawaited(_flush());
    });
  }

  static Future<void> _flush() async {
    if (!_dirty) return;
    _dirty = false;
    // drop results older than three weeks so the file stays small
    final cut = DateTime.now().millisecondsSinceEpoch - const Duration(days: 21).inMilliseconds;
    _m.removeWhere((_, v) => v[1] < cut);
    await Store.write(_store(_asn), {'m': _m, 'full': _fullPass});
  }

  static String _host(Channel c) {
    final u = Uri.tryParse(c.url);
    return u == null || u.host.isEmpty ? c.url : '${u.host}:${u.hasPort ? u.port : 0}';
  }

  /// Check every channel copy that has no fresh result. [probe] = can this copy be played here.
  static Future<void> run(List<Channel> copies, Future<bool> Function(Channel c) probe, {required int workers, required VoidCallback onChange}) async {
    if (_running || copies.isEmpty) return;
    final asnAtStart = _asn;
    final todo = copies.where((c) {
      final v = _m[keyOf(c)];
      return v == null || !_fresh(v);
    }).toList();
    if (todo.isEmpty) {
      if (!_fullPass) {
        _fullPass = true;
        _dirty = true;
        await _flush();
        onChange();
      }
      return;
    }
    _running = true;
    Future<bool> check(Channel c) async {
      await _whenIdle();
      if (_asn != asnAtStart) throw StateError('network changed');
      return probe(c);
    }

    var done = 0;
    final total = todo.length;
    progress.value = (0, total);
    var sinceUi = 0;
    void tick(int n) {
      done += n;
      sinceUi += n;
      progress.value = (done, total);
      if (sinceUi >= 60) {
        sinceUi = 0;
        version.value++;
        onChange();
      }
    }

    try {
      // 1) hosts: two samples each; both fail → every channel on that host is out
      final byHost = <String, List<Channel>>{};
      for (final c in todo) {
        (byHost[_host(c)] ??= []).add(c);
      }
      final hosts = byHost.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
      final perChannel = <Channel>[];
      await _pool<MapEntry<String, List<Channel>>>(hosts, workers, (e) async {
        if (_asn != asnAtStart) return;
        final list = e.value;
        final samples = list.take(2).toList();
        var alive = false;
        for (final s in samples) {
          final ok = await check(s);
          mark(s, ok);
          tick(1);
          if (ok) {
            alive = true;
            break;
          }
        }
        final rest = list.where((c) => !samples.contains(c) || (alive && !_m.containsKey(keyOf(c)))).toList();
        if (!alive && samples.length == list.length) return;
        if (!alive) {
          for (final c in rest) {
            mark(c, false);
          }
          tick(rest.length);
        } else {
          perChannel.addAll(rest);
        }
      });
      // 2) channels on the hosts that answer
      await _pool<Channel>(perChannel, workers, (c) async {
        if (_asn != asnAtStart) return;
        final v = _m[keyOf(c)];
        if (v != null && _fresh(v)) {
          tick(1);
          return;
        }
        mark(c, await check(c));
        tick(1);
      });
      if (_asn == asnAtStart) _fullPass = true;
      _dirty = true;
      await _flush();
    } finally {
      _running = false;
      progress.value = null;
      version.value++;
      onChange();
    }
  }

  static Future<void> _pool<T>(List<T> items, int n, Future<void> Function(T) work) async {
    var i = 0;
    Future<void> worker() async {
      while (i < items.length) {
        final it = items[i++];
        try {
          await work(it);
        } catch (_) {}
      }
    }

    await Future.wait(List.generate(n.clamp(1, 16), (_) => worker()));
  }
}
