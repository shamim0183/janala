/// Colours, words (Bangla / English) and the small things every screen shares:
/// watch progress, Watch later / Favourite lists, settings.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import '../engine/engine.dart';

const bg = Color(0xFF07070A);
const ink900 = Color(0xFF101016);
const ink800 = Color(0xFF16161D);
const ink700 = Color(0xFF22222B);
const brand = Color(0xFFE50914);
const amber = Color(0xFFFBBF24);
const bdGreen = Color(0xFF22C55E);

class JanalaThemeSpec {
  final String id, nameEn, nameBn;
  final Color bg, ink900, ink800, ink700, accent;
  final bool free;
  const JanalaThemeSpec({
    required this.id,
    required this.nameEn,
    required this.nameBn,
    required this.bg,
    required this.ink900,
    required this.ink800,
    required this.ink700,
    required this.accent,
    this.free = false,
  });
}

const kJanalaThemes = [
  JanalaThemeSpec(id: 'red', nameEn: 'Janala Red', nameBn: 'জানালা রেড', bg: Color(0xFF07070A), ink900: Color(0xFF101016), ink800: Color(0xFF16161D), ink700: Color(0xFF22222B), accent: Color(0xFFE50914), free: true),
  JanalaThemeSpec(id: 'oled', nameEn: 'OLED Black', nameBn: 'OLED ব্ল্যাক', bg: Color(0xFF000000), ink900: Color(0xFF060608), ink800: Color(0xFF0E0E12), ink700: Color(0xFF1B1B22), accent: Color(0xFFE50914)),
  JanalaThemeSpec(id: 'emerald', nameEn: 'BD Emerald', nameBn: 'এমেরাল্ড গ্রিন', bg: Color(0xFF050908), ink900: Color(0xFF0A1310), ink800: Color(0xFF101D18), ink700: Color(0xFF1B2F27), accent: Color(0xFF10B981)),
  JanalaThemeSpec(id: 'gold', nameEn: 'Royal Gold', nameBn: 'রয়্যাল গোল্ড', bg: Color(0xFF090805), ink900: Color(0xFF13110B), ink800: Color(0xFF1C1911), ink700: Color(0xFF2C271B), accent: Color(0xFFF59E0B)),
  JanalaThemeSpec(id: 'blue', nameEn: 'Midnight Blue', nameBn: 'মিডনাইট ব্লু', bg: Color(0xFF050810), ink900: Color(0xFF0B1120), ink800: Color(0xFF121B31), ink700: Color(0xFF1E2C4D), accent: Color(0xFF3B82F6)),
  JanalaThemeSpec(id: 'violet', nameEn: 'AMOLED Violet', nameBn: 'ভায়োলেট', bg: Color(0xFF040308), ink900: Color(0xFF0B0814), ink800: Color(0xFF140F24), ink700: Color(0xFF241B3E), accent: Color(0xFFA855F7)),
];

class AppTheme {
  static final current = ValueNotifier<String>('red');
  static final previewLeft = ValueNotifier<int>(0);
  static VoidCallback? onChanged;

  static String? _savedBeforePreview;
  static Timer? _previewTimer;

  static bool get isPreviewing => previewLeft.value > 0;
  static String get savedId => _savedBeforePreview ?? current.value;

  static JanalaThemeSpec get spec => kJanalaThemes.firstWhere((x) => x.id == current.value, orElse: () => kJanalaThemes.first);
  static Color get surfaceBg => spec.bg;
  static Color get surface900 => spec.ink900;
  static Color get surface800 => spec.ink800;
  static Color get surface700 => spec.ink700;
  static Color get accent => spec.accent;
  static int get updatedAt => Engine.prefs.getInt('theme:at') ?? 0;

  static bool get _supporterActive {
    final isSup = Engine.prefs.getBool('sync:supporter') ?? false;
    if (!isSup) return false;
    final until = Engine.prefs.getInt('sync:supporter-until') ?? 0;
    return until == 0 || until > DateTime.now().millisecondsSinceEpoch;
  }

  static void load() {
    if (isPreviewing) return;
    final saved = Engine.prefs.getString('theme:id') ?? 'red';
    final isSup = _supporterActive;
    final found = kJanalaThemes.where((x) => x.id == saved).firstOrNull;
    current.value = (found != null && (found.free || isSup)) ? found.id : 'red';
  }

  static void setTheme(String id, {int? atMs, bool notifySync = true}) {
    final found = kJanalaThemes.where((x) => x.id == id).firstOrNull;
    if (found == null) return;
    if (!found.free && !_supporterActive) return;
    _previewTimer?.cancel();
    _previewTimer = null;
    _savedBeforePreview = null;
    previewLeft.value = 0;
    current.value = found.id;
    Engine.prefs.setString('theme:id', found.id);
    Engine.prefs.setInt('theme:at', atMs ?? DateTime.now().millisecondsSinceEpoch);
    if (notifySync) onChanged?.call();
  }

  /// Temporarily previews any theme live across the entire app for [seconds] (default 15s), then reverts automatically.
  static void startPreview(String id, {int seconds = 15}) {
    final found = kJanalaThemes.where((x) => x.id == id).firstOrNull;
    if (found == null) return;
    _savedBeforePreview ??= current.value;
    _previewTimer?.cancel();
    current.value = found.id;
    previewLeft.value = seconds;
    _previewTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (previewLeft.value <= 1) {
        stopPreview();
      } else {
        previewLeft.value = previewLeft.value - 1;
      }
    });
  }

  static void stopPreview() {
    _previewTimer?.cancel();
    _previewTimer = null;
    final restore = _savedBeforePreview;
    _savedBeforePreview = null;
    previewLeft.value = 0;
    if (restore != null) {
      final found = kJanalaThemes.where((x) => x.id == restore).firstOrNull;
      current.value = (found != null && (found.free || _supporterActive)) ? found.id : 'red';
    }
  }
}

class AppState {
  static final lang = ValueNotifier<String>('en');
  /// Default video quality preference on Android TV: '1080p' (default, smooth on 2 GB RAM TVs), '4k', or '720p'
  static final tvQuality = ValueNotifier<String>('1080p');
  /// the bottom-bar / side-menu tab now on screen (3 = Live TV): Live TV's small player pauses on other tabs
  static final tab = ValueNotifier<int>(0);

  static void load() {
    lang.value = Engine.prefs.getString('lang') ?? 'en'; // English unless the viewer picks বাংলা
    final savedQ = Engine.prefs.getString('tv-quality') ?? '1080p';
    tvQuality.value = (savedQ == '4k' || savedQ == '1080p' || savedQ == '720p') ? savedQ : '1080p';
    AppTheme.load();
    if (!Engine.prefs.containsKey('first-open-at')) {
      Engine.prefs.setInt('first-open-at', DateTime.now().millisecondsSinceEpoch);
    }
  }

  static void setLang(String l) {
    lang.value = l;
    Engine.prefs.setString('lang', l);
  }

  static void setTvQuality(String q) {
    final clean = (q == '4k' || q == '1080p' || q == '720p') ? q : '1080p';
    tvQuality.value = clean;
    Engine.prefs.setString('tv-quality', clean);
  }

  /// an Android TV / Google TV box or Android projector: remote-first (set once at start)
  static bool tv = false;
  /// Android device with <= ~2.5 GB RAM (e.g. 2 GB Android 13 projectors, TV boxes, budget phones)
  static bool lowRam = false;
  static Future<void> detectTv() async {
    if (!isAndroidApp) return;
    const ch = MethodChannel('net.janala.next/update');
    try {
      tv = await ch.invokeMethod<bool>('tv') ?? false;
    } catch (_) {}
    try {
      lowRam = await ch.invokeMethod<bool>('lowRam') ?? false;
    } catch (_) {}
  }

  /// in-app player (mpv) or an installed one (MX Player, VLC…)
  static String get player => Engine.prefs.getString('player') ?? 'app';
  static set player(String v) => Engine.prefs.setString('player', v);

  /// Built-in player decoding: 'auto' (hardware, the default) or 'compat' (software). Some TV chips draw a
  /// broken, blocky / striped picture with hardware decoding; 'compat' fixes that at the cost of a bit more CPU.
  static String get decoder => Engine.prefs.getString('play:decoder') ?? 'auto';
  static set decoder(String v) => Engine.prefs.setString('play:decoder', v);

  /// the window-opening tune on the splash screen (Settings, like Normal Janala; #120)
  static const introSoundKey = 'ui:intro-sound';
  static bool get introSound => Engine.prefs.getBool(introSoundKey) ?? true;
  static set introSound(bool v) => Engine.prefs.setBool(introSoundKey, v);

  /// #148: every movie / episode starts at this speed
  static const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
  static double get defaultSpeed {
    final v = Engine.prefs.getDouble('play:speed') ?? 1.0;
    return speeds.contains(v) ? v : 1.0;
  }

  static set defaultSpeed(double v) => Engine.prefs.setDouble('play:speed', v);

  /// #220: Android/iOS player starting brightness ('system' = device default, 'max' = 100%)
  static String get defaultBrightness => Engine.prefs.getString('play:bright') == 'max' ? 'max' : 'system';
  static set defaultBrightness(String v) => Engine.prefs.setString('play:bright', v == 'max' ? 'max' : 'system');

  /// #220: remembered brightness per movie/series (capped at 200 entries)
  static const _brightMapKey = 'play:title-bright';
  static Map<String, double> _brightMap() {
    try {
      final raw = Engine.prefs.getString(_brightMapKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final out = <String, double>{};
      for (final e in decoded.entries) {
        final v = (e.value as num?)?.toDouble();
        if (v != null && v >= 0.02 && v <= 1.0) out['${e.key}'] = v;
      }
      return out;
    } catch (_) {
      return {};
    }
  }

  static double? titleBrightness(String titleKey) {
    final k = titleKey.trim();
    if (k.isEmpty) return null;
    return _brightMap()[k];
  }

  static void saveTitleBrightness(String titleKey, double level) {
    final k = titleKey.trim();
    if (k.isEmpty || level < 0.02 || level > 1.0) return;
    final m = _brightMap();
    m.remove(k);
    m[k] = double.parse(level.toStringAsFixed(3));
    while (m.length > 200) {
      m.remove(m.keys.first);
    }
    try {
      Engine.prefs.setString(_brightMapKey, jsonEncode(m));
    } catch (_) {}
  }

  /// #220: jump to Search pre-filled with an actor / director name from TitleScreen
  static final searchRequest = ValueNotifier<String?>(null);
  static void openSearch(BuildContext context, String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    searchRequest.value = q;
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  // ── #16: audio / subtitle language order, blocked languages, favourite servers (same as Normal Janala) ──
  /// bumps when any of these change, so Settings and title pages redraw
  static final langPrefs = ValueNotifier<int>(0);
  static List<String> _list(String k) => Engine.prefs.getStringList(k) ?? const <String>[];
  static void _setList(String k, List<String> v) {
    Engine.prefs.setStringList(k, v);
    langPrefs.value++;
  }

  /// wanted audio languages, in order ('eng', 'ben', … from kLangs); empty = the file's own default
  static List<String> get audioLangs => _list('lang:audio');
  static set audioLangs(List<String> v) => _setList('lang:audio', v);
  // a language in the order is never blocked too (#16 feedback): the order wins
  static List<String> get audioBlock => _list('lang:audio-block').where((c) => !audioLangs.contains(c)).toList();
  static set audioBlock(List<String> v) => _setList('lang:audio-block', v);
  static List<String> get subLangs => _list('lang:sub');
  static set subLangs(List<String> v) => _setList('lang:sub', v);
  static List<String> get subBlock => _list('lang:sub-block').where((c) => !subLangs.contains(c)).toList();
  static set subBlock(List<String> v) => _setList('lang:sub-block', v);

  /// starred servers (server ids): their files are listed and played first
  static List<String> get favServers => _list('fav-servers');
  static bool isFavServer(String? id) => id != null && favServers.contains(id);
  static void setFavServers(List<String> v) => _setList('fav-servers', v);
  static void toggleFavServer(String id) {
    final f = favServers;
    setFavServers(f.contains(id) ? f.where((x) => x != id).toList() : [...f, id]);
  }
}

/// the word in the chosen language
String t(String en, String bn) => AppState.lang.value == 'bn' ? bn : en;

/// Bangla digits when the app speaks Bangla
String bnNum(Object n) => AppState.lang.value == 'bn' ? '$n'.replaceAllMapped(RegExp(r'\d'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]) : '$n';

String fmtTime(int s) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
  return h > 0 ? '$h:${two(m)}:${two(x)}' : '${two(m)}:${two(x)}';
}

String fmtSize(int? b) {
  if (b == null || b <= 0) return '';
  const u = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = b.toDouble();
  var i = 0;
  while (v >= 1024 && i < u.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(v >= 100 || i < 2 ? 0 : 1)} ${u[i]}';
}

void toast(BuildContext context, String msg, {bool? ok}) {
  final lower = msg.toLowerCase();
  final isErr = ok == false ||
      (ok == null &&
          (lower.contains('could not') ||
              lower.contains('failed') ||
              lower.contains('error') ||
              lower.contains('invalid') ||
              lower.contains('not found') ||
              msg.contains('যায়নি') ||
              msg.contains('ভুল') ||
              msg.contains('ব্যর্থ')));
  final isOk = ok == true ||
      (ok == null &&
          !isErr &&
          (msg.contains('✓') ||
              lower.contains('copied') ||
              lower.contains('added') ||
              lower.contains('verified') ||
              lower.contains('saved') ||
              lower.contains('done') ||
              msg.contains('কপি') ||
              msg.contains('সফল') ||
              msg.contains('হয়েছে')));

  final accent = isErr ? const Color(0xFFF43F5E) : isOk ? bdGreen : const Color(0xFF38BDF8);
  final icon = isErr ? Icons.error_rounded : isOk ? Icons.check_circle_rounded : Icons.info_rounded;
  final wide = MediaQuery.maybeOf(context)?.size.width ?? 0;

  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        width: wide >= 520 ? 400 : null,
        margin: wide >= 520 ? null : const EdgeInsets.fromLTRB(16, 0, 16, 18),
        padding: EdgeInsets.zero,
        duration: const Duration(milliseconds: 2800),
        content: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF14141E),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withValues(alpha: 0.55), width: 1.2),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 20, offset: const Offset(0, 8)),
              BoxShadow(color: accent.withValues(alpha: 0.16), blurRadius: 14, spreadRadius: 0),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.withValues(alpha: 0.18),
                ),
                child: Icon(icon, color: accent, size: 18),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  msg,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700, height: 1.3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
}

/// Where you stopped, per movie / episode (using Normal Janala's cross-server key format:
/// `titleKey|movie` & `titleKey|SxE`), and the "Continue watching" row (newest first).
class Progress {
  static VoidCallback? onChanged;

  static String keyFor(String titleKey, {int? season, int? episode}) =>
      season != null && episode != null ? '$titleKey|${season}x$episode' : '$titleKey|movie';

  static Map<String, dynamic> _syncProgMap() => readJson('sync:prog');
  static Map<String, dynamic> _syncEpMap() => readJson('sync:ep');
  static Map<String, dynamic> _syncContMap() => readJson('sync:continue');

  static int pos(String key, {String? legacyUrl}) {
    final sp = _syncProgMap()[key];
    if (sp is Map) {
      final p = (sp['p'] as num?)?.toInt();
      if (p != null) return p;
    }
    final direct = Engine.prefs.getInt('pos:$key');
    if (direct != null) return direct;
    if (legacyUrl != null && legacyUrl.isNotEmpty) {
      return Engine.prefs.getInt('pos:$legacyUrl') ?? 0;
    }
    return 0;
  }

  /// watched to the end on this device (kept after the resume point goes back to 0)
  static bool watched(String key) {
    final sp = _syncProgMap()[key];
    // the synced entry is the truth (it follows the newest play on any of your devices); the local flag
    // only covers entries trimmed from the synced list
    if (sp is Map) return sp['w'] == 1;
    return Engine.prefs.getBool('w:$key') ?? false;
  }

  /// 0..1 how much of one episode / movie was watched (1 when finished, 0 when the length is unknown)
  static double partOf(String key, {String? legacyUrl}) {
    if (watched(key)) return 1;
    final sp = _syncProgMap()[key];
    final d = sp is Map ? ((sp['d'] as num?)?.toInt() ?? 0) : 0;
    final p = pos(key, legacyUrl: legacyUrl);
    return d > 0 && p > 0 ? (p / d).clamp(0.0, 1.0) : 0;
  }

  /// seconds still to go on a half-watched episode (0 if unknown or finished)
  static int leftOf(String key, {String? legacyUrl}) {
    if (watched(key)) return 0;
    final sp = _syncProgMap()[key];
    final d = sp is Map ? ((sp['d'] as num?)?.toInt() ?? 0) : 0;
    final p = pos(key, legacyUrl: legacyUrl);
    return d > 0 && p > 0 ? (d - p).clamp(0, d) : 0;
  }

  /// The video played to its end: remember it as watched even if its length was never known.
  /// [more]: another episode comes after it, so the series stays in "Continue watching".
  static void markWatched(String titleKey, String progressKey, {String? legacyUrl, String? label, bool more = false}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    Engine.prefs.setInt('pos:$progressKey', 0);
    if (legacyUrl != null && legacyUrl.isNotEmpty) Engine.prefs.setInt('pos:$legacyUrl', 0);
    Engine.prefs.setBool('w:$progressKey', true);
    Engine.prefs.setInt('tpos:$titleKey', 0);
    final sp = _syncProgMap();
    final old = sp[progressKey];
    final d = old is Map ? ((old['d'] as num?)?.toInt() ?? 0) : 0;
    sp[progressKey] = {'p': 0, 'd': d, 'u': now, 'w': 1, if (label != null && label.isNotEmpty) 'l': label};
    Engine.prefs.setString('sync:prog', jsonEncode(sp));
    final contMeta = _syncContMap();
    contMeta[titleKey] = {'u': now, if (!more) 'del': 1};
    Engine.prefs.setString('sync:continue', jsonEncode(contMeta));
    Engine.prefs.setStringList('continue', [if (more) titleKey, ...continueKeys().where((k) => k != titleKey)]);
    Engine.changed.value++;
    onChanged?.call();
  }

  /// "Not watched" picked by hand: back to the start (newest change wins on your other devices too)
  static void markUnwatched(String titleKey, String progressKey, {String? legacyUrl, String? label}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    Engine.prefs.setInt('pos:$progressKey', 0);
    if (legacyUrl != null && legacyUrl.isNotEmpty) Engine.prefs.setInt('pos:$legacyUrl', 0);
    Engine.prefs.setBool('w:$progressKey', false);
    final sp = _syncProgMap();
    final old = sp[progressKey];
    final d = old is Map ? ((old['d'] as num?)?.toInt() ?? 0) : 0;
    sp[progressKey] = {'p': 0, 'd': d, 'u': now, if (label != null && label.isNotEmpty) 'l': label};
    Engine.prefs.setString('sync:prog', jsonEncode(sp));
    Engine.changed.value++;
    onChanged?.call();
  }

  static double? fraction(String titleKey) {
    final d = Engine.prefs.getInt('dur:$titleKey') ?? 0;
    final p = Engine.prefs.getInt('tpos:$titleKey') ?? 0;
    return d > 0 && p > 0 ? (p / d).clamp(0.0, 1.0) : null;
  }

  static List<String> continueKeys() => Engine.prefs.getStringList('continue') ?? const [];

  /// [more]: another episode comes after this one, so the series stays in "Continue watching" when it ends.
  static void save(String titleKey, String progressKey, int pos, int dur, {String? legacyUrl, String? label, int? atMs, bool more = false, bool notifySync = true}) {
    if (dur <= 0) return;
    final now = atMs ?? DateTime.now().millisecondsSinceEpoch;
    // watched: 92 % or the last 3 minutes (the credits), also after skipping through it (#127)
    final done = pos >= dur - 180 || pos >= dur * 0.92;
    final savedPos = done ? 0 : pos;
    Engine.prefs.setInt('pos:$progressKey', savedPos);
    if (legacyUrl != null && legacyUrl.isNotEmpty) Engine.prefs.setInt('pos:$legacyUrl', savedPos);
    Engine.prefs.setInt('tpos:$titleKey', savedPos);
    Engine.prefs.setInt('dur:$titleKey', dur);

    final sp = _syncProgMap();
    // watched: set at the end, kept when it was only opened for a moment, cleared once re-watched for a minute
    final wasWatched = watched(progressKey);
    final isWatched = done || (wasWatched && pos < 60);
    Engine.prefs.setBool('w:$progressKey', isWatched);
    sp[progressKey] = {'p': savedPos, 'd': dur, 'u': now, if (isWatched) 'w': 1, if (label != null && label.isNotEmpty) 'l': label};
    // Keep newest 150 entries
    if (sp.length > 150) {
      final sorted = sp.entries.toList()..sort((a, b) => (((b.value as Map)['u'] as num?)?.toInt() ?? 0).compareTo((((a.value as Map)['u'] as num?)?.toInt() ?? 0)));
      sp
        ..clear()
        ..addEntries(sorted.take(150));
    }
    Engine.prefs.setString('sync:prog', jsonEncode(sp));

    final contMeta = _syncContMap();
    final l = [...continueKeys()];
    final had = l.remove(titleKey);
    // the first minute doesn't put a title in, but it doesn't take one out either (the next episode was just opened)
    if (done ? more : pos >= 60 || had) {
      l.insert(0, titleKey);
      contMeta[titleKey] = {'u': now};
    } else if (done) {
      contMeta[titleKey] = {'u': now, 'del': 1};
    }
    Engine.prefs.setString('sync:continue', jsonEncode(contMeta));
    Engine.prefs.setStringList('continue', l.take(30).toList());
    Engine.changed.value++;
    if (notifySync) onChanged?.call();
  }

  /// "remove from Continue watching"
  static void forget(String titleKey, {bool notifySync = true}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final contMeta = _syncContMap();
    contMeta[titleKey] = {'u': now, 'del': 1};
    Engine.prefs.setString('sync:continue', jsonEncode(contMeta));
    Engine.prefs.setStringList('continue', [...continueKeys()]..remove(titleKey));
    Engine.changed.value++;
    if (notifySync) onChanged?.call();
  }

  /// the last episode played of a series: "s:e"
  static String? lastEpisode(String titleKey) => Engine.prefs.getString('ep:$titleKey');
  static void setLastEpisode(String titleKey, int s, int e, {int? atMs, bool notifySync = true}) {
    final now = atMs ?? DateTime.now().millisecondsSinceEpoch;
    Engine.prefs.setString('ep:$titleKey', '$s:$e');
    final eps = _syncEpMap();
    eps[titleKey] = {'v': '$s:$e', 'u': now};
    Engine.prefs.setString('sync:ep', jsonEncode(eps));
    if (notifySync) onChanged?.call();
  }

  static Map<String, dynamic> exportProg() => _syncProgMap();
  static Map<String, dynamic> exportEp() => _syncEpMap();
  static List<Map<String, dynamic>> exportContinue() {
    final meta = _syncContMap();
    final out = <String, Map<String, dynamic>>{};
    for (final e in meta.entries) {
      if (e.value is Map) {
        final m = e.value as Map;
        out[e.key] = {'k': e.key, 'u': (m['u'] as num?)?.toInt() ?? 0, if (m['del'] == 1) 'del': 1};
      }
    }
    final cur = continueKeys();
    final now = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < cur.length; i++) {
      out.putIfAbsent(cur[i], () => {'k': cur[i], 'u': now - i * 1000});
    }
    return out.values.toList();
  }

  /// Applies merged remote progress & continue-watching without clobbering newer local items.
  static void applyRemote(Map<String, dynamic> data) {
    var dirty = false;
    final localProg = _syncProgMap();
    final remoteProg = data['prog'];
    if (remoteProg is Map) {
      for (final e in remoteProg.entries) {
        if (e.value is! Map) continue;
        final rv = Map<String, dynamic>.from(e.value as Map);
        final ru = (rv['u'] as num?)?.toInt() ?? 0;
        final lv = localProg[e.key];
        final lu = lv is Map ? ((lv['u'] as num?)?.toInt() ?? 0) : -1;
        // only a NEWER entry wins: the same time is our own push coming back, and an older
        // server drops 'w', so taking it undid "watched" right after it was marked (#127)
        if (ru > lu) {
          localProg['${e.key}'] = rv;
          final p = (rv['p'] as num?)?.toInt() ?? 0;
          // kept on its own too, for when the entry is trimmed from the synced list
          if (rv['w'] == 1) {
            Engine.prefs.setBool('w:${e.key}', true);
          } else if (p > 0) {
            Engine.prefs.setBool('w:${e.key}', false);
          }
          final d = (rv['d'] as num?)?.toInt() ?? 0;
          final tk = '${e.key}'.split('|').first;
          Engine.prefs.setInt('pos:${e.key}', p);
          if (d > 0) {
            Engine.prefs.setInt('tpos:$tk', p);
            Engine.prefs.setInt('dur:$tk', d);
          }
          dirty = true;
        } else if (ru == lu && rv['w'] == 1 && (lv as Map)['w'] != 1) {
          // the same play, but it reached this device before the server passed "watched" on
          localProg['${e.key}'] = {...lv, 'p': 0, 'w': 1};
          Engine.prefs.setInt('pos:${e.key}', 0);
          Engine.prefs.setBool('w:${e.key}', true);
          dirty = true;
        }
      }
      Engine.prefs.setString('sync:prog', jsonEncode(localProg));
    }

    final localEp = _syncEpMap();
    final remoteEp = data['ep'];
    if (remoteEp is Map) {
      for (final e in remoteEp.entries) {
        if (e.value is! Map) continue;
        final rv = Map<String, dynamic>.from(e.value as Map);
        final ru = (rv['u'] as num?)?.toInt() ?? 0;
        final lv = localEp[e.key];
        final lu = lv is Map ? ((lv['u'] as num?)?.toInt() ?? 0) : -1;
        final v = '${rv['v'] ?? ''}';
        if (ru >= lu && v.contains(':')) {
          localEp['${e.key}'] = rv;
          Engine.prefs.setString('ep:${e.key}', v);
          dirty = true;
        }
      }
      Engine.prefs.setString('sync:ep', jsonEncode(localEp));
    }

    final remoteCont = data['continue'];
    if (remoteCont is List) {
      final meta = _syncContMap();
      for (final item in remoteCont) {
        if (item is! Map) continue;
        final k = '${item['k'] ?? ''}';
        if (k.isEmpty) continue;
        final ru = (item['u'] as num?)?.toInt() ?? 0;
        final lv = meta[k];
        final lu = lv is Map ? ((lv['u'] as num?)?.toInt() ?? 0) : -1;
        if (ru >= lu) {
          meta[k] = {'u': ru, if (item['del'] == 1) 'del': 1};
          dirty = true;
        }
      }
      Engine.prefs.setString('sync:continue', jsonEncode(meta));
      final active = meta.entries
          .where((e) => e.value is Map && (e.value as Map)['del'] != 1)
          .toList()
        ..sort((a, b) => (((b.value as Map)['u'] as num?)?.toInt() ?? 0).compareTo((((a.value as Map)['u'] as num?)?.toInt() ?? 0)));
      Engine.prefs.setStringList('continue', active.map((e) => e.key).take(30).toList());
    }
    if (dirty) Engine.changed.value++;
  }
}

/// Watch later / Favourite: title keys kept on this phone (with sync tombstones).
class MyLists {
  static VoidCallback? onChanged;

  static List<String> keys(String list) => Engine.prefs.getStringList('list:$list') ?? const [];
  static bool has(String list, String key) => keys(list).contains(key);
  static Map<String, dynamic> _meta(String list) => readJson('sync:list:$list');

  static void toggle(String list, String key, {bool notifySync = true}) {
    final l = [...keys(list)];
    final removing = l.contains(key);
    removing ? l.remove(key) : l.insert(0, key);
    Engine.prefs.setStringList('list:$list', l);
    final m = _meta(list);
    m[key] = {'u': DateTime.now().millisecondsSinceEpoch, if (removing) 'del': 1};
    Engine.prefs.setString('sync:list:$list', jsonEncode(m));
    Engine.changed.value++;
    if (notifySync) onChanged?.call();
  }

  static List<Map<String, dynamic>> exportList(String list) {
    final m = _meta(list);
    final out = <String, Map<String, dynamic>>{};
    for (final e in m.entries) {
      if (e.value is Map) {
        final v = e.value as Map;
        out[e.key] = {'k': e.key, 'u': (v['u'] as num?)?.toInt() ?? 0, if (v['del'] == 1) 'del': 1};
      }
    }
    final cur = keys(list);
    final now = DateTime.now().millisecondsSinceEpoch;
    for (var i = 0; i < cur.length; i++) {
      out.putIfAbsent(cur[i], () => {'k': cur[i], 'u': now - i * 1000});
    }
    return out.values.toList();
  }

  static void applyRemote(String list, dynamic remote) {
    if (remote is! List) return;
    final m = _meta(list);
    var dirty = false;
    for (final item in remote) {
      if (item is! Map) continue;
      final k = '${item['k'] ?? ''}';
      if (k.isEmpty) continue;
      final ru = (item['u'] as num?)?.toInt() ?? 0;
      final lv = m[k];
      final lu = lv is Map ? ((lv['u'] as num?)?.toInt() ?? 0) : -1;
      if (ru >= lu) {
        m[k] = {'u': ru, if (item['del'] == 1) 'del': 1};
        dirty = true;
      }
    }
    if (!dirty) return;
    Engine.prefs.setString('sync:list:$list', jsonEncode(m));
    final active = m.entries
        .where((e) => e.value is Map && (e.value as Map)['del'] != 1)
        .toList()
      ..sort((a, b) => (((b.value as Map)['u'] as num?)?.toInt() ?? 0).compareTo((((a.value as Map)['u'] as num?)?.toInt() ?? 0)));
    Engine.prefs.setStringList('list:$list', active.map((e) => e.key).toList());
    Engine.changed.value++;
  }
}

/// for anything we keep as JSON in prefs
Map<String, dynamic> readJson(String key) {
  try {
    return Map<String, dynamic>.from(jsonDecode(Engine.prefs.getString(key) ?? '{}') as Map);
  } catch (_) {
    return {};
  }
}

/// Windows / Mac / Linux build (mouse + keyboard, a big window)
bool get isDesktop => !kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.macOS || defaultTargetPlatform == TargetPlatform.linux);
bool get isAndroidApp => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// open a link in the phone's / computer's own app (Telegram, the browser…)
Future<void> openUrl(String url) async {
  try {
    if (isAndroidApp) {
      await AndroidIntent(action: 'action_view', data: url).launch();
    } else if (!kIsWeb && Platform.isWindows) {
      await Process.run('rundll32', ['url.dll,FileProtocolHandler', url]);
    } else if (!kIsWeb && Platform.isMacOS) {
      await Process.run('open', [url]);
    } else if (!kIsWeb && Platform.isLinux) {
      await Process.run('xdg-open', [url]);
    }
  } catch (_) {}
}
