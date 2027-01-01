/// Automatic problem reports: notices a crash, an error on a screen, a frozen app, a video with no picture or that
/// doesn't play, a dead button or a search with no answer, keeps the last ~20 steps on this device, and sends one
/// small report (at most two requests a day). What may be in it: problem_book.dart. Off with Settings → problem
/// reports. Nothing here may slow the app or break it: every handler is small and swallows its own errors.
/// Same as Normal Janala (apps/web/src/lib/problems.ts).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/whats_new.dart' show kVersion;
import 'engine.dart';
import 'hello.dart';
import 'problem_book.dart';

class Problems {
  static const _ch = MethodChannel('net.janala.next/update');
  static ProblemBook? _book;
  static SharedPreferences? _prefs;

  /// known before the storage is open (the first moments of a start)
  static final _early = <void Function()>[];

  static String _day() => DateTime.now().toUtc().add(const Duration(hours: 6)).toIso8601String().substring(0, 10);
  static bool? get _choice => _prefs?.getBool('share-problems');
  static bool? get _stats => _prefs?.getBool('share-stats');

  /// the switch in Settings: on, unless switched off here or statistics are off
  static bool get enabled => _choice ?? _stats != false;

  static void setEnabled(bool on) {
    _prefs?.setBool('share-problems', on);
    if (!on) {
      _book?.clear();
      _prefs?.remove('problem-steps');
    }
  }

  // ── start ─────────────────────────────────────────────────────────────────

  /// Called once, before the first screen: errors from here on are caught too.
  static void start() {
    if (kIsWeb) return; // the web build is only a preview
    final old = FlutterError.onError;
    FlutterError.onError = (d) {
      old?.call(d);
      if (d.silent || d.library == 'image resource service') return;
      _error(d.exception, d.stack);
    };
    final oldP = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (e, st) {
      // Upstream media_kit_video race: AndroidVideoController.widListener can fire NativePlayer.seek
      // a frame after player.dispose() when switching Live TV <-> fullscreen player on Android TV.
      final stText = st.toString();
      if (e is AssertionError && stText.contains('AndroidVideoController.widListener') && stText.contains('NativePlayer.seek')) {
        return true;
      }
      _error(e, st);
      return oldP?.call(e, st) ?? false;
    };
    AppLifecycleListener(onStateChange: (s) {
      _shownAt = DateTime.now().millisecondsSinceEpoch;
      _shown = s == AppLifecycleState.resumed;
      if (s == AppLifecycleState.resumed || s == AppLifecycleState.paused) step(_shown ? 'app shown' : 'app hidden');
    });
    HardwareKeyboard.instance.addHandler(_onKey);
    _clock();
    unawaited(_open());
  }

  static Future<void> _open() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      final day = _day();
      if (p.getString('problems-from') == null) await p.setString('problems-from', day);
      final before = p.getStringList('problem-steps') ?? const <String>[];
      final beforeVer = p.getString('problem-ver');
      await p.setString('problem-ver', kVersion);
      _book = ProblemBook(saved: p.getString('problems'), write: (v) => p.setString('problems', v), ver: kVersion, today: _day);
      step('start $kVersion');
      for (final f in _early) {
        f();
      }
      _early.clear();
      if (defaultTargetPlatform == TargetPlatform.android) {
        // crashes and "not responding" of the whole app, kept by Android / ProblemLog.java
        final notes = jsonDecode(await _ch.invokeMethod<String>('problems') ?? '[]');
        for (final n in (notes as List).whereType<Map>()) {
          report('${n['kind']}', '${n['detail']}', stack: n['stack'], place: 'app', steps: before, ver: beforeVer);
        }
      }
    } catch (_) {
      // no reports, the app works as always
    }
    Timer(const Duration(seconds: 30), () => unawaited(_flush()));
  }

  // ── the trail and the reports ─────────────────────────────────────────────

  static String _place = 'home';
  static String? _route;
  static const _tabs = ['home', 'movies', 'series', 'live', 'search', 'settings'];

  /// the screen on top; Shell says which tab is open
  static String get place => _route ?? _place;
  static void tab(int i) {
    _place = i >= 0 && i < _tabs.length ? _tabs[i] : 'tab$i';
    if (_route == null) step('open $_place');
  }

  static Timer? _stepT;

  /// one step of the trail: fixed words only, never a title or typed text
  static void step(String word) {
    final b = _book;
    if (b == null || !enabled) return;
    b.step(word);
    _stepT ??= Timer(const Duration(seconds: 2), () {
      _stepT = null;
      _prefs?.setStringList('problem-steps', b.steps);
    });
  }

  static int _burst = 0, _burstAt = 0;
  static Timer? _flushT;

  static void report(String kind, String detail, {Object? stack, String? place, List<String>? steps, String? ver}) {
    try {
      final b = _book;
      final at = place ?? Problems.place;
      if (b == null) {
        if (!kIsWeb && _early.length < 5) _early.add(() => report(kind, detail, stack: stack, place: at, steps: steps, ver: ver));
        return;
      }
      if (!enabled) return;
      // an error that repeats without end must not keep the storage busy
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _burstAt > 60000) _burst = 0;
      if (_burst++ == 0) _burstAt = now;
      if (_burst > 20) return;
      b.add(kind, place: at, detail: detail, stack: stack, steps: steps, ver: ver);
      _flushT ??= Timer(const Duration(seconds: 20), () {
        _flushT = null;
        unawaited(_flush());
      });
    } catch (_) {
      // a report must never be a problem itself
    }
  }

  static void _error(Object e, StackTrace? st) {
    try {
      final type = '${e.runtimeType}', msg = '$e'.split('\n').first;
      if (isNoise(type, msg)) return;
      report('error', msg.startsWith(type) ? msg : '$type: $msg', stack: st);
    } catch (_) {}
  }

  static bool _busy = false;
  static Future<void> _flush() async {
    final b = _book, p = _prefs;
    if (b == null || p == null || _busy) return;
    // only when the server said (in the daily hello) that it takes reports
    if (p.getBool('problems-ok') != true) return;
    if (!problemsOn(_choice, _stats, p.getString('problems-from'), _day())) return;
    final items = b.due();
    if (items.isEmpty) return;
    _busy = true;
    b.sending();
    try {
      final res = await http
          .post(dirUri('/v1/problem'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'app': 'next', 'ver': kVersion, 'plat': _plat, 'model': await Hello.deviceModel(), 'engine': 'Flutter', 'items': items}))
          .timeout(const Duration(seconds: 12));
      final r = res.statusCode == 200 ? jsonDecode(res.body) : null;
      final wait = r is Map && r['wait'] is num ? r['wait'] as num : null;
      r is Map && r['ok'] == true ? b.sent(items, wait ?? 12) : b.later(wait ?? 24);
    } catch (_) {
      b.later(24);
    } finally {
      _busy = false;
    }
  }

  static String get _plat => switch (defaultTargetPlatform) {
        TargetPlatform.android => Engine.tv ? 'android-tv' : 'android',
        TargetPlatform.iOS => 'ios',
        TargetPlatform.macOS => 'macos',
        TargetPlatform.linux => 'linux',
        _ => 'windows',
      };

  // ── frozen ────────────────────────────────────────────────────────────────

  static Timer? _clockT;
  @visibleForTesting
  static void stopForTest() => _clockT?.cancel();

  static bool _shown = true;
  static int _shownAt = 0;

  /// This small clock itself stood still = the screen was frozen. Longer than a minute = the device slept.
  static void _clock() {
    var tick = DateTime.now().millisecondsSinceEpoch;
    _shownAt = tick;
    var n = 0;
    _clockT = Timer.periodic(const Duration(milliseconds: 2500), (_) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final gap = now - tick - 2500;
      tick = now;
      if (gap > 8000 && gap < 60000 && _shown && now - _shownAt > gap + 5000) {
        // coming back from the background looks the same, and that news may arrive a moment later
        final seen = _shownAt;
        Timer(const Duration(milliseconds: 1500), () {
          if (seen == _shownAt) report('freeze', 'screen frozen for ${gap < 20000 ? '8-20 s' : '20-60 s'}');
        });
      }
      if (++n % 720 == 0) unawaited(_flush()); // every half hour
    });
  }

  // ── a button that does nothing ────────────────────────────────────────────

  static final _dead = DeadPress();
  static Timer? _deadT;
  static final _down = <int, (Offset, int)>{};

  static void pointerDown(PointerDownEvent e) {
    if (_down.length > 9) _down.clear();
    _down[e.pointer] = (e.position, DateTime.now().millisecondsSinceEpoch);
  }

  static void pointerUp(PointerUpEvent e) {
    final d = _down.remove(e.pointer);
    if (d == null || (e.position - d.$1).distance > 18 || DateTime.now().millisecondsSinceEpoch - d.$2 > 500) return;
    try {
      final hit = HitTestResult();
      WidgetsBinding.instance.hitTestInView(hit, e.position, e.viewId);
      _pressed({for (final h in hit.path) if (h.target is RenderObject) h.target as RenderObject}, null, 'tap', '${e.position.dx ~/ 40},${e.position.dy ~/ 40}');
    } catch (_) {}
  }

  static bool _onKey(KeyEvent e) {
    if (e is KeyDownEvent && (e.logicalKey == LogicalKeyboardKey.select || e.logicalKey == LogicalKeyboardKey.enter)) {
      try {
        final f = FocusManager.instance.primaryFocus;
        final c = f?.context;
        // typing: Enter there is no button
        if (c != null && c.findAncestorWidgetOfExactType<EditableText>() == null && c.widget is! EditableText) _pressed(const {}, c as Element, 'ok', f!);
      } catch (_) {}
    }
    return false; // the key goes on as always
  }

  static void _pressed(Set<RenderObject> hit, Element? focused, String how, Object spot) {
    if (_book == null || !enabled) return;
    final s = _Look.read(hit);
    final el = focused ?? s.tapped;
    if (el == null) return;
    final name = _nameOf(el);
    step('$how $name');
    _dead.press(spot, s.hash, DateTime.now().millisecondsSinceEpoch);
    if (_dead.count < 4) return;
    _deadT?.cancel();
    final at = place;
    _deadT = Timer(const Duration(milliseconds: 1600), () {
      try {
        if (_shown && at == place && _dead.dead(_Look.read(const {}).hash)) report('button', 'no reaction: $how $name');
      } catch (_) {}
      _dead.reset();
    });
  }

  /// A name that says nothing about the film: its icon, and the app's own names of the parts it sits in.
  static String _nameOf(Element el) {
    String? icon;
    void find(Element e, int depth) {
      if (icon != null || depth > 25) return;
      final w = e.widget;
      if (w is Icon && w.icon != null) {
        icon = 'icon ${w.icon!.codePoint.toRadixString(16)}';
        return;
      }
      e.visitChildren((c) => find(c, depth + 1));
    }

    find(el, 0);
    final parts = <String>[];
    el.visitAncestorElements((a) {
      final w = a.widget;
      final n = '${w.runtimeType}';
      if ((w is StatelessWidget || w is StatefulWidget) && !_common.hasMatch(n) && !parts.contains(n)) parts.add(n);
      return parts.length < 2;
    });
    return [?icon, ...parts].join(' ');
  }

  static final _common = RegExp(
      r'^_?(Ink|Gesture|Builder|Semantics|Focus|Actions|Shortcuts|Raw|Mouse|Listener|Animated|Material$|Container|Padding|Tooltip|Default|Notification|KeyedSubtree|Automatic|Scroll|List|Grid|Custom|Page|Media|Safe|Icon|Text|Elevated|Filled|Outlined|Button|Stateful|Value|Layout|Repaint|Overlay|Primary|Keep|Selection|Stretching|Glowing|Tap|Parent|Hero|Positioned|Visibility|Tween|Transition|Fade|Slide|Scale)');

  // ── search, video, live TV ────────────────────────────────────────────────

  /// reports a search that has given nothing at all after 12 s, or failed
  static Future<T> search<T>(Future<T> f) async {
    final t = Timer(const Duration(seconds: 12), () => report('search', 'no answer after 12 s', place: 'search'));
    try {
      return await f;
    } catch (e, st) {
      report('search', 'failed: ${e.runtimeType}', stack: st, place: 'search');
      rethrow;
    } finally {
      t.cancel();
    }
  }

  static int _deadChannels = 0;

  /// Live TV: single dead channels are normal, three in a row with none playing are not
  static void channelResult(bool ok) {
    if (ok) {
      _deadChannels = 0;
      return;
    }
    step('channel failed');
    if (++_deadChannels == 3) report('video-start', '3 channels in a row did not play', place: 'live');
  }

  /// of the address only the kind of file is kept
  static String fileKind(String url) => RegExp(r'\.(mkv|mp4|avi|webm|mov|m4v|ts|m3u8|flv|wmv)(?:[?#]|$)', caseSensitive: false).firstMatch(url)?.group(1)?.toLowerCase() ?? 'other';
}

/// What the top screen looks like as one number (never sent), and which button lies under the finger.
class _Look {
  int hash = 17;
  Element? tapped;
  int _n = 0;

  static _Look read(Set<RenderObject> hit) {
    final l = _Look();
    WidgetsBinding.instance.rootElement?.visitChildren((c) => l._visit(c, hit));
    return l;
  }

  void _visit(Element e, Set<RenderObject> hit) {
    if (++_n > 12000) return;
    final w = e.widget;
    hash = Object.hash(hash, w.runtimeType);
    if (w is Text) {
      hash = Object.hash(hash, w.data, w.style?.color);
    } else if (w is Icon) {
      hash = Object.hash(hash, w.icon, w.color);
    } else if (w is Image) {
      hash = Object.hash(hash, w.image);
    } else if (w is Switch) {
      hash = Object.hash(hash, w.value);
    } else if (w is DecoratedBox) {
      hash = Object.hash(hash, w.decoration);
    } else if (w is ColoredBox) {
      hash = Object.hash(hash, w.color);
    } else if (e is StatefulElement && e.state is ScrollableState) {
      final p = (e.state as ScrollableState).position;
      if (p.hasPixels) hash = Object.hash(hash, p.pixels.round());
    }
    if (hit.isNotEmpty && _tappable(w)) {
      final r = e.renderObject;
      if (r != null && hit.contains(r)) tapped = e; // the deepest one wins
    }
    e.visitChildren((c) => _visit(c, hit));
  }

  static bool _tappable(Widget w) => w is InkResponse ? w.onTap != null : w is GestureDetector && w.onTap != null;
}

/// Which screen is on top, for the place of a problem and the trail.
class ProblemRoutes extends NavigatorObserver {
  void _look(Route<dynamic>? r) {
    if (r == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (r is! ModalRoute || !r.isCurrent) return;
      if (r.isFirst) {
        Problems._route = null;
        Problems.step('open ${Problems._place}');
        return;
      }
      String? name;
      var n = 0;
      void find(Element e) {
        if (name != null || ++n > 400) return;
        final t = '${e.widget.runtimeType}';
        if (t.endsWith('Screen') || t.endsWith('Page')) {
          name = t.replaceAll(RegExp(r'^_|(Screen|Page)$'), '').toLowerCase();
          return;
        }
        e.visitChildren(find);
      }

      try {
        (r.subtreeContext as Element?)?.visitChildren(find);
      } catch (_) {}
      Problems._route = name ?? (r is PopupRoute ? 'dialog' : 'page');
      Problems.step('open ${Problems._route}');
    });
  }

  @override
  void didPush(Route route, Route? previousRoute) => _look(route);
  @override
  void didPop(Route route, Route? previousRoute) => _look(previousRoute);
  @override
  void didRemove(Route route, Route? previousRoute) => _look(previousRoute);
  @override
  void didReplace({Route? newRoute, Route? oldRoute}) => _look(newRoute);
}

/// The big player: does the film start, does it have a picture, does it move? Looks every 5 s.
class VideoWatch {
  VideoWatch(this.player) {
    _err = player.stream.error.listen((e) => _lastErr = e);
    _t = Timer.periodic(const Duration(seconds: 5), (_) => _look());
  }
  final Player player;
  late final StreamSubscription<String> _err;
  late final Timer _t;
  String _kind = '', _lastErr = '';
  bool _live = false, _told = true;
  Duration _pos = Duration.zero;
  int _wait = 0, _still = 0, _moved = 0;

  void opened(String url, {required bool live}) {
    _kind = Problems.fileKind(url);
    _live = live;
    _told = false;
    _lastErr = '';
    _pos = Duration.zero;
    _wait = _still = _moved = 0;
  }

  void _look() {
    if (_told || !Problems._shown) return;
    final s = player.state;
    if (_moved == 0) {
      if (s.position == Duration.zero || s.position == _pos) {
        // Live TV has its own judge (LiveWatch)
        if (!_live && ++_wait >= 7) _tell('video-start', 'mpv $_kind: ${_lastErr.isEmpty ? 'no start after 35 s' : _lastErr}');
        _pos = s.position;
        return;
      }
    }
    if (!s.playing || s.completed) return;
    if (s.position == _pos) {
      if (++_still >= 6 && !_live) _tell('video-stuck', 'mpv $_kind: stopped 30 s${s.buffering ? ', buffering' : ''}');
      return;
    }
    _still = 0;
    _pos = s.position;
    // 'auto' and 'no' are always listed; a radio channel has nothing more
    if (++_moved >= 3 && (s.width ?? 0) == 0 && s.tracks.video.any((v) => v.id != 'auto' && v.id != 'no')) _tell('video-black', 'mpv $_kind: sound, no picture');
  }

  void _tell(String kind, String detail) {
    _told = true;
    Problems.report(kind, detail, place: _live ? 'live' : 'play');
  }

  void dispose() {
    _t.cancel();
    _err.cancel();
  }
}
