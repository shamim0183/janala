/// Live presence ("এখন অনলাইনে কারা ও কী চালাচ্ছে") — lightweight RAM-only pings to /v1/live.
///
/// বাংলা নোট: Settings → "নাম-পরিচয়হীন পরিসংখ্যান" চালু থাকলে অ্যাপ খোলা, মুভি/সিরিজ/লাইভ টিভি
/// প্লে শুরু বা বদল হলে এবং প্রতি ৩ মিনিটে (সার্ভারের নির্দেশ অনুযায়ী) ১ বার ছোট পিং পাঠায়।
/// অ্যাপ ব্যাকগ্রাউন্ডে গেলে বা সেটিংস বন্ধ করলে সাথে সাথে { state: 'off' } পাঠিয়ে থেমে যায়।
///
/// বদলাতে চাইলে নিচের ধ্রুবকগুলো বদলান:
/// - _defaultNextSec: সার্ভার আলাদা সময় না দিলে কত সেকেন্ড পরপর পিং যাবে (ডিফল্ট ১৮০ সে.)
/// - _flipDebounceMs: চ্যানেল দ্রুত পাল্টালে কত মিলিসেকেন্ড অপেক্ষা করে শেষ চ্যানেল পাঠাবে
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/whats_new.dart';
import 'engine.dart';
import 'hello.dart';

const _defaultNextSec = 180;
const _minNextSec = 120;
const _maxNextSec = 600;
const _flipDebounceMs = 2500;
const _clearDebounceMs = 1500;

class LivePresence {
  static bool _started = false;
  static bool _backgrounded = false;
  static int _nextSec = _defaultNextSec;
  static DateTime _lastPingAt = DateTime.fromMillisecondsSinceEpoch(0);
  static String _lastSentKey = '';
  static String _kind = 'browse';
  static String _title = '';
  static String _sub = '';
  static String? _cachedDev;
  static String? _cachedModel;
  static Timer? _hbTimer;
  static Timer? _sendTimer;
  static Timer? _clearTimer;

  /// Strip URLs or credential-like query tokens so personal M3U links never leave the device.
  static String cleanText(String? raw, int maxLen) {
    final s = (raw ?? '')
        .replaceAll(RegExp(r'[\u0000-\u001f\u007f]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (s.isEmpty) return '';
    if (RegExp(r'\b(?:https?|ftp|rtsp|rtmp)://', caseSensitive: false).hasMatch(s)) return '';
    if (RegExp(r'(?:token|pass|password|username|auth|secret|key)\s*=', caseSensitive: false).hasMatch(s)) return '';
    return s.length <= maxLen ? s : s.substring(0, maxLen);
  }

  /// Format "S01E02" for series episodes (empty for movies).
  static String episodeSub(int? season, int? episode) {
    if (season == null && episode == null) return '';
    final s = season != null ? 'S${season.toString().padLeft(2, '0')}' : '';
    final e = episode != null ? 'E${episode.toString().padLeft(2, '0')}' : '';
    return '$s$e';
  }

  static String _platformTag() {
    if (kIsWeb) return 'web';
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) return 'next-win';
    if (Platform.isIOS) return 'next-ios';
    return Engine.tv ? 'next-tv' : 'next';
  }

  static String _actKey() => '$_kind|$_title|$_sub';

  static Future<String> _devId(SharedPreferences prefs) async {
    if (_cachedDev != null && _cachedDev!.isNotEmpty) return _cachedDev!;
    var dev = prefs.getString('dev-id');
    if (dev == null || dev.isEmpty) {
      final r = Random.secure();
      dev = List.generate(12, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await prefs.setString('dev-id', dev);
    }
    _cachedDev = dev;
    return dev;
  }

  static Future<bool> _statsAllowed(SharedPreferences prefs) async {
    final day = DateTime.now().toUtc().add(const Duration(hours: 6)).toIso8601String().substring(0, 10);
    var from = prefs.getString('stats-from');
    if (from == null) {
      await prefs.setString('stats-from', day);
      from = day;
    }
    final choice = prefs.getBool('share-stats');
    return Hello.statsOn(choice, from, day);
  }

  static void _scheduleHeartbeat() {
    _hbTimer?.cancel();
    if (!_started) return;
    _hbTimer = Timer(Duration(seconds: _nextSec), () {
      if (!_started) return;
      if (!_backgrounded) {
        unawaited(_flush(force: true));
      }
      _scheduleHeartbeat();
    });
  }

  static Future<void> _flush({bool force = false}) async {
    try {
      if (_backgrounded) return;
      final prefs = await SharedPreferences.getInstance();
      if (!await _statsAllowed(prefs)) return;
      final dev = await _devId(prefs);
      final k = _actKey();
      final now = DateTime.now();
      if (!force && k == _lastSentKey && now.difference(_lastPingAt).inSeconds < (_nextSec * 0.8)) {
        return;
      }
      _lastSentKey = k;
      _lastPingAt = now;
      _cachedModel ??= await Hello.deviceModel();
      final res = await http
          .post(
            dirUri('/v1/live'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'dev': dev,
              'plat': _platformTag(),
              'model': _cachedModel ?? '',
              'ver': kVersion,
              'kind': _kind,
              'title': _kind == 'browse' ? '' : _title,
              'sub': _kind == 'browse' ? '' : _sub,
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map && decoded['nextSec'] is num) {
          final n = (decoded['nextSec'] as num).round().clamp(_minNextSec, _maxNextSec);
          if (n != _nextSec) {
            _nextSec = n;
            if (_started) _scheduleHeartbeat();
          }
        }
      }
    } catch (_) {
      // best-effort: offline or server down never interrupts playback
    }
  }

  static Future<void> _sendOff() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final dev = _cachedDev ?? prefs.getString('dev-id');
      if (dev == null || dev.isEmpty) return;
      _lastSentKey = '';
      await http
          .post(
            dirUri('/v1/live'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'dev': dev, 'state': 'off'}),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // ignore network failure on background/toggle
    }
  }

  /// Start lightweight live-presence heartbeats once after app boot.
  static void start() {
    if (_started) return;
    _started = true;
    Timer(const Duration(seconds: 10), () {
      if (!_backgrounded) unawaited(_flush(force: false));
      _scheduleHeartbeat();
    });
  }

  /// Report current activity: 'movie', 'series', 'live', or 'browse'.
  static void setActivity({required String kind, String title = '', String sub = ''}) {
    _clearTimer?.cancel();
    _clearTimer = null;
    final normKind = (kind == 'movie' || kind == 'series' || kind == 'live') ? kind : 'browse';
    final cleanTitle = normKind == 'browse' ? '' : cleanText(title, 90);
    final cleanSub = normKind == 'browse' ? '' : cleanText(sub, 40);
    final prev = _actKey();
    _kind = normKind;
    _title = cleanTitle;
    _sub = cleanSub;
    final next = _actKey();
    if (next == prev && _lastSentKey == next) return;

    _sendTimer?.cancel();
    _sendTimer = null;
    final gapMs = DateTime.now().difference(_lastPingAt).inMilliseconds;
    if (gapMs < _flipDebounceMs) {
      _sendTimer = Timer(const Duration(milliseconds: _flipDebounceMs), () {
        _sendTimer = null;
        unawaited(_flush(force: true));
      });
    } else {
      unawaited(_flush(force: true));
    }
  }

  /// Return to 'browse' after leaving a player (short debounce avoids flickering between episodes).
  static void clearActivity() {
    _clearTimer?.cancel();
    _clearTimer = Timer(const Duration(milliseconds: _clearDebounceMs), () {
      _clearTimer = null;
      setActivity(kind: 'browse');
    });
  }

  /// Pause pings & clear server RAM entry when app goes to background; resume on foreground.
  static void setBackgrounded(bool bg) {
    if (_backgrounded == bg) return;
    _backgrounded = bg;
    if (bg) {
      _sendTimer?.cancel();
      _sendTimer = null;
      unawaited(_sendOff());
    } else if (_started) {
      unawaited(_flush(force: true));
    }
  }

  /// Called immediately when the user toggles Settings → Anonymous statistics.
  static void onShareStatsChanged(bool enabled) {
    if (!enabled) {
      _sendTimer?.cancel();
      _sendTimer = null;
      unawaited(_sendOff());
      return;
    }
    if (!_backgrounded) unawaited(_flush(force: true));
  }
}
