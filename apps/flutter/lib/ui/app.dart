/// Colours, words (Bangla / English) and the small things every screen shares:
/// watch progress, Watch later / Favourite lists, settings.
library;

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

class AppState {
  static final lang = ValueNotifier<String>('en');

  static void load() => lang.value = Engine.prefs.getString('lang') ?? 'en'; // English unless the viewer picks বাংলা

  static void setLang(String l) {
    lang.value = l;
    Engine.prefs.setString('lang', l);
  }

  /// an Android TV / Google TV box: remote-first (set once at start)
  static bool tv = false;
  static Future<void> detectTv() async {
    if (!isAndroidApp) return;
    try {
      tv = await const MethodChannel('net.janala.next/update').invokeMethod<bool>('tv') ?? false;
    } catch (_) {}
  }

  /// in-app player (mpv) or an installed one (MX Player, VLC…)
  static String get player => Engine.prefs.getString('player') ?? 'app';
  static set player(String v) => Engine.prefs.setString('player', v);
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

void toast(BuildContext context, String msg) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 3)));

/// Where you stopped, per file / episode, and the "Continue watching" row (title keys, newest first).
class Progress {
  static int pos(String fileKey) => Engine.prefs.getInt('pos:$fileKey') ?? 0;
  static double? fraction(String titleKey) {
    final d = Engine.prefs.getInt('dur:$titleKey') ?? 0;
    final p = Engine.prefs.getInt('tpos:$titleKey') ?? 0;
    return d > 0 && p > 0 ? (p / d).clamp(0.0, 1.0) : null;
  }

  static List<String> continueKeys() => Engine.prefs.getStringList('continue') ?? const [];

  static void save(String titleKey, String fileKey, int pos, int dur) {
    if (dur <= 0) return;
    final done = pos > dur - 120 || pos > dur * 0.95;
    Engine.prefs.setInt('pos:$fileKey', done ? 0 : pos);
    Engine.prefs.setInt('tpos:$titleKey', done ? 0 : pos);
    Engine.prefs.setInt('dur:$titleKey', dur);
    final l = [...continueKeys()]..remove(titleKey);
    if (!done && pos >= 60) l.insert(0, titleKey);
    Engine.prefs.setStringList('continue', l.take(30).toList());
    Engine.changed.value++;
  }

  /// "remove from Continue watching"
  static void forget(String titleKey) {
    Engine.prefs.setStringList('continue', [...continueKeys()]..remove(titleKey));
    Engine.changed.value++;
  }

  /// the last episode played of a series: "s:e"
  static String? lastEpisode(String titleKey) => Engine.prefs.getString('ep:$titleKey');
  static void setLastEpisode(String titleKey, int s, int e) => Engine.prefs.setString('ep:$titleKey', '$s:$e');
}

/// Watch later / Favourite: title keys kept on this phone.
class MyLists {
  static List<String> keys(String list) => Engine.prefs.getStringList('list:$list') ?? const [];
  static bool has(String list, String key) => keys(list).contains(key);
  static void toggle(String list, String key) {
    final l = [...keys(list)];
    l.contains(key) ? l.remove(key) : l.insert(0, key);
    Engine.prefs.setStringList('list:$list', l);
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
