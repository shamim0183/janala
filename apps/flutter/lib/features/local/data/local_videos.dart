/// "My videos": movies the viewer has on this phone / tablet / PC (downloaded anywhere, e.g. abroad,
/// no BDIX needed), played in Janala's own player (mpv, same codecs as VLC) with their own subtitles.
///
///  • Android: the file is NOT copied. The picker hands back its content:// address (with a lasting
///    read grant) and mpv reads it directly, so a 2 GB movie opens at once and takes no extra space.
///  • PC / Mac / Linux: the real file path.  • iOS: the picker's copy.
///  • Progress, chosen subtitle, subtitle timing / size are kept per file on this device only
///    (not in "Continue watching" / sync: other devices don't have the file).
library;

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:android_file_picker/android_file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../core/types.dart';
import '../../../engine/engine.dart';
import '../../../ui/app.dart';
import '../../playback/presentation/screens/player_screen.dart';

/// subtitle colours (#127), same as Normal Janala: white, yellow, green, sky blue, pink
const kSubColors = [0xFFFFFFFF, 0xFFFFE14D, 0xFF7CFC9A, 0xFF7FDBFF, 0xFFFFB3D9];
const kSubColorNames = [('White', 'সাদা'), ('Yellow', 'হলুদ'), ('Green', 'সবুজ'), ('Sky blue', 'আকাশি'), ('Pink', 'গোলাপি')];

class LocalVideo {
  /// content:// (Android) or a file path
  final String uri;
  final String name;
  final int? size;
  final int addedAt;
  final int lastAt;

  /// a subtitle file the viewer loaded for this video (path), shown again next time
  final String? subUri;
  final String? subName;

  const LocalVideo({required this.uri, required this.name, this.size, required this.addedAt, required this.lastAt, this.subUri, this.subName});

  String get key => LocalVideos.keyOf(uri);

  LocalVideo copyWith({int? lastAt, String? subUri, String? subName, bool clearSub = false}) => LocalVideo(
        uri: uri,
        name: name,
        size: size,
        addedAt: addedAt,
        lastAt: lastAt ?? this.lastAt,
        subUri: clearSub ? null : (subUri ?? this.subUri),
        subName: clearSub ? null : (subName ?? this.subName),
      );

  Map<String, dynamic> toJson() => {
        'u': uri,
        'n': name,
        if (size != null) 's': size,
        'a': addedAt,
        'l': lastAt,
        if (subUri != null) 'su': subUri,
        if (subName != null) 'sn': subName,
      };

  static LocalVideo? fromJson(Object? j) {
    if (j is! Map) return null;
    final u = j['u'], n = j['n'];
    if (u is! String || u.isEmpty || n is! String) return null;
    return LocalVideo(
      uri: u,
      name: n,
      size: (j['s'] as num?)?.toInt(),
      addedAt: (j['a'] as num?)?.toInt() ?? 0,
      lastAt: (j['l'] as num?)?.toInt() ?? 0,
      subUri: j['su'] as String?,
      subName: j['sn'] as String?,
    );
  }
}

/// what happened when the viewer tried to pick a file
enum PickResult { ok, cancelled, unsupported, notVideo }

class LocalVideos {
  static const _listKey = 'local:videos';
  static const maxRecent = 30;

  /// video / subtitle files the picker lets through (PC / iOS; Android uses video/*)
  static const videoExt = ['mp4', 'mkv', 'avi', 'mov', 'm4v', 'webm', 'wmv', 'flv', 'ts', 'm2ts', 'mts', 'mpg', 'mpeg', '3gp', 'ogv', 'vob'];
  static const subExt = ['srt', 'vtt', 'ass', 'ssa', 'sub'];

  static ValueNotifier<List<LocalVideo>>? _list;

  /// recent videos, newest first
  static ValueNotifier<List<LocalVideo>> get list => _list ??= ValueNotifier(_load());

  /// a video opened from outside (Android "Open with Janala"): the app shell plays it
  static final incoming = ValueNotifier<LocalVideo?>(null);

  static List<LocalVideo> _load() {
    try {
      final raw = Engine.prefs.getString(_listKey);
      if (raw == null || raw.isEmpty) return const [];
      return [for (final j in (jsonDecode(raw) as List)) LocalVideo.fromJson(j)].whereType<LocalVideo>().toList();
    } catch (_) {
      return const [];
    }
  }

  static void _store(List<LocalVideo> l) {
    final keep = l.take(maxRecent).toList(growable: false);
    list.value = keep;
    Engine.prefs.setString(_listKey, jsonEncode([for (final v in keep) v.toJson()]));
  }

  /// stable id for a file: two 32-bit rolling hashes of its address ("local:3f2a91c0-0b77e4d2").
  /// Small multipliers keep every step exact on the web too.
  static String keyOf(String uri) {
    var a = 7, b = 5381;
    for (final c in utf8.encode(uri)) {
      a = (a * 31 + c) & 0xFFFFFFFF;
      b = (b * 131 + c) & 0xFFFFFFFF;
    }
    return 'local:${a.toRadixString(16).padLeft(8, '0')}${b.toRadixString(16).padLeft(8, '0')}';
  }

  static bool isLocalKey(String titleKey) => titleKey.startsWith('local:');

  static LocalVideo? byKey(String key) {
    for (final v in list.value) {
      if (v.key == key) return v;
    }
    return null;
  }

  /// puts [v] first in the recent list (and updates it when it was there already)
  static LocalVideo remember(LocalVideo v) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final old = byKey(v.key);
    final merged = (old ?? v).copyWith(lastAt: now);
    final fresh = LocalVideo(
      uri: v.uri,
      name: v.name.isNotEmpty ? v.name : merged.name,
      size: v.size ?? merged.size,
      addedAt: old?.addedAt ?? now,
      lastAt: now,
      subUri: merged.subUri,
      subName: merged.subName,
    );
    _store([fresh, ...list.value.where((x) => x.key != v.key)]);
    return fresh;
  }

  /// takes it off the list (the file itself stays where it is)
  static void forget(String key) {
    _store(list.value.where((x) => x.key != key).toList());
    Engine.prefs.remove('lpos:$key');
    Engine.prefs.remove('ldur:$key');
    Engine.prefs.remove('lsubd:$key');
  }

  // ── progress (this device only) ───────────────────────────────────────────
  static int pos(String key) => Engine.prefs.getInt('lpos:$key') ?? 0;
  static int dur(String key) => Engine.prefs.getInt('ldur:$key') ?? 0;
  static double? fraction(String key) {
    final d = dur(key), p = pos(key);
    return d > 0 && p > 0 ? (p / d).clamp(0.0, 1.0) : null;
  }

  static void save(String key, int pos, int dur) {
    if (dur <= 0) return;
    final done = pos > dur - 120 || pos > dur * 0.95;
    Engine.prefs.setInt('lpos:$key', done ? 0 : pos);
    Engine.prefs.setInt('ldur:$key', dur);
  }

  // ── subtitles ──────────────────────────────────────────────────────────────
  static void setSubtitle(String key, String? uri, String? name) {
    final v = byKey(key);
    if (v == null) return;
    _store([for (final x in list.value) x.key == key ? (uri == null ? x.copyWith(clearSub: true) : x.copyWith(subUri: uri, subName: name)) : x]);
  }

  /// a subtitle file the viewer loaded for any video (BDIX movies too), by progress key
  static (String, String)? userSub(String key) {
    final raw = Engine.prefs.getString('usub:$key');
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map;
      final u = m['u'] as String?, n = m['n'] as String?;
      return u == null || u.isEmpty ? null : (u, n ?? 'Subtitle');
    } catch (_) {
      return null;
    }
  }

  static void setUserSub(String key, String? uri, String? name) {
    if (uri == null) {
      Engine.prefs.remove('usub:$key');
    } else {
      Engine.prefs.setString('usub:$key', jsonEncode({'u': uri, 'n': name ?? ''}));
    }
    if (isLocalKey(key)) setSubtitle(key, uri, name);
  }

  /// subtitle timing in seconds (+ = later), per video; other videos: 0
  static double subDelay(String key) => Engine.prefs.getDouble('lsubd:$key') ?? 0;
  static void setSubDelay(String key, double s) => Engine.prefs.setDouble('lsubd:$key', s);

  /// subtitle size for every video (mpv sub-scale)
  /// subtitle colour (#127): index into kSubColors, for every video
  static int get subColor => (Engine.prefs.getInt('local:subcolor') ?? 0).clamp(0, kSubColors.length - 1);
  static set subColor(int v) => Engine.prefs.setInt('local:subcolor', v);
  static double get subScale => Engine.prefs.getDouble('local:subscale') ?? 1.0;
  static set subScale(double v) => Engine.prefs.setDouble('local:subscale', v);

  /// subtitle position for every video: share of the picture height above the normal place (#120)
  static double get subLift => Engine.prefs.getDouble('play:sublift') ?? 0;
  static set subLift(double v) => Engine.prefs.setDouble('play:sublift', v);

  // ── picking ────────────────────────────────────────────────────────────────
  static bool get canPick => !kIsWeb;

  static String _ext(String name) {
    final i = name.lastIndexOf('.');
    return i < 0 ? '' : name.substring(i + 1).toLowerCase();
  }

  static bool looksLikeVideo(String name) => videoExt.contains(_ext(name));
  static bool looksLikeSubtitle(String name) => subExt.contains(_ext(name));

  /// opens the system file picker for a video. Android: no copy, a lasting read grant.
  static Future<(PickResult, LocalVideo?)> pickVideo() async {
    try {
      final f = await FilePicker.pickFile(
        dialogTitle: t('Choose a video', 'ভিডিও বেছে নিন'),
        // Android: video/* (mkv, avi … included); iOS: any (Files app); PC: the usual video types
        type: isAndroidApp ? FileType.video : (defaultTargetPlatform == TargetPlatform.iOS ? FileType.any : FileType.custom),
        allowedExtensions: isDesktop ? videoExt : null,
        androidOptions: const FilePickerAndroidOptions(
          safOptions: AndroidSAFOptions(copyToCache: false, grant: AndroidSAFGrant.lifetime, persistGrant: true),
        ),
      );
      if (f == null) return (PickResult.cancelled, null);
      final uri = f.path ?? f.uri.toString();
      if (uri.isEmpty) return (PickResult.cancelled, null);
      // iOS "any" and odd Android providers: make sure it is a video
      if (!isAndroidApp && !looksLikeVideo(f.name)) return (PickResult.notVideo, null);
      final now = DateTime.now().millisecondsSinceEpoch;
      // the size the picker already knows (Android: the provider's number; no file reading)
      int? size;
      try {
        final n = f.lengthSync();
        if (n != null && n > 0) size = n;
      } catch (_) {}
      final v = remember(LocalVideo(uri: uri, name: f.name, size: size, addedAt: now, lastAt: now));
      return (PickResult.ok, v);
    } on PlatformException {
      // e.g. an Android TV without the system file picker
      return (PickResult.unsupported, null);
    } on MissingPluginException {
      return (PickResult.unsupported, null);
    }
  }

  /// a subtitle file (small, so the picker's cached copy is fine); null = cancelled / not a subtitle
  static Future<(PickResult, String?, String?)> pickSubtitle() async {
    try {
      final f = await FilePicker.pickFile(
        dialogTitle: t('Choose a subtitle file', 'সাবটাইটেল ফাইল বেছে নিন'),
        // Android / iOS have no MIME type for .srt / .ass: any file, checked below
        type: isDesktop ? FileType.custom : FileType.any,
        allowedExtensions: isDesktop ? subExt : null,
      );
      if (f == null) return (PickResult.cancelled, null, null);
      if (!looksLikeSubtitle(f.name)) return (PickResult.notVideo, null, null);
      final path = f.path ?? f.uri.toString();
      return (PickResult.ok, path, f.name);
    } on PlatformException {
      return (PickResult.unsupported, null, null);
    } on MissingPluginException {
      return (PickResult.unsupported, null, null);
    }
  }

  /// "Open with Janala" from a file manager / gallery / WhatsApp (Android)
  static const _ch = MethodChannel('net.janala.next/update');
  static Future<void> checkIncoming() async {
    if (!isAndroidApp) return;
    try {
      final m = await _ch.invokeMethod<Map<Object?, Object?>>('pendingVideo');
      final uri = m?['uri'] as String?;
      if (uri == null || uri.isEmpty) return;
      final name = (m?['name'] as String?)?.trim();
      final size = (m?['size'] as num?)?.toInt();
      final now = DateTime.now().millisecondsSinceEpoch;
      incoming.value = remember(LocalVideo(uri: uri, name: (name == null || name.isEmpty) ? t('Video', 'ভিডিও') : name, size: size, addedAt: now, lastAt: now));
    } catch (_) {
      // older build without the channel method: nothing to do
    }
  }

  /// the player item for a local file
  static PlayItem playItem(LocalVideo v) => PlayItem(
        title: _niceName(v.name),
        file: MediaFile(url: v.uri, name: v.name, size: v.size, subs: [if (v.subUri != null) Sub(v.subUri!, v.subName ?? t('My subtitle', 'আমার সাবটাইটেল'))]),
        titleKey: v.key,
        onStart: () => remember(v),
      );

  /// "The.Movie.2017.1080p.mkv" → "The Movie 2017 1080p"
  static String _niceName(String file) {
    var s = file;
    final i = s.lastIndexOf('.');
    if (i > 0 && looksLikeVideo(s)) s = s.substring(0, i);
    return s.replaceAll(RegExp(r'[._]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String sizeLabel(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    const gb = 1024 * 1024 * 1024, mb = 1024 * 1024;
    return bytes >= gb ? '${(bytes / gb).toStringAsFixed(1)} GB' : '${(bytes / mb).round()} MB';
  }
}
