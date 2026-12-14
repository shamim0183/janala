/// Zero-login QR cross-device sync & voluntary Supporter client for Janala Next.
/// Talks to `janala-directory` (`/v1/sync`, `/v1/supporter/redeem`, `/v1/supporters`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../ui/app.dart';
import '../ui/whats_new.dart' show kVersion;
import 'engine.dart';

class SyncDeviceInfo {
  final String id, name, plat;
  final int at;
  const SyncDeviceInfo({required this.id, required this.name, required this.plat, required this.at});

  factory SyncDeviceInfo.fromJson(Map<String, dynamic> j) => SyncDeviceInfo(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? 'Device'}',
        plat: '${j['plat'] ?? 'app'}',
        at: (j['at'] as num?)?.toInt() ?? 0,
      );
}

class SupportPublicInfo {
  final String bkash, nagad, bmac, telegram, noteEn, noteBn;
  final bool hasQr;
  final bool hasBankQr;
  final bool popupEnabled;
  final int popupVersion;
  final String popupTitleEn, popupTitleBn, popupBodyEn, popupBodyBn;
  final List<(String, int)> supporters;
  const SupportPublicInfo({
    this.bkash = '',
    this.nagad = '',
    this.bmac = '',
    this.telegram = '',
    this.noteEn = '',
    this.noteBn = '',
    this.hasQr = false,
    this.hasBankQr = false,
    this.popupEnabled = false,
    this.popupVersion = 1,
    this.popupTitleEn = '',
    this.popupTitleBn = '',
    this.popupBodyEn = '',
    this.popupBodyBn = '',
    this.supporters = const [],
  });
}

class SafetyNotice {
  final String id, severity, title, body, titleBn, bodyBn, actionLabel, actionUrl;
  final bool dismissible;
  const SafetyNotice({
    required this.id,
    required this.severity,
    required this.title,
    required this.body,
    this.titleBn = '',
    this.bodyBn = '',
    this.actionLabel = '',
    this.actionUrl = '',
    this.dismissible = true,
  });

  factory SafetyNotice.fromJson(Map<String, dynamic> j) => SafetyNotice(
        id: '${j['id'] ?? ''}',
        severity: '${j['severity'] ?? 'info'}',
        title: '${j['title'] ?? ''}',
        body: '${j['body'] ?? ''}',
        titleBn: '${j['titleBn'] ?? ''}',
        bodyBn: '${j['bodyBn'] ?? ''}',
        actionLabel: '${j['actionLabel'] ?? ''}',
        actionUrl: '${j['actionUrl'] ?? ''}',
        dismissible: j['dismissible'] != false,
      );
}

class SafetyFlags {
  final bool pauseUpdates;
  final bool pauseNormalUpdates;
  final bool pauseNextUpdates;
  final bool disableWatchParty;
  final bool disableLiveTv;
  final bool disableWifiHub;
  final bool disableSupporterFlow;
  final bool disableTelemetry;

  const SafetyFlags({
    this.pauseUpdates = false,
    this.pauseNormalUpdates = false,
    this.pauseNextUpdates = false,
    this.disableWatchParty = false,
    this.disableLiveTv = false,
    this.disableWifiHub = false,
    this.disableSupporterFlow = false,
    this.disableTelemetry = false,
  });

  factory SafetyFlags.fromJson(Map<String, dynamic> j) => SafetyFlags(
        pauseUpdates: j['pauseUpdates'] == true,
        pauseNormalUpdates: j['pauseNormalUpdates'] == true,
        pauseNextUpdates: j['pauseNextUpdates'] == true,
        disableWatchParty: j['disableWatchParty'] == true,
        disableLiveTv: j['disableLiveTv'] == true,
        disableWifiHub: j['disableWifiHub'] == true,
        disableSupporterFlow: j['disableSupporterFlow'] == true,
        disableTelemetry: j['disableTelemetry'] == true,
      );
}

class SyncEngine {
  static const _ch = MethodChannel('net.janala.next/update');
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';

  static final paired = ValueNotifier<bool>(false);
  static final syncing = ValueNotifier<bool>(false);
  static final supporter = ValueNotifier<bool>(false);
  static final supporterUntil = ValueNotifier<int>(0);
  static final pendingRequest = ValueNotifier<bool>(false);
  static final supporterName = ValueNotifier<String>('');
  static final devices = ValueNotifier<List<SyncDeviceInfo>>([]);
  static final lastSyncAt = ValueNotifier<int>(0);
  static final supportInfo = ValueNotifier<SupportPublicInfo?>(null);
  static final supportDecision = ValueNotifier<(int, String, int, String)?>(null);
  static final feedbackReply = ValueNotifier<(int, String, String, int, String)?>(null);
  static final deviceBanned = ValueNotifier<String?>(null);
  static final safetyNotice = ValueNotifier<SafetyNotice?>(null);
  static final safetyFlags = ValueNotifier<SafetyFlags>(const SafetyFlags());
  static final pairPin = ValueNotifier<String>('');
  static final pairPinExpiresAt = ValueNotifier<int>(0);
  static final pairNotice = ValueNotifier<(bool, String)?>(null);

  static Timer? _pushTimer;
  static Timer? _pollTimer;
  static bool _inFlight = false;
  static bool _deepLinkBusy = false;
  static String _cachedDeviceName = '';

  static bool get isSupporterActive {
    if (!supporter.value) return false;
    final u = supporterUntil.value;
    return u == 0 || u > DateTime.now().millisecondsSinceEpoch;
  }

  /// Remaining supporter days (null = Lifetime, 0 = not active).
  static int? get supporterDaysLeft {
    if (!isSupporterActive) return 0;
    final u = supporterUntil.value;
    if (u == 0) return null;
    final diff = u - DateTime.now().millisecondsSinceEpoch;
    return max(1, (diff / 86400000).ceil());
  }

  static String? get syncKey => Engine.prefs.getString('sync:key');
  static String get deviceId {
    var dev = Engine.prefs.getString('dev-id');
    if (dev == null || dev.isEmpty) {
      final r = Random.secure();
      dev = List.generate(12, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      Engine.prefs.setString('dev-id', dev);
    }
    return dev.length > 16 ? dev.substring(0, 16) : dev;
  }

  /// QR payload: `janala://pair?k=<key>` (40 bytes — crisp Version 3 QR, scannable from across a room on TV)
  static String qrPayloadFor(String key) => 'janala://pair?k=$key';

  /// Readable backup code (`JNL-XXXX-XXXX-XXXX-XXXX-XXXX-XXXX`)
  static String formatCode(String key) {
    final clean = key.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final parts = <String>[];
    for (var i = 0; i < clean.length; i += 4) {
      parts.add(clean.substring(i, min(i + 4, clean.length)));
    }
    return 'JNL-${parts.join('-')}';
  }

  /// Accepts raw key, `JNL-XXXX-...`, or `janala://pair?k=...` / `https://.../pair#...`
  static String? parseInputKey(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return null;
    if (s.contains('://')) {
      final u = Uri.tryParse(s);
      if (u != null) {
        final q = u.queryParameters['k'] ?? u.queryParameters['key'];
        if (q != null && q.isNotEmpty) {
          s = q;
        } else if (u.fragment.isNotEmpty) {
          s = u.fragment.replaceFirst(RegExp(r'^k='), '');
        }
      }
    }
    s = s.replaceFirst(RegExp(r'^JNL-', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'[\s-]+'), '');
    if (s.length < 12 || s.length > 128 || !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(s)) return null;
    return s;
  }

  static String _generateKey() {
    final r = Random.secure();
    return List.generate(24, (_) => _alphabet[r.nextInt(_alphabet.length)]).join();
  }

  static Future<String> _deviceName() async {
    if (_cachedDeviceName.isNotEmpty) return _cachedDeviceName;
    if (kIsWeb) return _cachedDeviceName = 'Web Browser';
    if (Platform.isWindows) return _cachedDeviceName = 'Windows PC';
    if (Platform.isMacOS) return _cachedDeviceName = 'Mac';
    if (Platform.isLinux) return _cachedDeviceName = 'Linux PC';
    try {
      final m = await _ch.invokeMethod<String>('model') ?? '';
      if (m.isNotEmpty) return _cachedDeviceName = m;
    } catch (_) {}
    return _cachedDeviceName = AppState.tv ? 'Android TV' : 'Android Device';
  }

  static String _platTag() {
    if (kIsWeb) return 'web';
    if (Platform.isWindows) return 'win';
    if (Platform.isMacOS || Platform.isLinux) return 'pc';
    return AppState.tv ? 'tv' : 'android';
  }

  /// Called once after `Engine.init()` & `AppState.load()`.
  static void init() {
    paired.value = (syncKey ?? '').isNotEmpty;
    final storedSup = Engine.prefs.getBool('sync:supporter') ?? false;
    final storedUntil = Engine.prefs.getInt('sync:supporter-until') ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    final active = storedSup && (storedUntil == 0 || storedUntil > now);
    supporter.value = active;
    supporterUntil.value = active ? storedUntil : 0;
    if (storedSup && !active) {
      Engine.prefs.setBool('sync:supporter', false);
      Engine.prefs.setInt('sync:supporter-until', 0);
      AppTheme.load();
    }
    pendingRequest.value = Engine.prefs.getBool('sync:pending-req') ?? false;
    final cachedBan = Engine.prefs.getString('sync:dev-banned');
    if (cachedBan != null && cachedBan.isNotEmpty) deviceBanned.value = cachedBan;
    unawaited(checkDeviceBan());
    supporterName.value = Engine.prefs.getString('sync:supporter-name') ?? '';
    lastSyncAt.value = Engine.prefs.getInt('sync:at') ?? 0;
    _loadCachedDevices();

    Progress.onChanged = pushSoon;
    MyLists.onChanged = pushSoon;
    AppTheme.onChanged = pushSoon;

    if (paired.value) {
      unawaited(pull());
    }
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (paired.value) unawaited(pull());
    });
    // Check if Android launched Janala Next via a `janala://pair?k=...` QR deep link
    if (isAndroidApp) {
      unawaited(checkDeepLink());
    }
  }

  static void _loadCachedDevices() {
    try {
      final raw = Engine.prefs.getString('sync:devs');
      if (raw == null) return;
      final list = jsonDecode(raw);
      if (list is List) {
        devices.value = list.whereType<Map>().map((m) => SyncDeviceInfo.fromJson(Map<String, dynamic>.from(m))).toList();
      }
    } catch (_) {}
  }

  static Future<void> checkDeepLink() async {
    if (!isAndroidApp || _deepLinkBusy) return;
    _deepLinkBusy = true;
    try {
      final raw = await _ch.invokeMethod<String>('pairKey');
      if (raw != null && raw.isNotEmpty) {
        final res = await pairWithInputResult(raw);
        pairNotice.value = res;
      }
    } catch (_) {} finally {
      _deepLinkBusy = false;
    }
  }

  /// Ensures this device has a sync key (creates a new room if unpaired) and pushes initial state.
  static Future<String> ensureRoom() async {
    var k = syncKey;
    if (k == null || k.isEmpty) {
      k = _generateKey();
      await Engine.prefs.setString('sync:key', k);
      paired.value = true;
      await pushNow();
    }
    return k;
  }

  /// Requests (or refreshes) a short-lived 4-digit pairing PIN (e.g. `4829`) for this sync room.
  static Future<String?> createPairPin({bool refresh = false}) async {
    final k = await ensureRoom();
    try {
      final path = refresh ? '/v1/sync/pin?new=1' : '/v1/sync/pin';
      final res = await http
          .post(dirUri(path), headers: {'Authorization': 'Bearer $k'})
          .timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        final pin = '${body['pin'] ?? ''}';
        final exp = (body['expiresAt'] as num?)?.toInt() ?? 0;
        if (pin.length == 4) {
          pairPin.value = pin;
          pairPinExpiresAt.value = exp;
          return pin;
        }
      }
    } catch (_) {}
    return null;
  }

  /// Pairs this device with a 4-digit code, scanned QR payload, or backup key, and merges state.
  static Future<(bool, String)> pairWithInputResult(String rawInput) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return (false, t('Enter the 4-digit Pair Code or scan a QR code', '৪ ডিজিটের পেয়ার কোড দিন বা QR স্ক্যান করুন'));
    }

    String? k;
    final digits = trimmed.replaceAll(RegExp(r'\s+'), '');
    if (RegExp(r'^\d{4}$').hasMatch(digits)) {
      try {
        final res = await http
            .post(
              dirUri('/v1/sync/pin/claim'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'pin': digits}),
            )
            .timeout(const Duration(seconds: 10));
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        if (res.statusCode == 200 && body['ok'] == true) {
          k = '${body['key'] ?? ''}';
        } else {
          return (false, '${body['error'] ?? t('4-digit code is invalid or expired', '৪ ডিজিটের কোডটি ভুল বা মেয়াদ শেষ')}');
        }
      } catch (_) {
        return (false, t('Could not reach sync server — check internet', 'সিংক সার্ভারে সংযোগ হয়নি — ইন্টারনেট চেক করুন'));
      }
    } else {
      k = parseInputKey(trimmed);
    }

    if (k == null || k.isEmpty) {
      return (false, t('Invalid 4-digit code or QR payload', 'সঠিক ৪ ডিজিটের কোড বা QR নয়'));
    }

    final prevKey = syncKey;
    final prevAt = Engine.prefs.getInt('sync:at') ?? 0;

    await Engine.prefs.setString('sync:key', k);
    await Engine.prefs.setInt('sync:at', 0);
    paired.value = true;

    final ok = await pushNow();
    if (!ok) {
      if (prevKey != null && prevKey.isNotEmpty) {
        await Engine.prefs.setString('sync:key', prevKey);
        await Engine.prefs.setInt('sync:at', prevAt);
        paired.value = true;
      } else {
        await Engine.prefs.remove('sync:key');
        await Engine.prefs.remove('sync:at');
        paired.value = false;
      }
      return (false, t('Sync failed — check internet or server status', 'সিংক হয়নি — ইন্টারনেট বা সার্ভার চেক করুন'));
    }

    pairPin.value = '';
    pairPinExpiresAt.value = 0;
    final devCount = devices.value.length;
    final msg = devCount > 1
        ? t('Devices linked & synced! ($devCount devices · Watchlist updated) ✓', 'ডিভাইস লিংক ও সিংক সম্পন্ন! (${bnNum(devCount)}টি ডিভাইস · Watchlist আপডেট হয়েছে) ✓')
        : t('Linked & synced with cloud! Watchlist & Continue Watching saved ✓', 'ক্লাউডের সাথে লিংক ও সিংক সম্পন্ন! Watchlist ও Continue Watching সেভ হয়েছে ✓');
    return (true, msg);
  }

  /// Backwards-compatible bool helper used by unit tests.
  static Future<bool> pairWithInput(String rawInput) async => (await pairWithInputResult(rawInput)).$1;

  /// Disconnects this device from the sync room while preserving all local watch history.
  static Future<void> unlink() async {
    _pushTimer?.cancel();
    await Engine.prefs.remove('sync:key');
    await Engine.prefs.remove('sync:at');
    await Engine.prefs.remove('sync:devs');
    paired.value = false;
    devices.value = [];
    pairPin.value = '';
    pairPinExpiresAt.value = 0;
    lastSyncAt.value = 0;
  }

  static void pushSoon() {
    if (!paired.value) return;
    _pushTimer?.cancel();
    _pushTimer = Timer(const Duration(seconds: 2), () => unawaited(pushNow()));
  }

  static Future<bool> pull({bool force = false}) async {
    final key = syncKey;
    if (key == null || key.isEmpty || _inFlight) return false;
    _inFlight = true;
    syncing.value = true;
    try {
      final since = force ? 0 : (Engine.prefs.getInt('sync:at') ?? 0);
      final res = await http
          .get(dirUri('/v1/sync?since=$since'), headers: {'Authorization': 'Bearer $key'})
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return false;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      _applySupporterFromResponse(body);
      if (body['exists'] == false) {
        // Room doesn't exist on server yet — seed it with this device's data.
        _inFlight = false;
        return await pushNow();
      }
      if (body['unchanged'] == true) {
        return true;
      }
      final data = body['data'];
      if (data is Map) {
        _applyRemoteData(Map<String, dynamic>.from(data));
      }
      final at = (body['updatedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
      await Engine.prefs.setInt('sync:at', at);
      lastSyncAt.value = at;
      return true;
    } catch (_) {
      return false;
    } finally {
      _inFlight = false;
      syncing.value = false;
    }
  }

  static Future<bool> pushNow() async {
    _pushTimer?.cancel();
    final key = syncKey;
    if (key == null || key.isEmpty || _inFlight) return false;
    _inFlight = true;
    syncing.value = true;
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final payload = {
        'v': 1,
        'theme': {'v': AppTheme.savedId, 'u': AppTheme.updatedAt},
        'continue': Progress.exportContinue(),
        'later': MyLists.exportList('later'),
        'fav': MyLists.exportList('fav'),
        'prog': Progress.exportProg(),
        'ep': Progress.exportEp(),
        'devs': [
          {'id': deviceId, 'name': await _deviceName(), 'plat': _platTag(), 'at': now},
        ],
      };
      final res = await http
          .post(
            dirUri('/v1/sync'),
            headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'},
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return false;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      _applySupporterFromResponse(body);
      final data = body['data'];
      if (data is Map) {
        _applyRemoteData(Map<String, dynamic>.from(data));
      }
      final at = (body['updatedAt'] as num?)?.toInt() ?? now;
      await Engine.prefs.setInt('sync:at', at);
      lastSyncAt.value = at;
      return true;
    } catch (_) {
      return false;
    } finally {
      _inFlight = false;
      syncing.value = false;
    }
  }

  static void _applySupporterFromResponse(Map<String, dynamic> body) {
    final isSup = body['supporter'] == true;
    final until = (body['supporterUntil'] as num?)?.toInt() ?? 0;
    final pend = body['pendingRequest'] == true;
    final changed = isSup != supporter.value || until != supporterUntil.value;
    if (changed) {
      supporter.value = isSup;
      supporterUntil.value = isSup ? until : 0;
      Engine.prefs.setBool('sync:supporter', isSup);
      Engine.prefs.setInt('sync:supporter-until', isSup ? until : 0);
      AppTheme.load();
    }
    if (pend != pendingRequest.value) {
      pendingRequest.value = pend;
      Engine.prefs.setBool('sync:pending-req', pend);
    }
    final name = '${body['supporterName'] ?? ''}';
    if (name.isNotEmpty && name != supporterName.value) {
      supporterName.value = name;
      Engine.prefs.setString('sync:supporter-name', name);
    }
    final dec = body['lastDecision'];
    if (dec is Map) {
      final id = (dec['id'] as num?)?.toInt() ?? 0;
      final status = '${dec['status'] ?? ''}';
      final amount = (dec['amount'] as num?)?.toInt() ?? 0;
      final decName = '${dec['name'] ?? ''}'.trim();
      final seen = Engine.prefs.getInt('sync:dec-seen') ?? 0;
      if (id > seen && (status == 'approved' || status == 'rejected')) {
        supportDecision.value = (id, status, amount, decName.isNotEmpty ? decName : supporterName.value);
      }
    }
  }

  static void dismissSupportDecision() {
    final cur = supportDecision.value;
    if (cur != null) Engine.prefs.setInt('sync:dec-seen', cur.$1);
    supportDecision.value = null;
  }

  static void _applyRemoteData(Map<String, dynamic> data) {
    Progress.applyRemote(data);
    MyLists.applyRemote('later', data['later']);
    MyLists.applyRemote('fav', data['fav']);

    final theme = data['theme'];
    if (theme is Map) {
      final rv = '${theme['v'] ?? ''}';
      final ru = (theme['u'] as num?)?.toInt() ?? 0;
      if (rv.isNotEmpty && ru > AppTheme.updatedAt) {
        AppTheme.setTheme(rv, atMs: ru, notifySync: false);
      }
    }

    final devs = data['devs'];
    if (devs is List) {
      final parsed = devs.whereType<Map>().map((m) => SyncDeviceInfo.fromJson(Map<String, dynamic>.from(m))).toList();
      devices.value = parsed;
      Engine.prefs.setString('sync:devs', jsonEncode(devs));
    }
  }

  static String get supportQrUrl => dirUri('/v1/supporters/qr').toString();
  static String get supportBankQrUrl => dirUri('/v1/supporters/bank-qr').toString();

  static Future<SupportPublicInfo> fetchSupportInfo({bool force = false}) async {
    if (!force && supportInfo.value != null) return supportInfo.value!;
    try {
      final res = await http.get(dirUri('/v1/supporters')).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final j = jsonDecode(res.body) as Map<String, dynamic>;
        final c = (j['config'] is Map ? j['config'] as Map : const {});
        final list = (j['supporters'] is List ? j['supporters'] as List : const [])
            .whereType<Map>()
            .map((m) => ('${m['name'] ?? ''}', (m['since'] as num?)?.toInt() ?? 0))
            .where((x) => x.$1.isNotEmpty)
            .toList();
        final info = SupportPublicInfo(
          bkash: '${c['bkash'] ?? ''}',
          nagad: '${c['nagad'] ?? ''}',
          bmac: '${c['bmac'] ?? ''}',
          telegram: '${c['telegram'] ?? ''}',
          noteEn: '${c['noteEn'] ?? ''}',
          noteBn: '${c['noteBn'] ?? ''}',
          hasQr: c['hasQr'] == true,
          hasBankQr: c['hasBankQr'] == true,
          popupEnabled: c['popupEnabled'] == true,
          popupVersion: (c['popupVersion'] as num?)?.toInt() ?? 1,
          popupTitleEn: '${c['popupTitleEn'] ?? ''}',
          popupTitleBn: '${c['popupTitleBn'] ?? ''}',
          popupBodyEn: '${c['popupBodyEn'] ?? ''}',
          popupBodyBn: '${c['popupBodyBn'] ?? ''}',
          supporters: list,
        );
        supportInfo.value = info;
        return info;
      }
    } catch (_) {}
    return supportInfo.value ?? const SupportPublicInfo();
  }

  static String _safetyPlatform() {
    if (AppState.tv) return 'tv';
    if (kIsWeb) return 'web';
    if (Platform.isAndroid) return 'android';
    if (Platform.isWindows) return 'windows';
    if (Platform.isIOS) return 'ios';
    return Platform.operatingSystem;
  }

  static void dismissSafetyNotice(String id) {
    if (id.isNotEmpty) Engine.prefs.setString('sync:sn-dismissed', id);
    safetyNotice.value = null;
  }

  static Future<bool> checkDeviceBan() async {
    try {
      // Load cached safety flags once before network returns
      final cachedSf = Engine.prefs.getString('sync:safety-flags');
      if (cachedSf != null && cachedSf.isNotEmpty) {
        try {
          final m = jsonDecode(cachedSf);
          if (m is Map<String, dynamic>) safetyFlags.value = SafetyFlags.fromJson(m);
        } catch (_) {}
      }
      final plat = _safetyPlatform();
      final res = await http
          .get(dirUri('/v1/device-status?dev=${Uri.encodeComponent(deviceId)}&app=next&platform=${Uri.encodeComponent(plat)}&ver=${Uri.encodeComponent(kVersion)}'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return deviceBanned.value != null;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final sfObj = j['safety'];
      if (sfObj is Map<String, dynamic>) {
        final rawFlags = sfObj['flags'];
        if (rawFlags is Map<String, dynamic>) {
          safetyFlags.value = SafetyFlags.fromJson(rawFlags);
          Engine.prefs.setString('sync:safety-flags', jsonEncode(rawFlags));
        }
        final rawNotice = sfObj['notice'];
        if (rawNotice is Map<String, dynamic>) {
          final n = SafetyNotice.fromJson(rawNotice);
          if (n.id.isNotEmpty && Engine.prefs.getString('sync:sn-dismissed') != n.id) {
            safetyNotice.value = n;
          } else {
            safetyNotice.value = null;
          }
        } else {
          safetyNotice.value = null;
        }
      }
      final fr = j['feedbackReply'];
      if (fr is Map) {
        final id = (fr['id'] as num?)?.toInt() ?? 0;
        final orig = '${fr['originalMessage'] ?? ''}';
        final rep = '${fr['reply'] ?? ''}'.trim();
        final at = (fr['repliedAt'] as num?)?.toInt() ?? 0;
        final uName = '${fr['userName'] ?? ''}'.trim();
        final seenKey = '$id:$at';
        if (id > 0 && rep.isNotEmpty && Engine.prefs.getString('sync:fb-reply-seen') != seenKey) {
          feedbackReply.value = (id, orig, rep, at, uName);
        }
      }
      if (j['banned'] == true) {
        final reason = '${j['reason'] ?? 'banned'}';
        await Engine.prefs.setString('sync:dev-banned', reason);
        deviceBanned.value = reason;
        return true;
      }
      await Engine.prefs.remove('sync:dev-banned');
      deviceBanned.value = null;
      return false;
    } catch (_) {
      return deviceBanned.value != null;
    }
  }

  static void dismissFeedbackReply() {
    final fr = feedbackReply.value;
    if (fr != null) {
      Engine.prefs.setString('sync:fb-reply-seen', '${fr.$1}:${fr.$4}');
      http
          .post(
            dirUri('/v1/feedback/reply-seen'),
            headers: const {'content-type': 'application/json'},
            body: jsonEncode({'id': fr.$1, 'dev': deviceId}),
          )
          .timeout(const Duration(seconds: 8))
          .catchError((_) => http.Response('', 500));
    }
    feedbackReply.value = null;
  }

  static String get savedUserName {
    final s = (Engine.prefs.getString('sync:user-name') ?? supporterName.value).trim();
    return s;
  }

  static Future<(bool, String)> submitUserFeedback({
    required String mood,
    required String name,
    required String message,
  }) async {
    final cleanName = name.trim();
    final msg = message.trim();
    if (cleanName.length < 2) {
      return (false, t('Please enter your name first', 'অনুগ্রহ করে আপনার নাম লিখুন'));
    }
    if (msg.length < 2) {
      return (false, t('Please write a short message first', 'আপনার মতামত বা আইডিয়া একটু লিখে দিন'));
    }
    await Engine.prefs.setString('sync:user-name', cleanName);
    try {
      final devModel = await _deviceName();
      final res = await http
          .post(
            dirUri('/v1/feedback'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'mood': mood,
              'name': cleanName,
              'message': msg,
              'platform': AppState.tv ? 'next-tv' : (isDesktop ? 'next-pc' : 'next-mobile'),
              'dev': deviceId,
              'deviceModel': devModel,
            }),
          )
          .timeout(const Duration(seconds: 10));
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && j['ok'] == true) {
        return (true, t('Feedback sent, thank you so much! ❤️', 'আপনার মতামত পৌঁছে গেছে, অসংখ্য ধন্যবাদ! ❤️'));
      }
      return (false, '${j['error'] ?? t('Could not send feedback', 'পাঠানো যায়নি, পরে আবার চেষ্টা করুন')}');
    } catch (_) {
      return (false, t('Could not reach server. Try again.', 'সার্ভারে সংযোগ হয়নি। আবার চেষ্টা করুন।'));
    }
  }

  /// Official bKash TrxID: exactly 10 uppercase alphanumeric chars with both letters and digits (e.g. DLA0MAK256).
  static bool isValidBkashTrxId(String raw) {
    final s = raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    return RegExp(r'^[A-Z0-9]{10}$').hasMatch(s) && RegExp(r'[A-Z]').hasMatch(s) && RegExp(r'[0-9]').hasMatch(s);
  }

  /// Submits a 10-char bKash TrxID (or screenshot proof) so Admin can approve in 1 click and auto-unlock all paired devices.
  static Future<(bool, String)> submitSupportRequest({
    required String method,
    required String trxId,
    String amount = '',
    String wallName = '',
    String proofImg = '',
  }) async {
    final cleanTrx = trxId.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    final cleanProof = proofImg.trim();
    if (cleanTrx.isNotEmpty) {
      if (method == 'bank_qr') {
        if (!RegExp(r'^[A-Z0-9_-]{6,32}$').hasMatch(cleanTrx)) {
          return (
            false,
            t(
              'Enter a valid Bank Ref / TrxID (6–32 chars)',
              'সঠিক ব্যাংক রেফারেন্স / TrxID দিন (৬–৩২ অক্ষর)',
            ),
          );
        }
      } else if (!isValidBkashTrxId(cleanTrx)) {
        return (
          false,
          t(
            'Enter a valid 10-character bKash TrxID (e.g. DLA0MAK256)',
            'সঠিক ১০ অক্ষরের bKash TrxID দিন (যেমন: DLA0MAK256)',
          ),
        );
      }
    } else if (cleanProof.isEmpty) {
      return (
        false,
        t(
          'Enter your TrxID / Bank Ref or attach a screenshot',
          'আপনার TrxID বা ব্যাংক রেফারেন্স লিখুন',
        ),
      );
    }
    final key = await ensureRoom();
    try {
      final devModel = await _deviceName();
      final res = await http
          .post(
            dirUri('/v1/supporter/request'),
            headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'},
            body: jsonEncode({
              'method': method,
              'trxId': cleanTrx,
              'amount': amount.trim(),
              'name': wallName.trim(),
              'dev': deviceId,
              'deviceModel': devModel,
              if (cleanProof.isNotEmpty) 'proofImg': cleanProof,
            }),
          )
          .timeout(const Duration(seconds: 12));
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && j['ok'] == true) {
        pendingRequest.value = true;
        await Engine.prefs.setBool('sync:pending-req', true);
        return (
          true,
          t(
            'Submitted! Once verified, this popup hides for the month & all 5 themes unlock automatically.',
            'সাবমিট হয়েছে! অ্যাডমিন অ্যাপ্রুভ করলেই এই পুরো মাসে পপআপ বন্ধ হবে ও ৫টি থিম অটো আনলক হবে।',
          ),
        );
      }
      return (false, '${j['error'] ?? t('Could not submit request', 'রিকোয়েস্ট পাঠানো যায়নি')}');
    } catch (_) {
      return (false, t('Could not reach server. Try again.', 'সার্ভারে সংযোগ হয়নি। আবার চেষ্টা করুন।'));
    }
  }

  /// Redeems a 1-time `SUP-XXXX-XXXX` code and unlocks Supporter Badge + 5 Extra Themes on all paired devices.
  static Future<(bool, String)> redeemSupporterCode(String rawCode, {String wallName = ''}) async {
    final code = rawCode.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
    if (!RegExp(r'^SUP-[A-Z0-9]{4}-[A-Z0-9]{4}$').hasMatch(code)) {
      return (false, t('Enter a valid code like SUP-XXXX-XXXX', 'সঠিক কোড দিন (যেমন SUP-XXXX-XXXX)'));
    }
    final key = await ensureRoom();
    try {
      final res = await http
          .post(
            dirUri('/v1/supporter/redeem'),
            headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json'},
            body: jsonEncode({'code': code, 'name': wallName.trim()}),
          )
          .timeout(const Duration(seconds: 12));
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200 && j['ok'] == true) {
        final until = (j['supporterUntil'] as num?)?.toInt() ?? 0;
        supporter.value = true;
        supporterUntil.value = until;
        pendingRequest.value = false;
        await Engine.prefs.setBool('sync:supporter', true);
        await Engine.prefs.setInt('sync:supporter-until', until);
        await Engine.prefs.setBool('sync:pending-req', false);
        if (wallName.trim().isNotEmpty) {
          supporterName.value = wallName.trim();
          await Engine.prefs.setString('sync:supporter-name', wallName.trim());
        }
        AppTheme.load();
        unawaited(fetchSupportInfo(force: true));
        return (true, t('Supporter unlocked! Badge & 5 extra themes are now active.', 'সাপোর্টার আনলক হয়েছে! ব্যাজ ও ৫টি এক্সট্রা থিম এখন চালু।'));
      }
      return (false, '${j['error'] ?? t('Could not redeem code', 'কোড অ্যাক্টিভ করা যায়নি')}');
    } catch (_) {
      return (false, t('Could not reach server. Try again.', 'সার্ভারে সংযোগ হয়নি। আবার চেষ্টা করুন।'));
    }
  }

  /// Admin-controlled Support & Feedback popup: ONLY auto-shows when Admin turns popupEnabled ON (once per campaign version).
  static bool shouldShowSupportPopup({SupportPublicInfo? info}) {
    final cfg = info ?? supportInfo.value;
    if (cfg == null || !cfg.popupEnabled) return false;
    final seen = Engine.prefs.getInt('supporter:popup-ver') ?? 0;
    return cfg.popupVersion > seen;
  }

  static void markSupportPopupShown({int? version}) {
    final ver = version ?? supportInfo.value?.popupVersion ?? DateTime.now().millisecondsSinceEpoch;
    Engine.prefs.setInt('supporter:popup-ver', ver);
    Engine.prefs.setInt('supporter:popup-at', DateTime.now().millisecondsSinceEpoch);
  }

  /// Inline polite home card eligibility: >= 7 days since first open, not supporter, not dismissed in last 30 days.
  static bool shouldShowNudge() {
    if (isSupporterActive || pendingRequest.value) return false;
    final now = DateTime.now().millisecondsSinceEpoch;
    final first = Engine.prefs.getInt('first-open-at') ?? now;
    if (now - first < 7 * 86400 * 1000) return false;
    final dismissed = Engine.prefs.getInt('supporter:nudge-at') ?? 0;
    if (now - dismissed < 30 * 86400 * 1000) return false;
    return true;
  }

  static void dismissNudge() {
    Engine.prefs.setInt('supporter:nudge-at', DateTime.now().millisecondsSinceEpoch);
    Engine.changed.value++;
  }
}
