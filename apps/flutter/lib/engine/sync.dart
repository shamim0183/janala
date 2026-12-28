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

import '../features/local/data/local_videos.dart' show LocalVideos, kSubColors;
import '../features/playback/domain/lang_prefs.dart' show cleanOrder;
import '../ui/app.dart';
import '../ui/view_prefs.dart';
import 'engine.dart';
import 'backup.dart';
import 'sync_extras.dart';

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
  /// details of the newest approved / rejected payment (purpose, method, last 4 of the TrxID…): the receipt
  static final decisionReceipt = ValueNotifier<SupportReceipt?>(null);
  /// a note from the admin (e.g. "renew your Duo Pass"), shown once: (id, kind, bn, en)
  static final adminNotice = ValueNotifier<(int, String, String, String)?>(null);
  static void dismissAdminNotice() {
    final n = adminNotice.value;
    if (n != null) Engine.prefs.setInt('sync:notice-seen', n.$1);
    adminNotice.value = null;
  }
  static final feedbackReply = ValueNotifier<(int, String, String, int, String)?>(null);
  static final deviceBanned = ValueNotifier<String?>(null);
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
    AppState.lang.addListener(_onSettings);
    AppState.langPrefs.addListener(_onSettings);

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
    // about to link a second device: this one may take its layout once
    if (devices.value.length <= 1) await Engine.prefs.setInt(_copyKey, DateTime.now().millisecondsSinceEpoch);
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

    final prevSet = Engine.prefs.getString(_setKey), prevLive = Engine.prefs.getString(_liveKey), prevCopy = Engine.prefs.getInt(_copyKey);
    if (k != prevKey) {
      // another group of devices: what was chosen before joining must not beat the group's own changes
      await Engine.prefs.remove(_setKey);
      await Engine.prefs.remove(_liveKey);
      await Engine.prefs.setInt(_copyKey, DateTime.now().millisecondsSinceEpoch);
    }
    await Engine.prefs.setString('sync:key', k);
    await Engine.prefs.setInt('sync:at', 0);
    paired.value = true;

    final ok = await pushNow();
    if (!ok) {
      prevSet == null ? await Engine.prefs.remove(_setKey) : await Engine.prefs.setString(_setKey, prevSet);
      prevLive == null ? await Engine.prefs.remove(_liveKey) : await Engine.prefs.setString(_liveKey, prevLive);
      prevCopy == null ? await Engine.prefs.remove(_copyKey) : await Engine.prefs.setInt(_copyKey, prevCopy);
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
    await Engine.prefs.remove(_setKey);
    await Engine.prefs.remove(_liveKey);
    await Engine.prefs.remove(_copyKey);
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

  // ── settings + Live TV favourites (rules in sync_extras.dart) ──
  static const _setKey = 'sync:set';
  static const _liveKey = 'sync:live';
  /// when this device was linked; gone once the one-time copy (Home layout, subtitle look) is done
  static const _copyKey = 'sync:copy';
  /// bumps when a linked device changed the Live TV hearts: open screens read them again
  static final liveFavsChanged = ValueNotifier<int>(0);
  /// something here changed and has not been sent yet
  static bool _unsent = false;

  static bool get _copyOpen {
    final at = Engine.prefs.getInt(_copyKey) ?? 0;
    return at > 0 && DateTime.now().millisecondsSinceEpoch - at < kCopyWindowMs;
  }

  static List<String> get _liveFavs => Engine.prefs.getStringList('live:favs') ?? const [];

  /// servers / playlists the viewer added by hand: their star stays on this device
  static bool _ownServer(String id) => Engine.server(id)?.source == 'user';

  static Map<String, Object> _currentSet() => {
        'lang': AppState.lang.value,
        'aud': AppState.audioLangs,
        'audx': AppState.audioBlock,
        'sub': AppState.subLangs,
        'subx': AppState.subBlock,
        // until the server list is loaded, nobody knows which ones are the viewer's own
        if (Engine.servers.value.isNotEmpty) 'fsrv': AppState.favServers.where((id) => !_ownServer(id)).toList(),
        'hhide': ViewPrefs.homeHidden.value.toList(),
        'horder': ViewPrefs.homeOrder.value,
        'lhide': ViewPrefs.liveHidden.value.toList(),
        'ssize': (LocalVideos.subScale * 100).round(),
        'scol': LocalVideos.subColor,
        'slift': (LocalVideos.subLift * 100).round(),
      };

  /// note what changed here since the last sync
  static (SyncMeta, SyncMeta) _touchExtras() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final (set, a) = touchSet(_currentSet(), readSyncMeta(Engine.prefs.getString(_setKey)), now, justLinked: _copyOpen);
    final (live, b) = touchLive(_liveFavs, readSyncMeta(Engine.prefs.getString(_liveKey)), now);
    Engine.prefs.setString(_setKey, jsonEncode(set));
    Engine.prefs.setString(_liveKey, jsonEncode(live));
    if (a || b) _unsent = true;
    return (set, live);
  }

  static void _onSettings() {
    if (!paired.value || _inFlight) return;
    _touchExtras();
    if (_unsent) pushSoon();
  }

  @visibleForTesting
  static Map<String, dynamic> exportExtras() {
    final (set, live) = _touchExtras();
    return {'set': exportSet(set), 'live': exportLive(live)};
  }

  @visibleForTesting
  static void applyExtras(Map<String, dynamic> data) {
    final (set, live) = _touchExtras();
    _applySetPlan(planSet(data['set'], _currentSet(), set, copy: _copyOpen), set);
    _applyLiveItems(data['live'], live);
    // the other device has been here and the server knows settings: the one-time copy is over
    final devs = data['devs'];
    if (data['set'] is Map && devs is List && devs.length > 1) Engine.prefs.remove(_copyKey);
  }

  static void _applySetPlan(SyncMeta plan, SyncMeta set) {
    if (plan.isNotEmpty) {
      List<String>? list(String k) => (plan[k]?['v'] as List?)?.cast<String>();
      int? number(String k) => plan[k]?['v'] as int?;
      final aud = list('aud'), audx = list('audx'), sub = list('sub'), subx = list('subx'), fsrv = list('fsrv');
      if (aud != null) AppState.audioLangs = cleanOrder(aud);
      if (audx != null) AppState.audioBlock = cleanOrder(audx);
      if (sub != null) AppState.subLangs = cleanOrder(sub);
      if (subx != null) AppState.subBlock = cleanOrder(subx);
      if (fsrv != null) AppState.setFavServers([...fsrv, ...AppState.favServers.where((id) => _ownServer(id) && !fsrv.contains(id))]);
      ViewPrefs.copyLayout(home: list('hhide'), live: list('lhide'), order: list('horder'));
      final size = number('ssize'), color = number('scol'), lift = number('slift');
      if (size != null) LocalVideos.subScale = size.clamp(60, 220) / 100;
      if (color != null) LocalVideos.subColor = color.clamp(0, kSubColors.length - 1);
      if (lift != null) LocalVideos.subLift = lift.clamp(0, 70) / 100;
      final lang = plan['lang']?['v'] as String?;
      if (lang != null) AppState.setLang(lang);
      // remember what is really set now, so taking a change over never looks like a change made here
      final now = _currentSet();
      for (final k in plan.keys) {
        set[k] = {'v': now[k], 'u': plan[k]!['u']};
      }
      Engine.prefs.setString(_setKey, jsonEncode(set));
    }
  }

  static void _applyLiveItems(Object? items, SyncMeta live) {
    final l = applyLive(items, _liveFavs, live);
    if (l != null) {
      Engine.prefs.setStringList('live:favs', l.$1);
      Engine.prefs.setString(_liveKey, jsonEncode(l.$2));
      liveFavsChanged.value++;
    }
  }

  // ── backup file (#148); see backup.dart for what is left out on purpose ──
  static Map<String, dynamic> makeBackup() {
    final now = DateTime.now().millisecondsSinceEpoch;
    final prog = Progress.exportProg();
    // the synced list keeps the newest 150; older watched marks are only flags here
    for (final k in Engine.prefs.getKeys()) {
      if (k.startsWith('w:') && Engine.prefs.getBool(k) == true) prog.putIfAbsent(k.substring(2), () => {'p': 0, 'd': 1, 'u': 1, 'w': 1});
    }
    final raw = {
      'app': 'janala', 'kind': 'backup', 'v': 1, 'at': now,
      'prog': prog,
      'continue': Progress.exportContinue(),
      'later': MyLists.exportList('later'),
      'fav': MyLists.exportList('fav'),
      'ep': Progress.exportEp(),
      'live': exportLive(_touchExtras().$2),
      'set': _currentSet(),
      'more': {'speed': AppState.defaultSpeed, 'hideCam': Engine.hideCam},
    };
    return cleanBackup(raw, now)!; // the same filter on the way out: nothing unlisted can slip in
  }

  /// [file] comes from [cleanBackup]. Lists and ♥ channels in the file come back and are added to what is here; of the
  /// history the newer entry wins; settings are taken from the file.
  static void restoreBackup(Map<String, dynamic> file) {
    final b = reviveBackup(file, makeBackup(), DateTime.now().millisecondsSinceEpoch);
    Progress.applyRemote(b);
    MyLists.applyRemote('later', b['later']);
    MyLists.applyRemote('fav', b['fav']);
    final (set, live) = _touchExtras();
    final now = DateTime.now().millisecondsSinceEpoch;
    final cur = _currentSet();
    _applySetPlan({
      for (final MapEntry(key: k, value: v) in (b['set'] as Map<String, Object>).entries)
        if (cur.containsKey(k) && jsonEncode(cur[k]) != jsonEncode(v)) k: {'v': v, 'u': now},
    }, set);
    _applyLiveItems(b['live'], live);
    final more = b['more'] as Map;
    if (more['speed'] is num) AppState.defaultSpeed = (more['speed'] as num).toDouble();
    if (more['hideCam'] is bool) Engine.hideCam = more['hideCam'] as bool;
    pushSoon();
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
      if (_unsent) pushSoon();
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
      final rest = <String, dynamic>{
        'v': 1,
        'theme': {'v': AppTheme.savedId, 'u': AppTheme.updatedAt},
        'continue': Progress.exportContinue(),
        'later': MyLists.exportList('later'),
        'fav': MyLists.exportList('fav'),
        'ep': Progress.exportEp(),
        'devs': [
          {'id': deviceId, 'name': await _deviceName(), 'plat': _platTag(), 'at': now},
        ],
        ...exportExtras(),
      };
      _unsent = false;
      // the server takes at most 32 KB and 150 entries: the newest ones go
      final payload = {...rest, 'prog': newestProg(Progress.exportProg(), 150, 31000 - jsonEncode(rest).length)};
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
      if (_unsent) pushSoon();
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
    final note = body['notice'];
    if (note is Map) {
      final nid = (note['id'] as num?)?.toInt() ?? 0;
      if (nid > (Engine.prefs.getInt('sync:notice-seen') ?? 0)) {
        adminNotice.value = (nid, '${note['kind'] ?? 'renew'}', '${note['bn'] ?? ''}', '${note['en'] ?? ''}');
      }
    }
    final dec = body['lastDecision'];
    if (dec is Map) {
      final id = (dec['id'] as num?)?.toInt() ?? 0;
      final status = '${dec['status'] ?? ''}';
      final amount = (dec['amount'] as num?)?.toInt() ?? 0;
      final decName = '${dec['name'] ?? ''}'.trim();
      final seen = Engine.prefs.getInt('sync:dec-seen') ?? 0;
      if (id > seen && (status == 'approved' || status == 'rejected')) {
        decisionReceipt.value = SupportReceipt(
          id: id,
          purpose: '${dec['purpose'] ?? 'support'}',
          method: '${dec['method'] ?? ''}',
          trxLast4: '${dec['trxId'] ?? ''}',
          amount: amount,
          days: (dec['days'] as num?)?.toInt() ?? 30,
          paidAt: (dec['paidAt'] as num?)?.toInt() ?? 0,
          decidedAt: (dec['at'] as num?)?.toInt() ?? 0,
        );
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
    applyExtras(data);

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

  static Future<bool> checkDeviceBan() async {
    try {
      final res = await http
          .get(dirUri('/v1/device-status?dev=${Uri.encodeComponent(deviceId)}'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return deviceBanned.value != null;
      final j = jsonDecode(res.body) as Map<String, dynamic>;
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
    String purpose = 'support',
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
              // 'duo' = Janala Duo Pass checkout: the admin sees a Duo badge, the app shows a Duo receipt
              'purpose': purpose,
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

/// A payment the admin decided on, as the app's receipt shows it. Only the last 4 of the TrxID are known here.
class SupportReceipt {
  const SupportReceipt({
    required this.id,
    required this.purpose,
    required this.method,
    required this.trxLast4,
    required this.amount,
    required this.days,
    required this.paidAt,
    required this.decidedAt,
  });
  final int id, amount, days, paidAt, decidedAt;
  final String purpose, method, trxLast4;
  bool get duo => purpose == 'duo';

  /// e.g. JD-000123 (Duo) / JS-000123 (support)
  String get number => '${duo ? 'JD' : 'JS'}-${id.toString().padLeft(6, '0')}';
}
