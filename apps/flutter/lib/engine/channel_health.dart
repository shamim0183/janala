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
/// • How fast each one answered is kept too: Live TV shows the quick ones first.
/// • Waits while something plays: the picture gets the whole phone and the whole line.
/// • Fail-open: if nothing at all passes (e.g. a broken check on an old phone), nothing is hidden.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/types.dart';
import 'store.dart';

/// one check: the answer time ([ms] null = the channel doesn't play here) and whether the server answered at all
typedef Probed = ({int? ms, bool answered});

class ChannelHealth {
  ChannelHealth._();

  static const _okTtl = Duration(days: 14);
  static const _badTtl = Duration(days: 7);

  /// no answer at all can be a short outage of that server or this line: asked again the next day
  static const _silentTtl = Duration(days: 1);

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

  /// key → [ok 1/0, checkedAt ms, answer time in ms (not in results saved before 22 Dec 2026)]
  static Map<String, List<int>> _m = {};

  /// 2: a playlist must really list video. Older "works" results still count, but are checked again.
  static const _rules = 2;

  /// how many checks have finished (a good moment to put the list in order)
  static final runs = ValueNotifier<int>(0);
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
  static final _keys = Expando<String>(); // asked for thousands of channels on every step of the check
  static String keyOf(Channel c) => _keys[c] ??= _hash(c);
  static String _hash(Channel c) {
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
            if (v is List && v.length >= 2) _m['${e.key}'] = [for (final x in v) (x as num).toInt()];
          }
        }
        _fullPass = j['full'] == true;
        if (j['rules'] != _rules) {
          final old = DateTime.now().subtract(_okTtl).millisecondsSinceEpoch;
          for (final v in _m.values) {
            if (v[0] == 1 && v[1] > old) v[1] = old;
          }
        }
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

  /// checked, and it plays on this internet
  static bool playsHere(Channel c) => state(c) == true;

  /// How quickly it answered here: 0 fast · 1 normal (or not measured) · 2 slow · 3 not known to play here.
  /// Steps, not exact times: those change every minute.
  static int speed(Channel c) {
    if (!playsHere(c)) return 3;
    final v = _m[keyOf(c)]!;
    if (v.length < 3) return 1;
    return v[2] < 400 ? 0 : v[2] < 1200 ? 1 : 2;
  }

  /// [ms]: the answer time, null = it doesn't play here ([silent]: not even an answer)
  static void mark(Channel c, int? ms, {bool silent = false}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _m[keyOf(c)] = ms == null ? [0, silent ? now - (_badTtl - _silentTtl).inMilliseconds : now] : [1, now, ms];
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
    await Store.write(_store(_asn), {'m': _m, 'full': _fullPass, 'rules': _rules});
  }

  static String _host(Channel c) {
    final u = Uri.tryParse(c.url);
    return u == null || u.host.isEmpty ? c.url : '${u.host}:${u.hasPort ? u.port : 0}';
  }

  /// Check every channel copy that has no fresh result. [probe] = can this copy be played here, and how fast.
  static Future<void> run(List<Channel> copies, Future<Probed> Function(Channel c) probe, {required int workers, required VoidCallback onChange}) async {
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
    Future<Probed> check(Channel c) async {
      await _whenIdle();
      if (_asn != asnAtStart) throw StateError('network changed');
      return probe(c);
    }

    var done = 0;
    final total = todo.length;
    progress.value = (0, total);
    final sinceUi = Stopwatch()..start();
    void tick(int n) {
      done += n;
      progress.value = (done, total);
      // the list and its counts move on every second and a half: often enough to watch, rarely enough to stay smooth
      if (sinceUi.elapsedMilliseconds >= 1500) {
        sinceUi.reset();
        version.value++;
        onChange();
      }
    }

    try {
      // 1) hosts: a silent one is out after 2 samples; one that answers gets up to 8, spread over its list (a few
      //    channels are always off air); all fail → every channel on that host is out
      final byHost = <String, List<Channel>>{};
      for (final c in todo) {
        (byHost[_host(c)] ??= []).add(c);
      }
      final hosts = byHost.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
      final perChannel = <Channel>[];
      await _pool<MapEntry<String, List<Channel>>>(hosts, workers, (e) async {
        if (_asn != asnAtStart) return;
        final list = e.value;
        final step = list.length > 8 ? list.length ~/ 8 : 1;
        final samples = <Channel>[];
        var silent = 0;
        var alive = false;
        for (var i = 0; i < list.length && samples.length < 8; i += step) {
          final s = list[i];
          final r = await check(s);
          samples.add(s);
          mark(s, r.ms, silent: !r.answered);
          tick(1);
          if (!r.answered && ++silent == 2) break;
          if (r.ms != null) {
            alive = true;
            break;
          }
        }
        final rest = list.where((c) => !samples.contains(c) || (alive && !_m.containsKey(keyOf(c)))).toList();
        if (!alive && samples.length == list.length) return;
        if (!alive) {
          for (final c in rest) {
            mark(c, null, silent: true);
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
        final r = await check(c);
        mark(c, r.ms, silent: !r.answered);
        tick(1);
      });
      if (_asn == asnAtStart) _fullPass = true;
      _dirty = true;
      await _flush();
    } finally {
      _running = false;
      runs.value++;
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
