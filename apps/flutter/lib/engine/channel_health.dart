/// Which live TV channels really play on THIS internet (ISP).
///
/// The channel list is the union of every live server's playlist (6000+ channels), but most streams
/// only answer inside one ISP's network or are dead. This checks them on the device, quietly in the
/// background, and remembers the result per network (ASN), so Live TV shows only what works here.
///
/// • Servers first: all channels of one host share a fate, so a dead / other-ISP host (e.g. a
///   10.x.x.x box of another ISP) is ruled out with 2 checks instead of hundreds. Many servers at once, and the two
///   checks together: each waits for seconds before it counts as silent.
/// • Then each channel on the living hosts: a 4 KB GET of its playlist.
/// • Results last 14 days (working) / 7 days (not working); only expired or new ones are re-checked.
/// • A channel that fails to play is marked "not working" at once.
/// • "No answer" only counts while other servers do answer: when this line itself is down, nothing is saved and
///   the check waits until it is back.
/// • How fast each one answered is kept too: Live TV shows the quick ones first.
/// • The favourites come first, then the Bangla groups, and a favourite's video itself is asked for, not only its playlist.
/// • Goes on slowly while something plays (one small question at a time): the picture keeps the phone and the line, and
///   the check still gets to its end for someone who watches a lot.
/// • A channel the player got no picture from is dimmed for a day, also when its playlist answers.
/// • Fail-open: if nothing at all passes (e.g. a broken check on an old phone), nothing is hidden.
library;

import 'dart:async';
import 'dart:math' as math;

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

  /// favourites are looked at again each day
  static const _favTtl = Duration(days: 1);

  /// a playlist that answers without a picture behind it: believed this long
  static const _noPictureTtl = Duration(days: 1);

  /// (checked, total) while a check runs; null when idle
  static final progress = ValueNotifier<(int, int)?>(null);

  /// bumps whenever results change (Live TV rebuilds its list)
  static final version = ValueNotifier<int>(0);

  /// a video or channel is playing: the check goes on slowly until it stops
  static final ValueNotifier<bool> paused = ValueNotifier(false)
    ..addListener(() {
      if (paused.value) calm();
    });

  /// a picture that just started gets everything for itself; then one question at a time, this far apart
  static var calmFor = const Duration(seconds: 15), every = const Duration(seconds: 1);
  static int _calmFrom = 0;

  /// another channel starts in the open player
  static void calm() => _calmFrom = _clock.elapsedMilliseconds;

  /// [d] later, or as soon as the playing stops
  static Future<void> _nap(Duration d) {
    final c = Completer<void>();
    late final Timer t;
    void on() {
      if (paused.value || c.isCompleted) return;
      t.cancel();
      paused.removeListener(on);
      c.complete();
    }

    t = Timer(d, () {
      paused.removeListener(on);
      c.complete();
    });
    paused.addListener(on);
    return c.future;
  }

  static Future<void> _turn = Future.value();

  /// at once when nothing plays; else in turn, one at a time
  static Future<void> _whenIdle() => !paused.value
      ? Future.value()
      : _turn = _turn.then((_) async {
          while (paused.value) {
            final left = _calmFrom + calmFor.inMilliseconds - _clock.elapsedMilliseconds;
            await _nap(left > 0 ? Duration(milliseconds: left) : every);
            if (left <= 0) return;
          }
        });

  static int _asn = 0;

  /// key → [ok 1/0, checkedAt ms, answer time in ms (not in results saved before 22 Dec 2026),
  /// when the player got no picture from it]
  static Map<String, List<int>> _m = {};

  /// 2: a playlist must really list video. Older "works" results still count, but are checked again.
  /// 3: no result comes from a line that was down. Older "doesn't play" results are checked again.
  static const _rules = 3;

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
    _answered.clear();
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
        final rules = j['rules'] is int ? j['rules'] as int : 1;
        final now = DateTime.now();
        for (final v in _m.values) {
          if (v[0] == 1 ? rules >= 2 : rules >= 3) continue;
          final old = now.subtract(v[0] == 1 ? _okTtl : _badTtl).millisecondsSinceEpoch;
          if (v[1] > old) v[1] = old;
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
  static bool playsHere(Channel c) => state(c) == true && !_noPicture(_m[keyOf(c)]!);
  static bool _noPicture(List<int> v) => v.length > 3 && DateTime.now().millisecondsSinceEpoch - v[3] < _noPictureTtl.inMilliseconds;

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
    final was = _m[keyOf(c)];
    _m[keyOf(c)] = ms == null
        ? [0, silent ? now - (_badTtl - _silentTtl).inMilliseconds : now]
        // the playlist answered before too: only a picture takes "no picture" back
        : [1, now, ms, if (was != null && _noPicture(was)) was[3]];
    _saveSoon();
  }

  /// a picture came: it plays here (the time wasn't measured: "normal")
  static void played(Channel c) {
    _m[keyOf(c)] = [1, DateTime.now().millisecondsSinceEpoch, 800];
    _saveSoon();
  }

  /// The player tried this copy: no picture came, or ([slow]) it stopped again and again. Its playlist can still answer, so
  /// the check alone would call it fine for ever: it is dimmed for a day, or counts as slow, and its other servers go
  /// first. Says nothing when this line may be down.
  static Future<void> copyFailed(Channel c, {required bool slow, required Future<Probed> Function(Channel c) probe, required Iterable<Channel> all}) async {
    final asn = _asn;
    if (await lineUp(probe, saved: all) != true || asn != _asn) return;
    final v = _m[keyOf(c)];
    if (v != null && v[0] == 0 && _fresh(v)) return; // known not to play here
    final ms = v != null && v.length > 2 ? v[2] : 800;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (slow) {
      if (v == null || v[0] == 0) return;
      _m[keyOf(c)] = [1, v[1], ms > 5000 ? ms : 5000, ...v.skip(3)];
    } else {
      _m[keyOf(c)] = [1, v != null && v[0] == 1 ? v[1] : now - _okTtl.inMilliseconds, ms, now]; // never checked: still due for its check
    }
    _saveSoon();
  }

  static void _saveSoon() {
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

  // ── is it the channel, or this line? ──

  /// "no answer" results of this long are judged together
  static var gather = const Duration(seconds: 1);

  /// how often a lost line is tried, and after how long the check stops
  static var retry = const Duration(seconds: 5), giveUp = const Duration(minutes: 2);

  /// servers a channel played from since the app opened (one channel each, with its answer time)
  static final _answered = <String, (Channel, int)>{};
  static Future<bool?>? _judging;
  static final _clock = Stopwatch()..start();
  static int _downAt = -1;

  static void _keepQuickest(Map<String, (Channel, int)> to, Channel c, int ms) {
    final had = to[_host(c)];
    if (had == null || ms < had.$2) to[_host(c)] = (c, ms);
  }

  /// The five quickest servers known to answer here are asked. Mostly the ISP's own, so another network is noticed too.
  static Future<bool?> _askWitnesses(Future<Probed> Function(Channel c) probe, Iterable<Channel> saved) async {
    final from = Map.of(_answered);
    if (from.isEmpty) {
      for (final c in saved) {
        final v = _m[keyOf(c)];
        if (v != null && v[0] == 1) _keepQuickest(from, c, v.length > 2 ? v[2] : 800);
      }
    }
    final w = (from.values.toList()..sort((a, b) => a.$2.compareTo(b.$2))).take(5).toList();
    if (w.isEmpty) return null;
    final r = await Future.wait(w.map((x) async {
      try {
        return (await probe(x.$1)).answered;
      } catch (_) {
        return false;
      }
    }));
    final up = r.where((x) => x).length * 2 >= w.length;
    if (!up) _downAt = _clock.elapsedMilliseconds;
    return up;
  }

  /// Does this line work right now? At least half of the servers known to answer must answer; null = none known yet.
  /// Asked after a channel stayed silent; calls that come together share one answer. [saved]: channels to look for
  /// known servers in.
  static Future<bool?> lineUp(Future<Probed> Function(Channel c) probe, {Iterable<Channel> saved = const []}) =>
      _judging ??= Future<void>.delayed(gather).then((_) {
        _judging = null; // who comes from now on needs a newer answer
        return _askWitnesses(probe, saved);
      });

  /// The player could not play it: checked once more, and left out if it really doesn't answer.
  /// false = this line may be down, so nothing was decided. [all]: every channel, to find servers known to answer.
  static Future<bool> failed(List<Channel> copies, Future<Probed> Function(Channel c) probe, {required Iterable<Channel> all}) async {
    final silent = <Channel>[];
    for (final c in copies) {
      final r = await probe(c);
      if (!r.answered) {
        silent.add(c);
      } else if (r.ms == null) {
        mark(c, null);
      }
    }
    final sure = silent.isEmpty || await lineUp(probe, saved: all) == true;
    if (sure) {
      for (final c in silent) {
        mark(c, null, silent: true);
      }
    }
    return sure;
  }

  /// Check every channel copy that has no fresh result. [probe] = can this copy be played here, and how fast.
  /// [hosts]: how many different servers are asked at the same time, [workers]: how many channels.
  /// [order]: 0 = a favourite, checked before everything else and each day with [probeVideo] · the others lowest first.
  static Future<void> run(List<Channel> copies, Future<Probed> Function(Channel c) probe, {required int workers, int? hosts, required VoidCallback onChange, int Function(Channel c)? order, Future<Probed> Function(Channel c)? probeVideo}) async {
    if (_running || copies.isEmpty) return;
    final asnAtStart = _asn;
    final rank = Map<Channel, int>.identity();
    int rankOf(Channel c) => rank[c] ??= order?.call(c) ?? 1;
    final favDue = DateTime.now().subtract(_favTtl).millisecondsSinceEpoch;
    final todo = copies.where((c) {
      final v = _m[keyOf(c)];
      return v == null || !_fresh(v) || (v[1] < favDue && rankOf(c) == 0);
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
    var stopped = false; // the line stayed away: what is left waits for the next check
    Future<void>? back;
    Future<void> lineBack() => back ??= () async {
          final from = _clock.elapsedMilliseconds;
          while (_clock.elapsedMilliseconds - from < giveUp.inMilliseconds && _asn == asnAtStart) {
            await Future<void>.delayed(retry);
            if (await _askWitnesses(probe, const []) == true) return;
          }
          stopped = true;
        }()
            .whenComplete(() => back = null);

    /// a result that can be trusted; null = no server has answered yet, so nobody can say
    Future<Probed?> check(Channel c, [Future<Probed> Function(Channel c)? ask]) async {
      while (true) {
        await _whenIdle();
        if (back != null) await back;
        if (stopped || _asn != asnAtStart) throw StateError('network changed or lost');
        final t0 = _clock.elapsedMilliseconds;
        final r = await (ask ?? probe)(c);
        if (r.answered) {
          if (r.ms != null) _keepQuickest(_answered, c, r.ms!);
          return r;
        }
        final up = await lineUp(probe);
        if (up == null) return null;
        if (up && _downAt < t0) return r;
        if (!up) await lineBack();
      }
    }

    var done = 0;
    final total = todo.length;
    progress.value = (0, total);
    final sinceUi = Stopwatch()..start();
    void tick(int n) {
      done += n;
      progress.value = (done, total);
      // the list and its counts move on every second and a half: often enough to watch, rarely enough to stay smooth
      // (while something plays the list isn't what is looked at: rebuilding it would disturb the picture)
      if (sinceUi.elapsedMilliseconds >= (paused.value ? 15000 : 1500)) {
        sinceUi.reset();
        version.value++;
        onChange();
      }
    }

    try {
      // 0) the favourites, each with its video
      final others = [for (final c in todo) if (rankOf(c) != 0) c];
      await _poolPerHost([for (final c in todo) if (rankOf(c) == 0) c], workers, (c) async {
        final r = await check(c, probeVideo);
        if (r == null) {
          others.add(c);
          return;
        }
        mark(c, r.ms, silent: !r.answered);
        tick(1);
      });
      // 1) hosts: a silent one is out after 2 samples; one that answers gets up to 8, spread over its list (a few
      //    channels are always off air); all fail → every channel on that host is out
      final byHost = <String, List<Channel>>{};
      for (final c in others) {
        (byHost[_host(c)] ??= []).add(c);
      }
      final byServer = byHost.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
      final perChannel = <Channel>[];
      final later = <MapEntry<String, List<Channel>>>[];
      Future<void> sample(MapEntry<String, List<Channel>> e) async {
        if (stopped || _asn != asnAtStart) return;
        final list = e.value;
        final step = list.length > 8 ? list.length ~/ 8 : 1;
        final samples = <Channel>[];
        var silent = 0;
        var alive = false;
        final spread = [for (var i = 0; i < list.length; i += step) list[i]].take(8).toList();
        // the first two together
        for (var i = 0; i < spread.length && !alive && silent < 2; i += i == 0 ? 2 : 1) {
          final pair = spread.skip(i).take(i == 0 ? 2 : 1).toList();
          final got = await Future.wait(pair.map(check));
          if (got.contains(null) && !got.any((r) => r?.ms != null)) {
            later.add(e);
            return;
          }
          for (final (n, r) in got.indexed) {
            if (r == null) continue; // the other one answered: this one is asked again with the rest
            samples.add(pair[n]);
            mark(pair[n], r.ms, silent: !r.answered);
            tick(1);
            if (!r.answered) silent++;
            if (r.ms != null) alive = true;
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
      }

      await _pool(byServer, hosts ?? workers, sample);
      // silent before any other server had answered: asked again now that some did
      if (_answered.isNotEmpty) {
        final again = List.of(later);
        later.clear();
        await _pool(again, hosts ?? workers, sample);
      }
      // 2) channels on the hosts that answer
      final at = {for (final (i, c) in perChannel.indexed) c: i};
      perChannel.sort((a, b) => rankOf(a) != rankOf(b) ? rankOf(a) - rankOf(b) : at[a]! - at[b]!);
      await _poolPerHost(perChannel, workers, (c) async {
        if (stopped || _asn != asnAtStart) return;
        final v = _m[keyOf(c)];
        if (v != null && _fresh(v)) {
          tick(1);
          return;
        }
        final r = await check(c);
        if (r == null) return;
        mark(c, r.ms, silent: !r.answered);
        tick(1);
      });
      if (_asn == asnAtStart && !stopped && later.isEmpty) _fullPass = true;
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

    await Future.wait(List.generate(math.max(1, n), (_) => worker()));
  }

  /// as many questions at once as one server got before there were more workers
  static const _perHost = 8;

  /// like [_pool], in order, but a host with [_perHost] questions open is passed over until one is answered
  static Future<void> _poolPerHost(List<Channel> items, int n, Future<void> Function(Channel) work) async {
    final left = <String, List<(int, Channel)>>{};
    final open = <String, int>{};
    for (final (i, c) in items.indexed.toList().reversed) {
      (left[_host(c)] ??= []).add((i, c)); // taken from the end
    }
    Future<void> worker() async {
      while (true) {
        String? next;
        for (final e in left.entries) {
          if (e.value.isEmpty || (open[e.key] ?? 0) >= _perHost) continue;
          if (next == null || e.value.last.$1 < left[next]!.last.$1) next = e.key;
        }
        if (next == null) return; // the open hosts have their own workers
        open[next] = (open[next] ?? 0) + 1;
        try {
          await work(left[next]!.removeLast().$2);
        } catch (_) {
        } finally {
          open[next] = open[next]! - 1;
        }
      }
    }

    await Future.wait(List.generate(math.max(1, n), (_) => worker()));
  }
}
