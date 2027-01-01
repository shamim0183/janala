/// The player (mpv via media_kit): MKV / HEVC / AC3 / DTS, audio + subtitle tracks inside the file,
/// .srt next to it. Phone gestures: tap = controls, double-tap left/right = −10 / +10 s.
library;

import 'dart:async';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/window_manager.dart';

import '../../../../core/parse.dart';
import '../../../../core/types.dart';
import '../../../../engine/bg_music.dart';
import '../../../../engine/sound_focus.dart';
import '../../../../engine/engine.dart';
import '../../../../engine/live_switch.dart';
import '../../../../engine/live_track_buttons.dart';
import '../../../../engine/problems.dart';
import '../../../../engine/sleep_timer.dart';
import '../../../../engine/sync.dart';
import '../../../../ui/app.dart';
import '../../../live_tv/presentation/widgets/live_guide.dart';
import '../../../live_tv/presentation/widgets/tv_side_list.dart';
import '../../../local/data/local_videos.dart';
import '../../data/external_players.dart';
import '../../domain/pip_shape.dart';
import '../../domain/sub_position.dart';
import '../../domain/spot_guard.dart';
import '../../domain/lang_prefs.dart';
import '../../domain/chapters.dart';
import '../../domain/sub_fix.dart';
import '../../../../ui/widgets.dart';
import '../../../../ui/sleep_ui.dart';

class PlayItem {
  final String title;
  final MediaFile file;
  final String titleKey;
  final int? season;
  final int? episode;
  final bool live;
  final String? liveGroup;
  final PlayItem? Function()? next;
  final VoidCallback? onStart;

  /// other copies of the same video (other qualities / servers) for the Quality menu
  final List<MediaFile> alternatives;
  const PlayItem({
    required this.title,
    required this.file,
    required this.titleKey,
    this.season,
    this.episode,
    this.live = false,
    this.liveGroup,
    this.next,
    this.onStart,
    this.alternatives = const [],
  });

  String get progressKey => Progress.keyFor(titleKey, season: season, episode: episode);

  /// the same item playing another copy
  PlayItem withFile(MediaFile f) => PlayItem(
        title: title,
        file: f,
        titleKey: titleKey,
        season: season,
        episode: episode,
        live: live,
        next: next,
        onStart: onStart,
        alternatives: [file, ...alternatives].where((x) => x.url != f.url).toList(),
      );
}

const _rankBest = {'2160p': 5, '1080p': 4, '720p': 3, '576p': 2, '480p': 1, '360p': 0};
const _rankTv1080 = {'1080p': 6, '720p': 5, '2160p': 4, '576p': 2, '480p': 1, '360p': 0};
const _rankTv720 = {'720p': 6, '1080p': 5, '576p': 3, '480p': 2, '2160p': 1, '360p': 0};
String? qualityOf(MediaFile f) => f.quality ?? parseName(f.name.isNotEmpty ? f.name : Uri.decodeComponent(f.url.split('/').last)).quality;

/// the playing file and its copies, preferred quality first, each with a short label: "1080p · HEVC · 2.1 GB · host"
List<(MediaFile, String?, String)> versionsOf(PlayItem it) {
  final seen = <String>{};
  final all = [it.file, ...it.alternatives].where((f) => seen.add(f.url)).toList();
  final rank = Engine.tv
      ? switch (AppState.tvQuality.value) {
          '4k' => _rankBest,
          '720p' => _rankTv720,
          _ => _rankTv1080,
        }
      : _rankBest;
  final l = all.map((f) {
    final q = qualityOf(f);
    final host = Uri.tryParse(f.url)?.host ?? '';
    final hevc = RegExp(r'hevc|x265|h\.?265', caseSensitive: false).hasMatch(f.name);
    return (f, q, [q ?? 'Auto', if (hevc) 'HEVC', if (f.size != null && f.size! > 0) fmtSize(f.size), if (host.isNotEmpty) host].join(' · '));
  }).toList()
    ..sort((a, b) {
      final cam = RegExp(r'\b(hd-?cam|cam-?rip|camrip|hdts|hdtc|telesync|predvd|dvdscr)\b', caseSensitive: false);
      int score((MediaFile, String?, String) x) => cam.hasMatch('${x.$1.name} ${x.$1.url}') ? -100 : (rank[x.$2] ?? 2);
      final r = score(b) - score(a);
      return r != 0 ? r : (b.$1.size ?? 0) - (a.$1.size ?? 0);
    });
  return l;
}

/// Picks the next untried copy when mpv fails to open a movie/episode (parity with Normal Janala's
/// automatic copy fallback). Prefers a different server host first so a dead BDIX server doesn't fail
/// twice in a row; returns null if every copy has already been tried.
MediaFile? pickFallbackCopy(PlayItem it, Set<String> tried) {
  final failedHost = (Uri.tryParse(it.file.url)?.host ?? '').toLowerCase();
  final untried = versionsOf(it).map((v) => v.$1).where((f) => !tried.contains(f.url)).toList();
  if (untried.isEmpty) return null;
  if (failedHost.isNotEmpty) {
    for (final f in untried) {
      if ((Uri.tryParse(f.url)?.host ?? '').toLowerCase() != failedHost) return f;
    }
  }
  return untried.first;
}

const _external = {
  'mx': ['com.mxtech.videoplayer.pro', 'com.mxtech.videoplayer.ad'],
  'vlc': ['org.videolan.vlc'],
};

/// One libmpv property, ignored where the platform has no such option.
Future<void> setMpvProperty(Player player, String k, String v) async {
  try {
    await (player.platform as dynamic).setProperty(k, v);
  } catch (_) {}
}

/// Tune libmpv for silky-smooth, zero play-pause stutter playback on 2 GB RAM Android 13 projectors,
/// 32-bit armv7 Android TV boxes, and mobile/PC. Every property is wrapped safely in try/catch.
Future<void> tuneMpvPlayer(Player player, {bool live = false}) async {
  if (kIsWeb) return;
  final lite = Engine.constrained;
  await setMpvProperty(player, 'volume-max', '150');
  await setMpvProperty(player, 'cache', 'yes');
  await setMpvProperty(player, 'cache-pause', 'yes');
  await setMpvProperty(player, 'cache-pause-initial', live ? 'no' : 'yes');
  // Critical fix for continuous play→pause→play micro-stutter on Wi-Fi / armv7 TV & 2 GB projectors:
  // after any buffer dip, wait until 3 full seconds of video are buffered before resuming.
  await setMpvProperty(player, 'cache-pause-wait', live ? '1' : (lite ? '3' : '2'));
  await setMpvProperty(player, 'demuxer-readahead-secs', live ? '8' : (lite ? '20' : '30'));
  await setMpvProperty(player, 'demuxer-max-back-bytes', lite ? '6291456' : '16777216');
  await setMpvProperty(player, 'stream-lavf-o', 'reconnect=1,reconnect_streamed=1,reconnect_delay_max=3');
  await setMpvProperty(player, 'framedrop', 'vo');
  await setMpvProperty(player, 'video-sync', 'audio');
  await setMpvProperty(player, 'correct-pts', 'yes');
  final compat = AppState.decoder == 'compat';
  if (isAndroidApp) await applyMpvDecoder(player, compat);
  if (lite) {
    await setMpvProperty(player, 'audio-buffer', '0.3');
    // Lightweight GPU scalers & zero expensive shaders for Mali-450/G31 projector & TV box GPUs
    await setMpvProperty(player, 'scale', 'bilinear');
    await setMpvProperty(player, 'cscale', 'bilinear');
    await setMpvProperty(player, 'dscale', 'bilinear');
    await setMpvProperty(player, 'deband', 'no');
    await setMpvProperty(player, 'dither-depth', 'no');
    await setMpvProperty(player, 'correct-downscaling', 'no');
    await setMpvProperty(player, 'sigmoid-upscaling', 'no');
    await setMpvProperty(player, 'interpolation', 'no');
    await setMpvProperty(player, 'sws-fast', 'yes');
    await setMpvProperty(player, 'hr-seek', 'no');
    // shortcuts that trade picture quality for speed: never in compatibility mode, whose whole point is a clean picture
    if (!compat) {
      await setMpvProperty(player, 'vd-lavc-fast', 'yes');
      await setMpvProperty(player, 'vd-lavc-skiploopfilter', 'nonref');
    }
    await setMpvProperty(player, 'vd-lavc-threads', '4');
  }
}

/// Android decoding. Phones: zero-copy MediaCodec first (smoothest). TVs / low-RAM boxes: zero-copy MediaCodec
/// drew a broken, blocky / striped picture on some TV chips (seen on Live TV since 0.5.54), so they get
/// media_kit's own safe default again (auto-safe, the usual codecs only). 'compat' = software decoding, the fix
/// for any TV that still shows a broken picture; it can be switched while playing.
Future<void> applyMpvDecoder(Player player, bool compat) async {
  if (compat) {
    await setMpvProperty(player, 'hwdec', 'no');
  } else if (Engine.constrained) {
    await setMpvProperty(player, 'hwdec', 'auto-safe');
    await setMpvProperty(player, 'hwdec-codecs', 'h264,hevc,mpeg4,mpeg2video,vp8,vp9,av1');
  } else {
    await setMpvProperty(player, 'hwdec', 'mediacodec,mediacodec-copy,auto-safe');
    await setMpvProperty(player, 'hwdec-codecs', 'all');
  }
}

/// Play in the app, or in MX Player / VLC when the viewer chose that in Settings.
Future<void> playFile(BuildContext context, PlayItem item) async {
  final choice = AppState.player;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android && choice != 'app') {
    final List<String?> pkgs = _external[choice] ?? const <String?>[null];
    for (final pkg in pkgs) {
      try {
        await AndroidIntent(action: 'action_view', data: item.file.url, type: 'video/*', package: pkg, arguments: {'title': item.title}).launch();
        return;
      } catch (_) {
        // that app isn't installed: try the next, else fall back to the built-in player
      }
    }
    if (context.mounted) toast(context, t('That player is not installed — playing here instead', 'ওই প্লেয়ারটা ইনস্টল নেই — এখানেই চালানো হচ্ছে'));
  }
  // PC: VLC / PotPlayer / MPC / mpv … when the viewer chose one in Settings → Player
  if (ExternalPlayers.useExternal) {
    if (await openInExternalPlayer(context, item)) return;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlayerScreen(item: item)));
}

/// Hand [item] to the PC player chosen in Settings (or [player]), from where it was left (films) or [at].
/// false = that player isn't on this computer any more / didn't start: the caller plays it in Janala.
Future<bool> openInExternalPlayer(BuildContext context, PlayItem item, {ExternalPlayer? player, int? at}) async {
  final p = player ?? await ExternalPlayers.resolve();
  if (p == null) {
    if (context.mounted) {
      toast(context, t('The player chosen in Settings is not on this computer — playing in Janala', 'Settings-এ বাছা প্লেয়ারটা এই কম্পিউটারে নেই — জানালাতেই চালানো হচ্ছে'));
    }
    return false;
  }
  final start = item.live
      ? 0
      : at ??
          (LocalVideos.isLocalKey(item.titleKey) ? LocalVideos.pos(item.titleKey) : Progress.pos(item.progressKey, legacyUrl: item.file.url));
  final ok = await ExternalPlayers.launch(p, item.file.url, startSec: start, title: item.title);
  if (!context.mounted) return ok;
  if (ok) {
    item.onStart?.call();
    toast(context, t('Opened in ${p.name}', '${p.name}-এ খোলা হয়েছে'));
  } else {
    toast(context, t('${p.name} did not start — playing in Janala', '${p.name} চালু হলো না — জানালাতেই চালানো হচ্ছে'));
  }
  return ok;
}

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.item});
  final PlayItem item;

  /// the live channel last playing here ('live:<id>'): Live TV's small player goes on with it after full screen
  static String? lastLiveKey;

  /// big players open right now: Live TV's small player stays quiet while one is on screen (e.g. a Watch Party
  /// or "Open with Janala" video opened over Live TV), so two never play at once
  static final open = ValueNotifier<int>(0);
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  /// the big player on top (#92): a new one (e.g. "Open with Janala" while this one is in the PiP window) pauses
  /// the one under it, so two never play together
  static _PlayerScreenState? _onTop;
  _PlayerScreenState? _below;
  bool get _isTop => identical(_onTop, this);

  final player = Player(
    configuration: PlayerConfiguration(
      // Budget 32-bit / low-RAM Android TVs freeze when mpv reserves 32 MB on top of Flutter + video surfaces
      bufferSize: ((Engine.tv && Engine.lowRam) ? 12 : (Engine.constrained ? 24 : (isDesktop ? 64 : 32))) * 1024 * 1024,
      title: 'Janala',
    ),
  );
  late final vc = VideoController(
    player,
    configuration: const VideoControllerConfiguration(
      enableHardwareAcceleration: true,
      androidAttachSurfaceAfterVideoParameters: false,
    ),
  );
  late PlayItem item = widget.item;
  final subs = <StreamSubscription>[];
  Duration pos = Duration.zero, dur = Duration.zero;
  bool playing = false, buffering = true, ui = true, full = false;
  final _bufferingVN = ValueNotifier<bool>(true);
  // fill the whole screen (no black sides on a long phone; a sliver of top / bottom goes) or show the
  // whole picture. Live TV fills by default (TV channels are 16:9, phones much longer); films show the
  // whole picture by default (a wide film would lose its sides). Each choice is remembered.
  // picture size, like MX Player / VLC: Fit (whole picture) · Crop (fill, edges cut) · Stretch (fill, nothing cut)
  // · 16:9 · 4:3. Films start on Fit, live TV on Stretch (no black sides); the choice is remembered.
  static const _modeNames = ['Fit', 'Crop', 'Stretch', '16:9', '4:3'];
  late int mode = _startMode();
  bool get fill => mode != 0;
  String get _modeKey => item.live ? 'player-mode-live' : 'player-mode';
  int _startMode() {
    final m = Engine.prefs.getInt(_modeKey);
    if (m != null && m >= 0 && m < _modeNames.length) return m;
    if (item.live) return (Engine.prefs.getBool(_fillKey) ?? true) ? 2 : 0;
    return 0; // films: always the whole picture until the viewer picks something else
  }

  void _nextMode() {
    setState(() => mode = (mode + 1) % _modeNames.length);
    Engine.prefs.setInt(_modeKey, mode);
    // Android 12+ opens PiP by itself on Home: give it the new shape (#40)
    if (_touch && _isTop && player.state.playing) {
      _sys.invokeMethod('pipAllow', {'on': true, 'ratio': _pipRatio()}).catchError((_) => null);
    }
    _flash(_modeNames[mode]);
    _poke();
  }

  // subtitle position (#120): press and drag the subtitles, or ▲ / ▼ in the Subtitles sheet; kept for every video
  double _subLift = LocalVideos.subLift;
  double? _liftFromY, _liftFrom;

  void _setSubLift(double v, {bool save = true}) {
    final l = v.clamp(0.0, subLiftMax).toDouble();
    if (mounted) setState(() => _subLift = l);
    unawaited(_setMpv('sub-pos', '${mpvSubPos(l)}')); // when mpv draws the subtitles itself
    if (save) LocalVideos.subLift = l;
  }

  /// the place in the film survives the lock screen and other apps
  final _spot = SpotGuard();
  final _spotClock = Stopwatch()..start();
  int get _spotNow => _spotClock.elapsedMilliseconds;
  late final _spotLife = AppLifecycleListener(onHide: _spot.hidden, onShow: () => _spot.shown(_spotNow));

  /// held anywhere but on the subtitles: 2× until let go, like YouTube
  bool _fast = false;
  void _fastStart() {
    if (item.live || !playing) return;
    HapticFeedback.selectionClick();
    setState(() => _fast = true);
    unawaited(player.setRate(2));
  }

  void _fastEnd() {
    if (!_fast) return;
    if (mounted) setState(() => _fast = false);
    unawaited(player.setRate(rate));
  }

  void _liftStart(Offset p, double h) {
    if (!onSubtitles(p.dy, h, _subLift)) return _fastStart();
    hideT?.cancel();
    _liftFromY = p.dy;
    _liftFrom = _subLift;
    HapticFeedback.selectionClick();
    _flash(t('Drag the subtitles up or down', 'সাবটাইটেল উপরে-নিচে টানুন'));
  }

  void _liftMove(Offset p, double h) {
    if (_liftFromY == null) return;
    _setSubLift(liftAfterDrag(_liftFrom!, _liftFromY!, p.dy, h), save: false);
  }

  void _liftEnd() {
    _fastEnd();
    if (_liftFromY == null) return;
    _liftFromY = null;
    LocalVideos.subLift = _subLift;
    _flash(t('Subtitle position saved', 'সাবটাইটেলের জায়গা মনে রাখা হলো'));
  }

  /// a subtitle read and repaired first (broken letters like "â™ª", old encodings; #127), else the original
  Future<SubtitleTrack> _subTrack(String uri, String title) async => SubtitleTrack.uri(await fixedSub(uri) ?? uri, title: title);

  Widget _video() {
    final v = RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, box) => Video(
          controller: vc,
          controls: NoVideoControls,
          fit: mode == 0 ? BoxFit.contain : mode == 1 ? BoxFit.cover : BoxFit.fill,
          subtitleViewConfiguration: SubtitleViewConfiguration(
            // size and colour picked in Audio & subtitles (#127); the rest is media_kit's own look
            style: TextStyle(
              height: 1.4,
              fontSize: 32 * LocalVideos.subScale,
              color: Color(kSubColors[LocalVideos.subColor]),
              backgroundColor: const Color(0xaa000000),
            ),
            padding: EdgeInsets.fromLTRB(16, 0, 16, subBottomPx(_subLift, box.maxHeight.isFinite ? box.maxHeight : 0)),
          ),
        ),
      ),
    );
    final ratio = mode == 3 ? 16 / 9 : mode == 4 ? 4 / 3 : null;
    return ratio == null ? v : Center(child: AspectRatio(aspectRatio: ratio, child: v));
  }

  // touch phones: swipe up/down on the left = brightness, right = volume; 🔒 locks the screen against stray touches
  static const _sys = MethodChannel('net.janala.next/update');
  bool get _touch => !isDesktop && !Engine.tv && defaultTargetPlatform == TargetPlatform.android;
  bool locked = false;
  bool unlockShown = false;
  bool _pipOk = false;
  bool _inPip = false;
  Timer? unlockT;
  VoidCallback _sound = () {}; // a phone call pauses the video
  double? _swipeStart; // brightness / volume when the swipe began
  double _swipeDy = 0;
  bool _brightTouched = false;
  double? _lastBright;

  Future<double?> _sysGet(String what) async {
    try {
      return (await _sys.invokeMethod<num>(what))?.toDouble();
    } catch (_) {
      return null;
    }
  }

  void _sysSet(String what, double v) {
    _sys.invokeMethod(what, {'v': v}).catchError((_) => null);
  }

  Future<void> _swipeBegin(bool left) async {
    _swipeDy = 0;
    _swipeStart = await _sysGet(left ? 'brightness' : 'volume') ?? 0.5;
  }

  void _swipeMove(bool left, DragUpdateDetails d, double height) {
    final start = _swipeStart;
    if (start == null) return;
    _swipeDy += d.delta.dy;
    final v = (start - _swipeDy / (height * 0.7)).clamp(left ? 0.02 : 0.0, 1.0);
    _sysSet(left ? 'brightness' : 'volume', v);
    if (left) {
      _brightTouched = true;
      _lastBright = v;
    }
    _flash('${left ? '☀' : (v == 0 ? '🔇' : '🔊')}  ${(v * 100).round()}%');
  }

  void _swipeEnd(bool left) {
    _swipeStart = null;
    if (left && _lastBright != null && !item.live) {
      AppState.saveTitleBrightness(item.titleKey, _lastBright!);
    }
  }

  void _lock() {
    setState(() {
      locked = true;
      ui = false;
    });
    _flash(t('Screen locked', 'স্ক্রিন লক'));
  }

  void _showUnlock() {
    unlockT?.cancel();
    setState(() => unlockShown = true);
    unlockT = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => unlockShown = false);
    });
  }

  void _unlock() {
    unlockT?.cancel();
    setState(() {
      locked = false;
      unlockShown = false;
    });
    _poke();
  }
  String get _fillKey => item.live ? 'player-fill-live' : 'player-fill';
  static const _volKey = 'player-volume';
  double get _maxVol => kIsWeb ? 100.0 : 150.0;
  late double _vol = (Engine.prefs.getDouble(_volKey) ?? 100.0).clamp(0.0, _maxVol);
  double _lastNonZeroVol = 100.0;

  IconData get _volIcon => _vol <= 0
      ? Icons.volume_off_rounded
      : _vol < 35
          ? Icons.volume_mute_rounded
          : _vol < 75
              ? Icons.volume_down_rounded
              : Icons.volume_up_rounded;

  void _setVol(double v, {bool showFlash = true}) {
    final nv = v.clamp(0.0, _maxVol).roundToDouble();
    if (nv > 0) _lastNonZeroVol = nv;
    setState(() => _vol = nv);
    Engine.prefs.setDouble(_volKey, nv);
    player.setVolume(nv);
    if (showFlash) {
      if (nv <= 0) {
        _flash(t('🔇 Muted', '🔇 মিউট'));
      } else if (nv > 100) {
        _flash('🔊 ${nv.round()}% · ${t('Boost', 'বুস্ট')}');
      } else {
        _flash('🔊 ${nv.round()}%');
      }
    }
  }

  void _stepVol(double delta) => _setVol(_vol + delta);

  void _toggleMute() {
    if (_vol > 0) {
      _setVol(0);
    } else {
      _setVol(_lastNonZeroVol.clamp(20.0, _maxVol));
    }
  }

  double rate = AppState.defaultSpeed; // Settings → default speed (#148)
  String? flash;
  Timer? hideT, flashT, saveT, _orientT;
  double? drag; // seek bar while dragging
  // TV remote: the picture itself holds the remote (OK = play / pause, ← → = 10 s);
  // ↑ goes up to the top buttons, and in live TV ↓ goes down to the channels
  final _me = FocusNode(debugLabel: 'player');
  final _top = FocusNode(debugLabel: 'player-top');
  final _topSleep = FocusNode(debugLabel: 'player-sleep');
  final _topVol = FocusNode(debugLabel: 'player-vol');
  final _topQual = FocusNode(debugLabel: 'player-qual');
  final _topAudio = FocusNode(debugLabel: 'player-audio');
  final _topSubs = FocusNode(debugLabel: 'player-subs');
  final _topFit = FocusNode(debugLabel: 'player-fit');
  final _topSpeed = FocusNode(debugLabel: 'player-speed');
  final _topChap = FocusNode(debugLabel: 'player-chapters');
  final _skipNode = FocusNode(debugLabel: 'player-skip-intro');
  final _guide = FocusNode(debugLabel: 'player-guide');

  /// the option buttons (volume · quality · audio/subs · picture size): a row at the BOTTOM, right side,
  /// right above the channels / seek bar, so the remote reaches them straight from the guide (↑)
  List<FocusNode> get _optNodes => [
        if (!isDesktop) _topVol,
        if (!item.live && !isDesktop) _topSpeed,
        if (!item.live && !isDesktop) _topQual,
        if (!isDesktop && _audioShown) _topAudio,
        if (!isDesktop && _subsShown) _topSubs,
        if (!isDesktop && _chapters.length >= 2) _topChap,
        if (!isDesktop) _topFit,
      ].where((n) => n.context != null && n.canRequestFocus).toList();

  /// live TV: Audio and Subtitles only when the channel has something to choose (#173); films always have both
  late final _liveTracks = LiveTrackButtons(() {
    if (!mounted) return;
    // the remote stands on a button that goes away: on to Volume, the first of the row
    final lost = (_topAudio.hasFocus && !_audioShown) || (_topSubs.hasFocus && !_subsShown);
    setState(() {});
    if (lost) _focusLater(_topVol);
  });
  bool get _audioShown => !item.live || _liveTracks.audio;
  bool get _subsShown => !item.live || _liveTracks.subs;

  Future<void> _setMpv(String k, String v) => setMpvProperty(player, k, v);

  Future<void> _tuneMpv({bool live = false}) => tuneMpvPlayer(player, live: live);

  Future<void> _applyDecoder(bool compat) => applyMpvDecoder(player, compat);

  /// PC: the player from Settings, else the first one installed (VLC, PotPlayer …) — the "Continue in …" button
  ExternalPlayer? _otherPlayer;
  Future<void> _findOtherPlayer() async {
    if (!ExternalPlayers.supported) return;
    final p = await ExternalPlayers.resolve() ?? (await ExternalPlayers.installed()).firstOrNull;
    if (mounted && p != null) setState(() => _otherPlayer = p);
  }

  /// carry on in the other player from this moment and close Janala's player
  Future<void> _handOver() async {
    final p = _otherPlayer;
    if (p == null) return;
    final at = item.live ? 0 : pos.inSeconds;
    // keep the place first (written as one line on purpose: Together's build script looks for the
    // `_save(flush: true);` line in dispose and must not find this one first)
    player.pause(); _save(flush: true);
    final ok = await openInExternalPlayer(context, item, player: p, at: at);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).maybePop();
    } else {
      player.play();
    }
  }

  Future<void> _setDecoder(bool compat) async {
    AppState.decoder = compat ? 'compat' : 'auto';
    await _applyDecoder(compat);
    if (compat) {
      await _setMpv('vd-lavc-fast', 'no');
      await _setMpv('vd-lavc-skiploopfilter', 'default');
    }
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text(compat
            ? t('Compatibility mode on: the picture is decoded in software.', 'কম্প্যাটিবিলিটি মোড চালু: ছবি এখন সফটওয়্যারে চলবে।')
            : t('Compatibility mode off.', 'কম্প্যাটিবিলিটি মোড বন্ধ।')),
        duration: const Duration(seconds: 3),
      ));
    }
  }

  @override
  void initState() {
    super.initState();
    PlayerScreen.open.value++;
    SleepTimer.add(this, plays: () => true, stop: _sleepStop);
    _below = _onTop;
    if (_below != null && _below!.mounted) unawaited(_below!.player.pause());
    _onTop = this;
    unawaited(_findOtherPlayer());
    BgMusic.setVideoActive(true);
    Engine.setPlaybackActive(true, this);
    if (_vol > 0) _lastNonZeroVol = _vol;
    unawaited(_tuneMpv(live: widget.item.live));
    _spotLife; // starts listening
    player.setVolume(_vol);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    // films: landscape; live TV: turn the phone either way (portrait shows the channels under the picture)
    SystemChrome.setPreferredOrientations(widget.item.live
        ? [DeviceOrientation.portraitUp, DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    subs.addAll([
      // phones: a tall video (camera / WhatsApp / reels) plays upright, a wide one sideways
      player.stream.height.listen((_) {
        _autoOrient();
        // the video's size is known now: Android 12+ auto PiP gets its shape (#40)
        if (_touch && _isTop && player.state.playing) {
          _sys.invokeMethod('pipAllow', {'on': true, 'ratio': _pipRatio()}).catchError((_) => null);
        }
      }),
      player.stream.position.listen((p) {
        final tick = p.inSeconds != pos.inSeconds;
        pos = p;
        if (tick && mounted && ui) setState(() {});
      }),
      // a listener of its own: the private Duo build looks for the block above word for word
      player.stream.position.listen((p) {
        if (!item.live && _spot.jumped(p, _spotNow) && _spot.ask(_spotNow)) unawaited(player.seek(_spot.spot));
      }),
      player.stream.duration.listen((d) {
        if (mounted) setState(() => dur = d);
      }),
      player.stream.playing.listen((v) {
        if (_touch) _sys.invokeMethod('pipAllow', {'on': v}).catchError((_) => null);
        if (!v && playing) _save(flush: true);
        if (mounted) setState(() => playing = v);
      }),
      // only the player on top may allow PiP (#92). A listener of its own: the private Duo build looks for the
      // block above word for word, so leave that block as it is.
      player.stream.playing.listen((v) {
        if (!_touch) return;
        if (_isTop) {
          _pipAllowAgain(); // with the PiP window shape (#40)
        } else {
          _onTop?._pipAllowAgain();
        }
      }),
      player.stream.buffering.listen((v) {
        buffering = v;
        if (mounted) _bufferingVN.value = v;
      }),
      player.stream.volume.listen((v) {
        final nv = v.clamp(0.0, _maxVol);
        if (mounted && (nv - _vol).abs() >= 0.5) {
          setState(() => _vol = nv);
          if (nv > 0) _lastNonZeroVol = nv;
        }
      }),
      player.stream.completed.listen((c) {
        if (c) _ended();
      }),
      // blocked languages (#16): once per video, when its tracks are known
      player.stream.tracks.listen((tr) {
        if (item.live) _liveTracks.see(tr);
        if (_langChecked || item.live || tr.audio.where((a) => a.id != 'auto' && a.id != 'no').isEmpty) return;
        _langChecked = true;
        unawaited(Future.delayed(const Duration(milliseconds: 400), _avoidBlockedLangs));
        unawaited(Future.delayed(const Duration(milliseconds: 1500), _loadChapters));
      }),
      // "Skip intro" follows the picture (plan 12)
      player.stream.position.map((p) => p.inSeconds).distinct().listen((_) => _updateSkip()),
      player.stream.error.listen((e) {
        if (!mounted || item.live) return; // live TV: _watch decides
        _handlePlaybackError(e);
      }),
    ]);
    _sound = SoundFocus.follow(player.stream.playing, play: () => mounted && _isTop ? player.play() : null, pause: player.pause);
    if (_touch) {
      _bindSys();
      _sys.invokeMethod<bool>('pipSupported').then((ok) {
        if (mounted && ok == true) setState(() => _pipOk = true);
      }).catchError((_) {});
    }
    if (_touch && !widget.item.live) {
      final initial = AppState.titleBrightness(widget.item.titleKey) ?? (AppState.defaultBrightness == 'max' ? 1.0 : null);
      if (initial != null) {
        _brightTouched = true;
        _sysSet('brightness', initial);
      }
    }
    _open(item);
    var ticks = 0;
    saveT = Timer.periodic(const Duration(seconds: 10), (_) {
      ticks++;
      _save(flush: ticks % 30 == 0);
    });
    _poke();
  }

  /// the player on top says again whether PiP is allowed (a paused player underneath may have just said "no")
  void _pipAllowAgain() {
    if (mounted && _touch) _sys.invokeMethod('pipAllow', {'on': player.state.playing, 'ratio': _pipRatio()}).catchError((_) => null);
  }

  /// PiP news from Android (window opened / closed) goes to the player on top
  void _bindSys() {
    _sys.setMethodCallHandler((call) async {
      if (!mounted) return;
      if (call.method == 'pipChanged') {
        final on = call.arguments == true;
        setState(() {
          _inPip = on;
          if (on) {
            ui = false;
            flash = null;
            unlockShown = false;
          }
        });
      } else if (call.method == 'pipClosed') {
        if (player.state.playing) player.pause();
      }
    });
  }

  /// PiP window shape for the picture size chosen here (#40)
  double _pipRatio() {
    var w = (player.state.width ?? 0).toDouble(), h = (player.state.height ?? 0).toDouble();
    if (_portraitVideo && w > h) (w, h) = (h, w); // stored sideways with a rotation tag
    final s = mounted ? MediaQuery.maybeSizeOf(context) : null;
    return pipAspect(mode, w, h, s?.width ?? 0, s?.height ?? 0);
  }

  Future<void> _enterPip() async {
    if (!_pipOk) return;
    hideT?.cancel();
    setState(() {
      ui = false;
      flash = null;
      unlockShown = false;
    });
    try {
      await _sys.invokeMethod('pipEnter', {'ratio': _pipRatio()});
    } catch (_) {}
  }

  @override
  void dispose() {
    PlayerScreen.open.value--;
    SleepTimer.remove(this);
    final wasTop = _isTop;
    if (wasTop) _onTop = (_below != null && _below!.mounted) ? _below : null;
    BgMusic.setVideoActive(false);
    _sound();
    _watch.dispose();
    _spotLife.dispose();
    _problems.dispose();
    Engine.setPlaybackActive(false, this);
    _save(flush: true);
    if (full) windowManager.setFullScreen(false);
    for (final s in subs) {
      s.cancel();
    }
    unlockT?.cancel();
    if (_touch) {
      if (wasTop) {
        _sys.invokeMethod('pipAllow', {'on': false}).catchError((_) => null);
        _sys.setMethodCallHandler(null);
        _onTop?._bindSys(); // the paused player underneath gets the PiP news again
      }
    }
    if (_lastBright != null && !item.live) {
      AppState.saveTitleBrightness(item.titleKey, _lastBright!);
    }
    if (_brightTouched) _sysSet('brightness', -1); // back to the phone's own brightness
    hideT?.cancel();
    flashT?.cancel();
    saveT?.cancel();
    _orientT?.cancel();
    player.dispose();
    _bufferingVN.dispose();
    _errT?.cancel();
    _me.dispose();
    _top.dispose();
    _topSleep.dispose();
    _topVol.dispose();
    _topQual.dispose();
    _liveTracks.dispose();
    _topAudio.dispose();
    _topSubs.dispose();
    _topFit.dispose();
    _topSpeed.dispose();
    _topChap.dispose();
    _skipNode.dispose();
    _guide.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  /// live TV: another server's copy of the same channel when this one doesn't open or keeps stalling.
  /// The item keeps its key, so the guide still marks the picked channel.
  late final LiveWatch _watch = LiveWatch(
    player,
    play: (c) async {
      final key = item.titleKey;
      final url = await Engine.channelUrl(c);
      if (!mounted || !item.live || item.titleKey != key || !identical(_watch.current, c)) return;
      _flash(t('Trying another server…', 'অন্য সার্ভারে চেষ্টা হচ্ছে…'));
      item = item.withFile(MediaFile(url: url, name: item.file.name, format: 'hls'));
      _bufferingVN.value = buffering = true;
      await player.open(Media(url));
    },
    gaveUp: () {
      if (mounted) _showError(t('This channel is not playing right now — try another one', 'এই চ্যানেলটা এখন চলছে না — অন্য চ্যানেল দেখুন'));
    },
  );

  final _triedCopies = <String>{};
  String _triedKey = '';
  bool _switchingCopy = false;

  /// Movie/episode auto-fallback: when one BDIX server fails to open or drops mid-stream,
  /// try another untried server/copy automatically (parity with Normal Janala) before showing an error.
  void _handlePlaybackError(String e) {
    if (_triedKey != item.progressKey) {
      _triedKey = item.progressKey;
      _triedCopies.clear();
      _switchingCopy = false;
    }
    if (_switchingCopy) return;
    _triedCopies.add(item.file.url);
    final next = pickFallbackCopy(item, _triedCopies);
    if (next != null) {
      _switchingCopy = true;
      Problems.step('copy failed');
      _flash(t('Trying another copy…', 'অন্য কপি চালানোর চেষ্টা হচ্ছে…'));
      final resumePos = pos > const Duration(seconds: 3) ? pos : null;
      unawaited(_open(item.withFile(next), at: resumePos).whenComplete(() => _switchingCopy = false));
      return;
    }
    _showError(t('Could not play this copy — try another copy', 'এই কপিটা চালানো গেল না — অন্য কপি দেখুন'));
  }

  /// notices a film that doesn't start, stands still or has no picture (automatic problem reports)
  late final _problems = VideoWatch(player);

  Future<void> _open(PlayItem it, {Duration? at}) async {
    _problems.opened(it.file.url, live: it.live);
    if (it.titleKey != item.titleKey) _liveTracks.reset();
    _spot.reset();
    buffering = true;
    _bufferingVN.value = true;
    setState(() {
      item = it;
      pos = Duration.zero;
      dur = Duration.zero;
    });
    it.onStart?.call();
    if (it.live) PlayerScreen.lastLiveKey = it.titleKey;
    if (it.live && it.titleKey.startsWith('live:')) {
      _watch.picked(Engine.liveChannel(it.titleKey.substring(5), it.title, it.file.url));
    } else {
      _watch.stop();
    }
    _orientSet = false; // the next video decides again (tall or wide)
    await _tuneMpv(live: it.live);
    // the viewer's audio / subtitle language order (#16); empty = mpv's own choice, as before
    _langChecked = false;
    _chapters = const [];
    _skips = const [];
    _credits = null;
    _skipFor = -1;
    _skipDone.clear();
    await _setMpv('alang', it.live ? '' : mpvLangList(AppState.audioLangs));
    await _setMpv('slang', it.live ? '' : mpvLangList(AppState.subLangs));
    // live TV always plays at normal speed; a film keeps the speed picked last in this player (#148)
    await player.setRate(it.live ? 1 : rate);
    await player.open(Media(it.file.url));
    if (!mounted) return;
    // Silent-hang guard (Sig 177a0613f4be92a4): if a dead BDIX server hangs for 15 s with zero
    // progress and another copy exists, try the next server automatically instead of stalling 35 s.
    if (!it.live && it.alternatives.isNotEmpty) {
      final openedUrl = it.file.url;
      unawaited(Future<void>.delayed(const Duration(seconds: 15), () {
        if (!mounted || item.live || item.file.url != openedUrl || _switchingCopy) return;
        if (pos == Duration.zero && dur == Duration.zero) _handlePlaybackError('start timeout');
      }));
    }
    // the viewer's own subtitle file (loaded earlier for this video) wins over one next to the file
    final mine = it.live ? null : LocalVideos.userSub(it.progressKey);
    if (mine != null) {
      await player.setSubtitleTrack(await _subTrack(mine.$1, mine.$2));
    } else if (it.file.subs.isNotEmpty) {
      // subtitles sitting next to the file
      await player.setSubtitleTrack(await _subTrack(it.file.subs.first.url, it.file.subs.first.label));
    }
    if (it.live) return;
    await _setMpv('sub-delay', LocalVideos.subDelay(it.progressKey).toStringAsFixed(2));
    await _setMpv('sub-scale', LocalVideos.subScale.toStringAsFixed(2));
    await _setMpv('sub-color', '#${(kSubColors[LocalVideos.subColor] & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}');
    await _setMpv('sub-pos', '${mpvSubPos(_subLift)}');
    // a file on this device keeps its place here only (not in Continue watching / sync)
    final p = at != null
        ? at.inSeconds
        : LocalVideos.isLocalKey(it.titleKey)
            ? LocalVideos.pos(it.titleKey)
            : Progress.pos(it.progressKey, legacyUrl: it.file.url);
    if (p <= 5) return;
    var d = player.state.duration;
    if (d <= Duration.zero) {
      // orElse prevents StateError("Bad state: No element") (Sig 4b6a7320d56fad2c) when the viewer
      // leaves the player before mpv emits duration and dispose() closes the stream.
      d = await player.stream.duration
          .firstWhere((x) => x > Duration.zero, orElse: () => Duration.zero)
          .timeout(const Duration(seconds: 25), onTimeout: () => Duration.zero);
    }
    if (d > Duration.zero && mounted) {
      final safePos = d.inSeconds > 20 ? p.clamp(0, d.inSeconds - 15) : p;
      await player.seek(Duration(seconds: safePos));
      if (at == null) _flash(t('Continuing from ${fmtTime(safePos)}', '${fmtTime(safePos)} থেকে চলছে'));
    }
  }

  bool get _hasNext => item.next?.call() != null;

  void _save({bool flush = false}) {
    if (_spot.lost) return; // 0:00 after unlocking isn't where the viewer is
    if (!item.live && dur > Duration.zero && LocalVideos.isLocalKey(item.titleKey)) {
      LocalVideos.save(item.titleKey, pos.inSeconds, dur.inSeconds);
      return;
    }
    if (!item.live && dur > Duration.zero) {
      Progress.save(item.titleKey, item.progressKey, pos.inSeconds, dur.inSeconds, legacyUrl: item.file.url, label: item.title, more: _hasNext, notifySync: false);
      if (flush) unawaited(SyncEngine.pushNow());
    }
  }

  Future<void> _ended() async {
    if (item.live) return;
    _save(flush: true);
    // played to the end: mark it watched (also when the stream never told its length)
    if (!LocalVideos.isLocalKey(item.titleKey)) Progress.markWatched(item.titleKey, item.progressKey, legacyUrl: item.file.url, label: item.title, more: _hasNext);
    final n = item.next?.call();
    if (!mounted) return;
    if (n == null) {
      Navigator.of(context).pop();
    } else {
      _flash(t('Next episode', 'পরের পর্ব'));
      await _open(n);
    }
  }

  /// the sleep timer's time is up: closes this player (and a menu open over it), which also keeps the place
  void _sleepStop() {
    final route = mounted ? ModalRoute.of(context) : null;
    if (route == null || !route.isActive) return;
    Navigator.of(context)
      ..popUntil((r) => r == route)
      ..pop();
  }

  Future<void> _sleepMenu() async {
    hideT?.cancel(); // the controls stay while the menu is open
    await pickSleep(context);
    if (mounted) _poke();
  }

  void _poke() {
    hideT?.cancel();
    if (!ui) setState(() => ui = true);
    hideT = Timer(const Duration(seconds: 4), () {
      if (mounted && playing) setState(() => ui = false);
    });
  }

  /// phones, films and own videos: the video's shape picks the way the phone turns, once per video;
  /// the rotate button can still change it
  bool _portraitVideo = false, _orientSet = false;

  // ── chapters + Skip intro (plan 12): read once, after the video plays; any error → nothing shows ──
  List<Chapter> _chapters = const [];
  List<SkipWindow> _skips = const [];
  Duration? _credits;
  /// which button shows: index in _skips, -3 = next episode, -1 = none; used ones never come back
  int _skipFor = -1;
  final Set<int> _skipDone = {};
  bool get _skipShown => _skipFor != -1;

  Future<void> _loadChapters() async {
    if (!mounted || item.live) return;
    try {
      final pf = player.platform as dynamic;
      final n = int.tryParse('${await pf.getProperty('chapter-list/count')}') ?? 0;
      if (n < 2) return;
      final l = <Chapter>[];
      for (var i = 0; i < n && i < 200; i++) {
        final sec = double.tryParse('${await pf.getProperty('chapter-list/$i/time')}');
        if (sec == null) continue;
        final title = '${await pf.getProperty('chapter-list/$i/title')}';
        l.add(Chapter(Duration(milliseconds: (sec * 1000).round()), title == 'null' ? '' : title));
      }
      l.sort((a, b) => a.start.compareTo(b.start));
      if (!mounted || l.length < 2) return;
      setState(() {
        _chapters = l;
        _skips = skipWindows(l, dur);
        _credits = creditsStart(l, dur);
      });
    } catch (_) {}
  }

  /// Netflix-style: "Skip recap" / "Skip intro" inside one, "Next episode" in the end credits (never by itself)
  void _updateSkip() {
    var show = -1;
    for (var i = 0; i < _skips.length; i++) {
      final w = _skips[i];
      if (!_skipDone.contains(i) && pos >= w.start && pos < w.end - const Duration(milliseconds: 1500)) show = i;
    }
    final c = _credits;
    if (show < 0 && item.next != null && c != null && pos >= c && !_skipDone.contains(-3)) show = -3;
    if (show == _skipFor || !mounted) return;
    setState(() => _skipFor = show);
    // TV: OK presses it while the controls are hidden
    if (show != -1 && Engine.tv && !ui) WidgetsBinding.instance.addPostFrameCallback((_) => _skipNode.requestFocus());
  }

  String get _skipLabel => _skipFor == -3
      ? t('Next episode', 'পরের পর্ব')
      : (_skipFor >= 0 && _skipFor < _skips.length && _skips[_skipFor].kind == ChapterKind.recap)
          ? t('Skip recap', 'রিক্যাপ বাদ দিন')
          : t('Skip intro', 'ইন্ট্রো বাদ দিন');

  /// the chapter playing now, next to the time like YouTube ('' = none)
  String get _chapName {
    if (_chapters.length < 2) return '';
    final i = currentChapter(_chapters, pos);
    final n = i < 0 ? '' : _chapters[i].title.trim();
    return n.isEmpty ? '' : '  ·  ${n.length > 28 ? '${n.substring(0, 27)}…' : n}';
  }

  void _skipIntro() {
    final i = _skipFor;
    if (i == -1) return;
    _skipDone.add(i);
    setState(() => _skipFor = -1);
    _me.requestFocus();
    if (i == -3) {
      final n = item.next?.call();
      if (n != null) {
        _save();
        _open(n);
      }
      return;
    }
    if (i >= 0 && i < _skips.length) player.seek(_skips[i].end);
  }

  Future<void> _chapterSheet() async {
    hideT?.cancel();
    final cur = currentChapter(_chapters, pos);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF16161F),
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: ListView(shrinkWrap: true, children: [
            ListTile(title: Text(t('Chapters', 'চ্যাপ্টার'), style: const TextStyle(fontWeight: FontWeight.w800, color: amber))),
            for (var i = 0; i < _chapters.length; i++)
              ListTile(
                autofocus: i == (cur < 0 ? 0 : cur),
                title: Text('${bnNum(i + 1)}. ${_chapters[i].title.trim().isEmpty ? t('Chapter ${i + 1}', 'চ্যাপ্টার ${bnNum(i + 1)}') : _chapters[i].title.trim()}  ·  ${fmtTime(_chapters[i].start.inSeconds)}'),
                trailing: i == cur ? const Icon(Icons.check, color: brand) : null,
                onTap: () {
                  player.seek(_chapters[i].start);
                  Navigator.pop(ctx);
                },
              ),
          ]),
        ),
      ),
    );
    _poke();
  }

  /// small marks on a seek bar at each chapter start (`inset` = the slider's thumb radius)
  Widget _withMarks(Widget slider, double inset) {
    if (_chapters.length < 2 || dur <= Duration.zero) return slider;
    return Stack(alignment: Alignment.center, children: [
      slider,
      Positioned.fill(
        child: IgnorePointer(child: CustomPaint(painter: _MarksPainter([for (final ch in _chapters) ch.start.inMilliseconds / dur.inMilliseconds], inset))),
      ),
    ]);
  }

  // ── blocked languages (#16) ──
  bool _langChecked = false;

  Future<String?> _mpvTrack(String kind) async {
    try {
      final v = '${await (player.platform as dynamic).getProperty('current-tracks/$kind/id')}';
      return v.isEmpty || v == 'null' ? null : v;
    } catch (_) {
      return null;
    }
  }

  /// a blocked audio language mpv chose by itself → the first one that isn't; a blocked subtitle → off
  /// (the viewer's own subtitle file is never switched off)
  Future<void> _avoidBlockedLangs() async {
    if (!mounted || item.live) return;
    final ab = AppState.audioBlock, sb = AppState.subBlock;
    if (ab.isEmpty && sb.isEmpty) return;
    final tr = player.state.tracks;
    if (ab.isNotEmpty) {
      final audio = tr.audio.where((a) => a.id != 'auto' && a.id != 'no').toList();
      final pick = chooseTrack([for (final a in audio) LangTrack(a.id, a.language, a.title)], const [], ab, await _mpvTrack('audio'));
      if (pick != null) await player.setAudioTrack(audio.firstWhere((a) => a.id == pick));
    }
    if (sb.isNotEmpty && LocalVideos.userSub(item.progressKey) == null) {
      final sid = await _mpvTrack('sub');
      final on = tr.subtitle.where((x) => x.id == sid).firstOrNull;
      if (on != null && subBlocked(LangTrack(on.id, on.language, on.title), sb)) await player.setSubtitleTrack(SubtitleTrack.no());
    }
  }
  Future<void> _autoOrient() async {
    if (_orientSet || item.live || !_touch) return;
    final pw = player.state.width, ph = player.state.height;
    if (pw == null || ph == null || pw <= 0 || ph <= 0) return;
    _orientSet = true;
    // phone camera videos are often stored sideways with a 90° rotation tag: mpv turns the picture, so turn the size too
    var rot = 0;
    try {
      rot = int.tryParse('${await (player.platform as dynamic).getProperty('video-params/rotate')}') ?? 0;
    } catch (_) {}
    final sideways = rot % 180 == 90;
    final int w = sideways ? ph : pw, h = sideways ? pw : ph;
    if (mounted && h > w * 1.05) _setPortraitVideo(true);
  }

  void _setPortraitVideo(bool v) {
    _portraitVideo = v;
    SystemChrome.setPreferredOrientations(v ? [DeviceOrientation.portraitUp] : [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    if (mounted) setState(() {});
  }

  /// Phones (Live TV): rotate to landscape full screen or back to portrait even when system auto-rotate is off
  void _toggleLiveFull(bool isPortrait) {
    _orientT?.cancel();
    if (isPortrait) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    } else {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      _orientT = Timer(const Duration(milliseconds: 1500), () {
        if (mounted && item.live) {
          SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp, DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
        }
      });
    }
    _poke();
  }

  /// PC: the real full screen (the whole monitor, no window frame), like the Janala app on a PC
  Future<void> _fullScreen([bool? on]) async {
    if (!isDesktop) return;
    final v = on ?? !full;
    await windowManager.setFullScreen(v);
    if (mounted) setState(() => full = v);
    _poke();
  }

  Future<void> _speed() async {
    hideT?.cancel();
    final pick = await showModalBottomSheet<double>(
      context: context,
      backgroundColor: const Color(0xF0141418),
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(8, 0, 8, 12), children: [
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Text(t('Speed', 'স্পিড'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          for (final s in AppState.speeds)
            ListTile(
              title: Text('${s == s.roundToDouble() ? s.round() : s}×'),
              trailing: rate == s ? const Icon(Icons.check, color: brand) : null,
              onTap: () => Navigator.pop(ctx, s),
            ),
        ]),
      ),
    );
    if (pick != null) {
      await player.setRate(pick);
      if (mounted) setState(() => rate = pick);
    }
    _poke();
  }

  void _toggleUi() {
    if (locked) return _showUnlock();
    if (ui) {
      setState(() => ui = false);
    } else {
      _poke();
    }
  }

  /// a short error note at the top of the picture (a SnackBar would sit on top of the channel row)
  String? _err;
  Timer? _errT;
  void _showError(String s) {
    _errT?.cancel();
    setState(() => _err = s);
    _errT = Timer(const Duration(milliseconds: 3800), () {
      if (mounted) setState(() => _err = null);
    });
  }

  void _flash(String s) {
    flashT?.cancel();
    setState(() => flash = s);
    flashT = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => flash = null);
    });
  }

  void _jump(int sec) {
    if (item.live) return;
    final to = pos + Duration(seconds: sec);
    player.seek(to < Duration.zero ? Duration.zero : (dur > Duration.zero && to > dur ? dur - const Duration(seconds: 1) : to));
    _flash(sec > 0 ? '+${sec}s' : '${sec}s');
  }

  /// Quality: every copy of this video; switching keeps the moment
  Future<void> _quality() async {
    hideT?.cancel();
    final vs = versionsOf(item);
    final pick = await showModalBottomSheet<MediaFile>(
      context: context,
      backgroundColor: const Color(0xF0141418),
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(8, 0, 8, 12), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Text(t('Quality', 'কোয়ালিটি'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            for (final (f, _, label) in vs)
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                selected: f.url == item.file.url,
                selectedTileColor: brand.withValues(alpha: 0.18),
                selectedColor: Colors.white,
                leading: Icon(f.url == item.file.url ? Icons.check_circle_rounded : Icons.hd_outlined, color: f.url == item.file.url ? brand : Colors.white60),
                title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(ctx, f),
              ),
            if (vs.length <= 1)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(t('No other quality of this video on the servers.', 'এই ভিডিওর আর কোনো কোয়ালিটি সার্ভারে নেই।'), style: const TextStyle(color: Colors.white60)),
              ),
          ]),
        ),
      ),
    );
    _poke();
    if (pick == null || pick.url == item.file.url || !mounted) return;
    final at = pos;
    _save();
    await _open(item.withFile(pick), at: at);
    _flash(qualityOf(pick) ?? t('Quality changed', 'কোয়ালিটি বদলেছে'));
  }

  /// audio and subtitles have their own buttons now (#120): one sheet each
  Future<void> _audioTracks() => _tracks(audioPart: true, subsPart: false);
  Future<void> _subTracks() => _tracks(audioPart: false, subsPart: true);

  Future<void> _tracks({bool audioPart = true, bool subsPart = true}) async {
    final tr = player.state.tracks;
    final audio = tr.audio.where((a) => a.id != 'auto' && a.id != 'no').toList();
    final text = tr.subtitle.where((s) => s.id != 'auto').toList();
    final extra = item.file.subs;
    hideT?.cancel();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: ink900,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          if (audioPart && audio.length <= 1)
            ListTile(
              title: Text(t('Audio', 'অডিও'), style: const TextStyle(fontWeight: FontWeight.w800, color: amber)),
              subtitle: Text(
                audio.isEmpty
                    ? t('This video has one audio track', 'এই ভিডিওতে একটাই অডিও')
                    : t('Only one audio track: ${_trackName(audio.first.title, audio.first.language, 'Audio 1')}',
                        'একটাই অডিও: ${_trackName(audio.first.title, audio.first.language, 'অডিও ১')}'),
                style: const TextStyle(color: Colors.white60),
              ),
            ),
          if (audioPart && audio.length > 1) ...[
            ListTile(title: Text(t('Audio', 'অডিও'), style: const TextStyle(fontWeight: FontWeight.w800, color: amber))),
            for (final (i, a) in audio.indexed)
              ListTile(
                title: Text(_trackName(a.title, a.language, t('Audio ${i + 1}', 'অডিও ${bnNum(i + 1)}'))),
                trailing: player.state.track.audio.id == a.id ? const Icon(Icons.check, color: brand) : null,
                onTap: () {
              player.setAudioTrack(a);
              Navigator.pop(context);
            },
              ),
          ],
          if (subsPart) ...[
          ListTile(title: Text(t('Subtitles', 'সাবটাইটেল'), style: const TextStyle(fontWeight: FontWeight.w800, color: amber))),
          ListTile(
            title: Text(t('Off', 'বন্ধ')),
            trailing: player.state.track.subtitle.id == 'no' ? const Icon(Icons.check, color: brand) : null,
            onTap: () {
              player.setSubtitleTrack(SubtitleTrack.no());
              Navigator.pop(context);
            },
          ),
          for (final (i, s) in text.where((s) => s.id != 'no').indexed)
            ListTile(
              title: Text(_trackName(s.title, s.language, t('Subtitle ${i + 1}', 'সাবটাইটেল ${bnNum(i + 1)}'))),
              trailing: player.state.track.subtitle.id == s.id ? const Icon(Icons.check, color: brand) : null,
              onTap: () {
              player.setSubtitleTrack(s);
              Navigator.pop(context);
            },
            ),
          for (final s in extra)
            ListTile(
              title: Text(s.label),
              subtitle: Text(
                  LocalVideos.isLocalKey(item.titleKey) ? t('your subtitle file', 'আপনার সাবটাইটেল ফাইল') : t('file next to the video', 'ভিডিওর পাশের ফাইল'),
                  style: const TextStyle(color: Colors.white38)),
              onTap: () async {
              Navigator.pop(context);
              await player.setSubtitleTrack(await _subTrack(s.url, s.label));
            },
            ),
          if (!item.live && LocalVideos.canPick)
            ListTile(
              leading: const Icon(Icons.file_open_rounded, color: amber),
              title: Text(t('Load my subtitle file…', 'নিজের সাবটাইটেল ফাইল লোড করুন…'), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('.srt · .ass · .vtt · .ssa', style: const TextStyle(color: Colors.white38)),
              onTap: () {
                Navigator.pop(context);
                _loadMySubtitle();
              },
            ),
          if (!item.live) _SubTuning(progressKey: item.progressKey, set: _setMpv, lift: _subLift, onLift: _setSubLift, onStyle: () => mounted ? setState(() {}) : null),
          ],
          if (audioPart && isAndroidApp) ...[
            ListTile(title: Text(t('Picture', 'ছবি'), style: const TextStyle(fontWeight: FontWeight.w800, color: amber))),
            StatefulBuilder(
              builder: (context, set) => SwitchListTile(
                secondary: const Icon(Icons.healing_rounded, color: amber),
                title: Text(t('Compatibility mode', 'কম্প্যাটিবিলিটি মোড')),
                subtitle: Text(t('Turn on if the picture breaks up, flickers or shows coloured blocks', 'ছবি ভেঙে গেলে, ঝিরঝির করলে বা রঙিন ব্লক দেখালে চালু করুন'),
                    style: const TextStyle(color: Colors.white60)),
                activeThumbColor: bdGreen,
                value: AppState.decoder == 'compat',
                onChanged: (v) {
                  set(() {});
                  _setDecoder(v);
                },
              ),
            ),
          ],
        ]),
      ),
    );
    // the button went away while its list was open: the remote needs a place to stand
    if (Engine.tv && ((audioPart && !_audioShown) || (subsPart && !_subsShown))) _focusLater(_topVol);
    _poke();
  }

  /// the viewer's own .srt / .ass / .vtt: on now, and again next time this video is opened
  Future<void> _loadMySubtitle() async {
    hideT?.cancel();
    final (res, path, name) = await LocalVideos.pickSubtitle();
    if (!mounted) return;
    switch (res) {
      case PickResult.ok:
        await player.setSubtitleTrack(await _subTrack(path!, name ?? ''));
        LocalVideos.setUserSub(item.progressKey, path, name);
        _flash(t('Subtitle on: $name', 'সাবটাইটেল চালু: $name'));
      case PickResult.notVideo:
        _flash(t('Choose a .srt, .ass or .vtt file', '.srt, .ass বা .vtt ফাইল বেছে নিন'));
      case PickResult.unsupported:
        _flash(t('This device has no file picker', 'এই ডিভাইসে ফাইল বাছাইয়ের ব্যবস্থা নেই'));
      case PickResult.cancelled:
        break;
    }
    _poke();
  }

  static const _langNames = {'eng': 'English', 'en': 'English', 'hin': 'Hindi', 'hi': 'Hindi', 'ben': 'বাংলা', 'bn': 'বাংলা', 'tam': 'Tamil', 'tel': 'Telugu', 'kor': 'Korean', 'jpn': 'Japanese', 'spa': 'Spanish', 'ara': 'Arabic'};
  String _trackName(String? title, String? lang, String fallback) {
    final l = _langNames[lang?.toLowerCase()] ?? lang;
    final parts = [if (l != null && l.isNotEmpty) l, if (title != null && title.isNotEmpty && title != l) title];
    return parts.isEmpty ? fallback : parts.join(' · ');
  }

  /// live TV: switch to another channel without leaving the player
  Future<void> _switch(Channel c, {bool quiet = false}) async {
    setState(() => _going = c); // the name and the mark move at once, so a quick second press goes on from here
    if (!quiet) _poke(); // (quiet: picked in the TV's side list, the controls stay away)
    final url = await Engine.channelUrl(c);
    if (!mounted || !identical(_going, c)) return; // another one was picked meanwhile
    _going = null;
    _open(PlayItem(title: c.name, file: MediaFile(url: url, name: c.name, format: 'hls'), titleKey: 'live:${c.id}', live: true, liveGroup: item.liveGroup));
    if (!quiet) _poke();
  }

  /// live TV: the channel being opened
  Channel? _going;

  /// one guide for both ways of holding the phone, so its open list stays when the phone is turned
  final _guideKey = GlobalKey<LiveGuideState>();
  final _sideKey = GlobalKey<TvSideListState>();
  bool _sideOpen = false;
  void _step(int by) {
    _poke();
    _guideKey.currentState?.step(by);
  }

  String get _playingId => _going?.id ?? (item.titleKey.startsWith('live:') ? item.titleKey.substring(5) : '');

  @override
  Widget build(BuildContext context) {
    if (_inPip) return Scaffold(backgroundColor: Colors.black, body: _video());
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    if (item.live && portrait) {
      // portrait live TV: the picture on top, every channel underneath
      return PopScope(
        canPop: !locked,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && locked) _showUnlock();
        },
        child: Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Column(children: [
            AspectRatio(aspectRatio: 16 / 9, child: ColoredBox(color: Colors.black, child: _stage(context, portrait: true))),
            const SizedBox(height: 8),
            Expanded(child: IgnorePointer(ignoring: locked, child: AnimatedOpacity(opacity: locked ? 0.35 : 1, duration: const Duration(milliseconds: 200), child: LiveGuide(key: _guideKey, playingId: _playingId, onPick: _switch, playingFocus: _guide, initialGroup: item.liveGroup)))),
          ]),
        ),
      ),
      );
    }
    return PopScope(
      canPop: !locked && !_sideOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_sideOpen) return _sideKey.currentState?.close();
        if (locked) _showUnlock();
      },
      child: Scaffold(backgroundColor: Colors.black, body: _keys(_stage(context))),
    );
  }

  /// Remote-friendly Volume & 150% Audio Boost dialog (works with TV D-pad ←/→, OK, and mouse/touch).
  Future<void> _volumeDialog() async {
    hideT?.cancel();
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          void apply(double v) {
            _setVol(v, showFlash: false);
            setModal(() {});
          }

          final boosted = _vol > 100;
          final activeColor = boosted ? amber : AppTheme.accent;
          final presets = <double>[25, 50, 100, if (!kIsWeb) 125, if (!kIsWeb) 150];
          return Focus(
            onKeyEvent: (_, e) {
              if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
              final k = e.logicalKey;
              if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract) {
                apply(_vol - 10);
                return KeyEventResult.handled;
              }
              if (k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.add || k == LogicalKeyboardKey.numpadAdd) {
                apply(_vol + 10);
                return KeyEventResult.handled;
              }
              if (k == LogicalKeyboardKey.keyM) {
                _toggleMute();
                setModal(() {});
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: AlertDialog(
              backgroundColor: const Color(0xF514141A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
              ),
              contentPadding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              content: SizedBox(
                width: 360,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(_volIcon, color: _vol <= 0 ? Colors.white54 : activeColor, size: 26),
                        const SizedBox(width: 10),
                        Text(t('Volume', 'ভলিউম'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const Spacer(),
                        if (boosted)
                          Container(
                            margin: const EdgeInsets.only(right: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(color: amber.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(6), border: Border.all(color: amber.withValues(alpha: 0.6))),
                            child: Text(t('BOOST', 'বুস্ট'), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: amber)),
                          ),
                        Text(
                          '${_vol.round()}%',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: _vol <= 0 ? Colors.white54 : (boosted ? amber : Colors.white),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SliderTheme(
                      data: SliderTheme.of(ctx).copyWith(
                        trackHeight: 6,
                        activeTrackColor: activeColor,
                        thumbColor: Colors.white,
                        inactiveTrackColor: Colors.white12,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                      ),
                      child: Slider(
                        min: 0,
                        max: _maxVol,
                        divisions: (_maxVol / 5).round(),
                        value: _vol.clamp(0.0, _maxVol),
                        onChanged: apply,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                            onPressed: () {
                              _toggleMute();
                              setModal(() {});
                            },
                            icon: Icon(_vol <= 0 ? Icons.volume_up_rounded : Icons.volume_off_rounded, size: 18),
                            label: Text(_vol <= 0 ? t('Unmute', 'আনমিউট') : t('Mute', 'মিউট'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white12,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                            onPressed: () => apply(_vol - 10),
                            child: const Text('− 10%', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            autofocus: true,
                            style: FilledButton.styleFrom(
                              backgroundColor: activeColor,
                              foregroundColor: boosted ? Colors.black : Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                            onPressed: () => apply(_vol + 10),
                            child: const Text('+ 10%', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final preset in presets)
                          ChoiceChip(
                            label: Text(
                              preset > 100 ? '${preset.round()}% ⚡' : '${preset.round()}%',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: (_vol - preset).abs() < 1
                                    ? (preset > 100 ? Colors.black : Colors.white)
                                    : (preset > 100 ? amber : Colors.white70),
                              ),
                            ),
                            selected: (_vol - preset).abs() < 1,
                            selectedColor: preset > 100 ? amber : AppTheme.accent,
                            backgroundColor: Colors.white10,
                            side: BorderSide(color: preset > 100 ? amber.withValues(alpha: 0.45) : Colors.white12),
                            showCheckmark: false,
                            onSelected: (_) => apply(preset),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      kIsWeb
                          ? t('Use ← / → or buttons to adjust', '← / → বা বাটন দিয়ে ভলিউম কমান-বাড়ান')
                          : t('Use ← / → or buttons · up to 150% Boost', '← / → বা বাটন দিয়ে বদলান · ১৫০% পর্যন্ত বুস্ট'),
                      style: const TextStyle(fontSize: 11.5, color: Colors.white54),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    _poke();
  }

  /// Inline PC volume control (Mute button + horizontal Slider + % readout, supports up to 150% boost).
  Widget _pcVolumeControl({bool compact = false}) {
    final boosted = _vol > 100;
    final activeColor = boosted ? amber : Colors.white;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10, vertical: compact ? 3 : 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () {
              _toggleMute();
              _poke();
            },
            child: Tooltip(
              message: t('Mute / Unmute (M)', 'মিউট / আনমিউট (M)'),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(_volIcon, size: 20, color: _vol <= 0 ? Colors.white54 : activeColor),
              ),
            ),
          ),
          SizedBox(
            width: compact ? 84 : 104,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3.5,
                activeTrackColor: boosted ? amber : AppTheme.accent,
                inactiveTrackColor: Colors.white24,
                thumbColor: Colors.white,
                overlayShape: SliderComponentShape.noOverlay,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              ),
              child: Slider(
                min: 0,
                max: _maxVol,
                value: _vol.clamp(0.0, _maxVol),
                onChangeStart: (_) => hideT?.cancel(),
                onChanged: (v) => _setVol(v, showFlash: false),
                onChangeEnd: (_) => _poke(),
              ),
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 38,
            child: Text(
              '${_vol.round()}%',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: _vol <= 0 ? Colors.white54 : (boosted ? amber : Colors.white70),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// TV, live, controls hidden: ↑ ↓ (CH+ CH−) change the channel at once with the category's channels at the side,
  /// ← → show that list and then change its category, OK opens the guide. True = the key was for this.
  bool _sideKeys(LogicalKeyboardKey k, {required bool repeat}) {
    final side = _sideKey.currentState;
    if (side == null || (ui && !side.isOpen)) return false;
    final up = k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.channelDown;
    final down = k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.channelUp;
    final left = k == LogicalKeyboardKey.arrowLeft, right = k == LogicalKeyboardKey.arrowRight;
    final ok = k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter;
    if (up || down || left || right || ok) _me.requestFocus(); // the controls had faded with a button in focus
    if (up || down) {
      side.move(down ? 1 : -1, repeat: repeat);
    } else if (repeat && (left || right || ok)) {
      return true; // one press, one category
    } else if (left || right) {
      side.tab(right ? 1 : -1);
    } else if (ok && side.isOpen) {
      side.ok();
    } else if (ok) {
      _poke();
      _focusLater(_guide);
    } else if (side.isOpen && k == LogicalKeyboardKey.escape) {
      side.close();
    } else {
      return false;
    }
    return true;
  }

  /// keyboard (PC) and TV remote: Space / Enter / OK play-pause, ← → 10 s, Esc back;
  /// PC: ↑ ↓ volume (films), + − / PgUp PgDn volume, M mute, mouse wheel volume, F full screen;
  /// live TV while the controls show (remote and keyboard alike): ↑ to the option row, ↓ ← → to the categories and channels
  Widget _keys(Widget child) => Focus(
        focusNode: _me,
        autofocus: true,
        onKeyEvent: (_, e) {
          if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
          // typing in the channel search box: keys are letters, not player shortcuts
          if (FocusManager.instance.primaryFocus?.context?.widget is EditableText) {
            _poke();
            if (e.logicalKey == LogicalKeyboardKey.escape) {
              _me.requestFocus();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          }
          final k = e.logicalKey;
          if (_sideKeys(k, repeat: e is KeyRepeatEvent)) return KeyEventResult.handled;
          // the remote's CH+ / CH−
          if (item.live && (k == LogicalKeyboardKey.channelUp || k == LogicalKeyboardKey.channelDown)) {
            _step(k == LogicalKeyboardKey.channelUp ? 1 : -1);
            return KeyEventResult.handled;
          }
          final arrow = k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown;
          final ok = k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter;
          final wasUp = ui;
          if (ok && !wasUp && _skipShown) {
            _skipIntro();
            return KeyEventResult.handled;
          }
          if (arrow || ok) _poke();
          // the remote is on a button / channel: let it move and press there
          final primary = FocusManager.instance.primaryFocus;
          if (primary != _me) {
            if (!wasUp) {
              _me.requestFocus(); // controls had faded: start again from the picture
              return KeyEventResult.handled;
            }
            // Deterministic remote moves around the option row (bottom right) and the Back button (top left)
            final opts = _optNodes;
            final optIdx = primary == null ? -1 : opts.indexOf(primary);
            if (optIdx >= 0) {
              if (k == LogicalKeyboardKey.arrowRight) {
                if (optIdx + 1 < opts.length) opts[optIdx + 1].requestFocus();
                return KeyEventResult.handled;
              }
              if (k == LogicalKeyboardKey.arrowLeft) {
                if (optIdx > 0) {
                  opts[optIdx - 1].requestFocus();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored; // live: on to the channel search box
              }
              if (k == LogicalKeyboardKey.arrowUp) {
                _top.requestFocus();
                return KeyEventResult.handled;
              }
              if (k == LogicalKeyboardKey.arrowDown) {
                if (item.live) {
                  _focusLater(_guide);
                } else {
                  _me.requestFocus();
                }
                return KeyEventResult.handled;
              }
            }
            if (primary == _top && k == LogicalKeyboardKey.arrowRight) {
              _topSleep.requestFocus();
              return KeyEventResult.handled;
            }
            if (primary == _topSleep && k == LogicalKeyboardKey.arrowLeft) {
              _top.requestFocus();
              return KeyEventResult.handled;
            }
            if (primary == _top || primary == _topSleep) {
              if (k == LogicalKeyboardKey.arrowDown) {
                if (opts.isNotEmpty) {
                  opts.first.requestFocus();
                } else if (item.live) {
                  _focusLater(_guide);
                } else {
                  _me.requestFocus();
                }
                return KeyEventResult.handled;
              }
              if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight || k == LogicalKeyboardKey.arrowUp) return KeyEventResult.handled;
            }
            // Esc / Backspace on a channel or button: back to the picture (not out of the player)
            if (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.backspace || k == LogicalKeyboardKey.goBack) {
              _me.requestFocus();
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          }
          if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.mediaPlayPause || ok) {
            if (e is KeyDownEvent) player.playOrPause();
          } else if (k == LogicalKeyboardKey.keyM && isDesktop) {
            if (e is KeyDownEvent) _toggleMute();
          } else if (isDesktop && (k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.pageDown || k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.add || k == LogicalKeyboardKey.numpadAdd || k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract)) {
            // PC volume keys (live TV uses the arrows for the channels)
            final up = k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.add || k == LogicalKeyboardKey.numpadAdd;
            _stepVol(up ? 10 : -10);
          } else if (item.live && arrow) {
            // PC keyboard works like the TV remote here
            // live TV has nothing to skip: the arrows go to the channels (↑ to the top buttons)
            if (k == LogicalKeyboardKey.arrowUp) {
              _focusLater(isDesktop ? _top : _topVol); // TV: the option row just above the channels
            } else {
              _focusLater(_guide);
            }
          } else if (k == LogicalKeyboardKey.arrowLeft) {
            _jump(-10);
          } else if (k == LogicalKeyboardKey.arrowRight) {
            _jump(10);
          } else if ((k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) && isDesktop) {
            _stepVol(k == LogicalKeyboardKey.arrowUp ? 10 : -10);
          } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
            // films on TV: ↑ (or ↓ once the controls are showing) lands on Quality in the option row
            // (bottom right; ← Volume, → Audio/Subs · Fit). A first ↓ only shows the controls.
            if (k == LogicalKeyboardKey.arrowUp || wasUp) _focusLater(isDesktop ? _top : (item.live ? _topVol : _topQual));
          } else if (k == LogicalKeyboardKey.keyF && isDesktop) {
            if (e is KeyDownEvent) _fullScreen();
          } else if (k == LogicalKeyboardKey.escape) {
            if (full) {
              _fullScreen(false);
            } else {
              Navigator.maybePop(context);
            }
          } else {
            return KeyEventResult.ignored;
          }
          _poke();
          return KeyEventResult.handled;
        },
        child: child,
      );

  /// focus a control once the faded-in controls are built and can take it
  void _focusLater(FocusNode n) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && n.context != null && n.canRequestFocus) n.requestFocus();
      });

  /// PC bottom bar: a full-width seek bar, then ⟲10 ▶ 10⟳, time & volume on the left,
  /// speed · quality · audio & subtitles · full screen on the right
  Widget _pcBar(double p, bool hasNext) {
    final shown = drag != null ? (drag! * dur.inSeconds).round() : pos.inSeconds;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _withMarks(
        SliderTheme(
          data: SliderTheme.of(context).copyWith(trackHeight: 4, activeTrackColor: AppTheme.accent, thumbColor: Colors.white, inactiveTrackColor: Colors.white24, overlayShape: SliderComponentShape.noOverlay, thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7)),
          child: Slider(
            value: p.clamp(0.0, 1.0),
            onChangeStart: (_) => hideT?.cancel(),
            onChanged: (v) => setState(() => drag = v),
            onChangeEnd: (v) {
              player.seek(Duration(milliseconds: (v * dur.inMilliseconds).round()));
              setState(() => drag = null);
              _poke();
            },
          ),
        ), 7),
        const SizedBox(height: 10),
        Row(children: [
          IconButton(tooltip: t('Back 10 s', '১০ সে পিছনে'), icon: const Icon(Icons.replay_10_rounded, size: 28), onPressed: () => _jump(-10)),
          const SizedBox(width: 6),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () {
                player.playOrPause();
                _poke();
              },
              child: SizedBox(width: 56, height: 56, child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 34, color: Colors.black)),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(tooltip: t('Forward 10 s', '১০ সে সামনে'), icon: const Icon(Icons.forward_10_rounded, size: 28), onPressed: () => _jump(10)),
          const SizedBox(width: 14),
          Text('${fmtTime(shown)} / ${fmtTime(dur.inSeconds)}$_chapName', style: const TextStyle(fontSize: 14, color: Colors.white70, fontFeatures: [FontFeature.tabularFigures()])),
          const SizedBox(width: 14),
          _pcVolumeControl(),
          const Spacer(),
          _PcButton(label: '${rate == rate.roundToDouble() ? rate.round() : rate}×', tooltip: t('Speed', 'স্পিড'), onTap: _speed),
          _PcButton(icon: Icons.hd_outlined, label: qualityOf(item.file) ?? t('Quality', 'কোয়ালিটি'), onTap: _quality),
          _PcButton(icon: Icons.audiotrack_rounded, label: t('Audio', 'অডিও'), onTap: _audioTracks),
          _PcButton(icon: Icons.subtitles_outlined, label: t('Subtitles', 'সাবটাইটেল'), onTap: _subTracks),
          if (_chapters.length >= 2) _PcButton(icon: Icons.list_rounded, label: t('Chapters', 'চ্যাপ্টার'), onTap: _chapterSheet),
          const SizedBox(width: 8),
          _PcButton(icon: fill ? Icons.fit_screen_rounded : Icons.aspect_ratio_rounded, label: _modeNames[mode], tooltip: t('Picture size: Fit, Crop, Stretch, 16:9, 4:3', 'ছবির মাপ'), onTap: _nextMode),
          if (hasNext)
            _PcButton(
              icon: Icons.skip_next_rounded,
              label: t('Next', 'পরের পর্ব'),
              onTap: () {
                final n = item.next?.call();
                if (n != null) {
                  _save();
                  _open(n);
                }
              },
            ),
          if (_otherPlayer != null) _PcButton(icon: Icons.open_in_new_rounded, label: _otherPlayer!.name, tooltip: t('Continue in ${_otherPlayer!.name}', '${_otherPlayer!.name}-এ চালান'), onTap: _handOver),
          _PcButton(icon: full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded, tooltip: t('Full screen (F)', 'পুরো স্ক্রিন (F)'), onTap: () => _fullScreen()),
        ]),
      ]),
    );
  }

  /// Volume · Quality · Audio/Subs · Picture size (· full screen): one row, bottom right.
  /// TV / phone use the remote-friendly buttons (focus ring), PC live TV the PC controls.
  /// live TV on a phone or tablet held sideways: small controls, so the picture stays free
  bool _compactLive(bool portrait) => item.live && !portrait && _touch;

  /// ♥ for the channel on screen
  Widget _favButton() {
    final c = Engine.channels.value.where((x) => x.id == _playingId).firstOrNull;
    if (c == null) return const SizedBox.shrink();
    final on = (Engine.prefs.getStringList('live:favs') ?? const []).contains(liveKey(c));
    return _TvTopButton(
      icon: on ? Icons.favorite_rounded : Icons.favorite_border_rounded,
      color: on ? const Color(0xFFF43F5E) : Colors.white,
      tooltip: t('Favourite', 'পছন্দের'),
      onTap: () {
        _guideKey.currentState?.toggleFav(c);
        _poke();
        setState(() {});
      },
    );
  }

  /// [icons]: pictures only, no words next to them
  List<Widget> _optionButtons({required bool portrait, bool icons = false}) {
    if (isDesktop) {
      return [
        _pcVolumeControl(compact: true),
        _PcButton(
          icon: fill ? Icons.fit_screen_rounded : Icons.aspect_ratio_rounded,
          label: _modeNames[mode],
          tooltip: t('Picture size', 'ছবির মাপ'),
          onTap: _nextMode,
        ),
        if (_otherPlayer != null)
          _PcButton(icon: Icons.open_in_new_rounded, label: _otherPlayer!.name, tooltip: t('Watch in ${_otherPlayer!.name}', '${_otherPlayer!.name}-এ দেখুন'), onTap: _handOver),
        _PcButton(
          icon: full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
          tooltip: t('Full screen (F)', 'পুরো স্ক্রিন (F)'),
          onTap: () => _fullScreen(),
        ),
      ];
    }
    return [
      _TvTopButton(
        focusNode: _topVol,
        icon: _volIcon,
        label: icons ? null : '${_vol.round()}%',
        color: _vol <= 0 ? Colors.white54 : (_vol > 100 ? amber : Colors.white),
        tooltip: t('Volume', 'ভলিউম'),
        onTap: _volumeDialog,
      ),
      if (!item.live)
        _TvTopButton(
          focusNode: _topSpeed,
          icon: Icons.speed_rounded,
          label: '${rate == rate.roundToDouble() ? rate.round() : rate}×',
          tooltip: t('Speed', 'স্পিড'),
          onTap: _speed,
        ),
      if (!item.live)
        _TvTopButton(
          focusNode: _topQual,
          icon: Icons.hd_outlined,
          label: qualityOf(item.file) ?? t('Quality', 'কোয়ালিটি'),
          tooltip: t('Quality', 'কোয়ালিটি'),
          onTap: _quality,
        ),
      if (_audioShown) _TvTopButton(
        focusNode: _topAudio,
        icon: Icons.audiotrack_rounded,
        label: Engine.tv ? t('Audio', 'অডিও') : null,
        tooltip: t('Audio', 'অডিও'),
        onTap: _audioTracks,
      ),
      if (_subsShown) _TvTopButton(
        focusNode: _topSubs,
        icon: Icons.subtitles_outlined,
        label: Engine.tv ? t('Subtitles', 'সাবটাইটেল') : null,
        tooltip: t('Subtitles', 'সাবটাইটেল'),
        onTap: _subTracks,
      ),
      if (_chapters.length >= 2)
        _TvTopButton(
          focusNode: _topChap,
          icon: Icons.list_rounded,
          label: Engine.tv ? t('Chapters', 'চ্যাপ্টার') : null,
          tooltip: t('Chapters', 'চ্যাপ্টার'),
          onTap: _chapterSheet,
        ),
      _TvTopButton(
        focusNode: _topFit,
        icon: fill ? Icons.fit_screen_rounded : Icons.aspect_ratio_rounded,
        label: icons ? null : _modeNames[mode],
        tooltip: t('Picture size', 'ছবির মাপ'),
        onTap: _nextMode,
      ),
      if (_touch && !item.live)
        _TvTopButton(
          icon: Icons.screen_rotation_rounded,
          tooltip: _portraitVideo ? t('Turn sideways', 'আড়াআড়ি করুন') : t('Turn upright', 'খাড়া করুন'),
          onTap: () {
            _orientSet = true;
            _setPortraitVideo(!_portraitVideo);
            _poke();
          },
        ),
      if (_touch && item.live && !portrait)
        _TvTopButton(
          icon: Icons.fullscreen_exit_rounded,
          tooltip: t('Exit full screen', 'ছোট স্ক্রিন'),
          onTap: () => _toggleLiveFull(false),
        ),
    ];
  }

  Widget _stage(BuildContext context, {bool portrait = false}) {
    final p = drag ?? (dur.inMilliseconds > 0 ? pos.inMilliseconds / dur.inMilliseconds : 0.0);
    final hasNext = item.next != null;
    // the round Play / Pause button is on screen (it then also shows the loading ring)
    final centerShown = ui && !locked && (!isDesktop || item.live);
    final compact = _compactLive(portrait);
    final stage = Stack(fit: StackFit.expand, children: [
        _video(),
        // gestures: tap = controls, double-tap a side = jump (PC: move the mouse = controls,
        // click = play / pause, double-click = full screen, scroll wheel = volume)
        if (isDesktop)
          MouseRegion(
            cursor: ui ? SystemMouseCursors.basic : SystemMouseCursors.none,
            onHover: (_) => _poke(),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                player.playOrPause();
                _poke();
              },
              onDoubleTap: () => _fullScreen(),
              // hold the mouse on the subtitles and drag them up or down (#120)
              onLongPressStart: (d) => _liftStart(d.localPosition, context.size?.height ?? 0),
              onLongPressMoveUpdate: (d) => _liftMove(d.localPosition, context.size?.height ?? 0),
              onLongPressEnd: (_) => _liftEnd(),
              onLongPressCancel: _liftEnd,
            ),
          )
        else if (locked)
          GestureDetector(behavior: HitTestBehavior.opaque, onTap: _showUnlock)
        else
          LayoutBuilder(builder: (context, box) {
            Widget side(bool left) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _toggleUi,
                  onDoubleTap: () => _jump(left ? -10 : 10),
                  onVerticalDragStart: _touch ? (_) => _swipeBegin(left) : null,
                  onVerticalDragUpdate: _touch ? (d) => _swipeMove(left, d, box.maxHeight) : null,
                  onVerticalDragEnd: _touch ? (_) => _swipeEnd(left) : null,
                  onVerticalDragCancel: _touch ? () => _swipeEnd(left) : null,
                  // press and hold the subtitles, then drag them up or down (#120)
                  onLongPressStart: (d) => _liftStart(d.localPosition, box.maxHeight),
                  onLongPressMoveUpdate: (d) => _liftMove(d.localPosition, box.maxHeight),
                  onLongPressEnd: (_) => _liftEnd(),
                  onLongPressCancel: _liftEnd,
                );
            return Row(children: [Expanded(child: side(true)), Expanded(child: side(false))]);
          }),
        if (_fast)
          const IgnorePointer(
            child: Align(
              alignment: Alignment(0, -0.94),
              child: DecoratedBox(
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.all(Radius.circular(20))),
                child: Padding(padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4), child: Text('2× ▶▶', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800))),
              ),
            ),
          ),
        // loading ring: in the middle of the picture while the controls are hidden; while they show,
        // it takes the Play / Pause button's place (so the two never sit on top of each other)
        if (!centerShown)
          ValueListenableBuilder<bool>(
            valueListenable: _bufferingVN,
            builder: (_, isBuf, __) => isBuf ? const Center(child: IgnorePointer(child: LoaderRing(size: 72))) : const SizedBox.shrink(),
          ),
        if (flash != null)
          Align(
            alignment: Alignment(0, compact ? -0.62 : -0.45), // above the buttons in the middle
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(20)),
              child: Text(flash!, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ),
        if (_err != null)
          SafeArea(
            child: Align(
              alignment: const Alignment(0, -0.72),
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 520),
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  decoration: BoxDecoration(
                    color: const Color(0xEE14141E),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFF43F5E).withValues(alpha: 0.55)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.error_rounded, color: Color(0xFFF43F5E), size: 20),
                    const SizedBox(width: 10),
                    Flexible(child: Text(_err!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                  ]),
                ),
              ),
            ),
          ),
        if (_skipShown && !locked)
          Align(
            alignment: Alignment.bottomRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 28, bottom: 130),
              child: FilledButton.icon(
                focusNode: _skipNode,
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14)),
                onPressed: _skipIntro,
                icon: const Icon(Icons.skip_next_rounded),
                label: Text(_skipLabel, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ),
          ),
        if (Engine.tv && item.live && !portrait && !locked)
          TvSideList(
            key: _sideKey,
            tabs: () => _guideKey.currentState?.tabs ?? const [''],
            tab: () => _guideKey.currentState?.openTab ?? '',
            listOf: (g) => _guideKey.currentState?.channelsOf(g) ?? const [],
            playingId: _playingId,
            isFav: (c) => _guideKey.currentState?.isFav(c) ?? false,
            onPick: (c, g) {
              _guideKey.currentState?.openGroup(g); // the category it was picked in is the one the viewer is in now
              _switch(c, quiet: true);
            },
            onOpen: (v) => setState(() => _sideOpen = v),
          ),
        AnimatedOpacity(
          opacity: ui && !locked ? 1 : 0,
          duration: const Duration(milliseconds: 220),
          child: ExcludeFocus(
            excluding: !ui || locked,
            child: IgnorePointer(
              ignoring: !ui || locked,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black87, Colors.transparent, Colors.transparent, Colors.black87], stops: [0, 0.25, 0.65, 1]),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Column(children: [
                      // top: only Back · title · LIVE (+ phone-only PiP / lock). Everything you change while
                      // watching sits in one row at the bottom right, where the remote reaches it.
                      Row(children: [
                        _TvTopButton(
                          focusNode: _top,
                          icon: Icons.arrow_back_rounded,
                          tooltip: t('Back', 'ফিরুন'),
                          onTap: () => Navigator.pop(context),
                        ),
                        const SizedBox(width: 6),
                        Expanded(child: Text(_going?.name ?? item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                        if (Engine.tv)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Text(
                              item.live
                                  ? t('While hidden: ↑ ↓ change channel  ·  OK menu', 'লুকানো থাকলে: ↑ ↓ চ্যানেল বদল  ·  OK মেনু')
                                  : t('↓ Options  ·  ← → 10 s  ·  OK Play/Pause', '↓ অপশন  ·  ← → ১০ সে.  ·  OK প্লে/পজ'),
                              style: const TextStyle(fontSize: 11.5, color: Colors.white60, fontWeight: FontWeight.w600),
                            ),
                          ),
                        if (item.live)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(6)),
                            child: const Text('LIVE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                          ),
                        if (compact) ...[const SizedBox(width: 4), _favButton(), ..._optionButtons(portrait: false, icons: true)],
                        SleepBuilder(
                          builder: (_) => _TvTopButton(
                            focusNode: _topSleep,
                            icon: SleepTimer.on ? Icons.bedtime_rounded : Icons.bedtime_outlined,
                            label: sleepShort(),
                            tooltip: t('Sleep timer', 'স্লিপ টাইমার'),
                            onTap: _sleepMenu,
                          ),
                        ),
                        if (_pipOk)
                          _TvTopButton(
                            icon: Icons.picture_in_picture_alt_rounded,
                            tooltip: t('Picture-in-picture', 'ছোট উইন্ডো (PiP)'),
                            onTap: _enterPip,
                          ),
                        if (_touch)
                          _TvTopButton(
                            icon: Icons.lock_outline_rounded,
                            tooltip: t('Lock screen', 'স্ক্রিন লক'),
                            onTap: _lock,
                          ),
                      ]),
                      const Spacer(),
                      if (!isDesktop || item.live)
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          if (!item.live)
                            _Round(icon: Icons.replay_10_rounded, size: 34, onTap: () {
                              _jump(-10);
                              _poke();
                            })
                          else
                            _Round(icon: Icons.skip_previous_rounded, size: compact ? 26 : 34, tooltip: t('Previous channel', 'আগের চ্যানেল'), onTap: () => _step(-1)),
                          const SizedBox(width: 36),
                          ValueListenableBuilder<bool>(
                            valueListenable: _bufferingVN,
                            builder: (_, isBuf, __) => isBuf
                                // same footprint as the round button, so nothing jumps when it switches
                                ? SizedBox(width: compact ? 58 : 74, height: compact ? 58 : 74, child: Center(child: IgnorePointer(child: LoaderRing(size: compact ? 56 : 72))))
                                : _Round(icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: compact ? 38 : 54, onTap: () {
                                    player.playOrPause();
                                    _poke();
                                  }),
                          ),
                          const SizedBox(width: 36),
                          if (!item.live)
                            _Round(icon: Icons.forward_10_rounded, size: 34, onTap: () {
                              _jump(10);
                              _poke();
                            })
                          else
                            _Round(icon: Icons.skip_next_rounded, size: compact ? 26 : 34, tooltip: t('Next channel', 'পরের চ্যানেল'), onTap: () => _step(1)),
                        ]),
                      const Spacer(),
                      // portrait live TV on phones: the options + one-tap rotate to landscape full screen
                      if (item.live && portrait)
                        Row(children: [
                          const Spacer(),
                          ..._optionButtons(portrait: true),
                          if (_touch)
                            IconButton(
                              tooltip: t('Full screen', 'পুরো স্ক্রিন'),
                              icon: const Icon(Icons.fullscreen_rounded, size: 28),
                              onPressed: () => _toggleLiveFull(true),
                            ),
                        ]),
                      // landscape live TV: categories + channels, see-through, over the bottom of the picture;
                      // the options sit on the search-box row, right side
                      if (item.live && !portrait)
                        LiveGuide(
                          key: _guideKey,
                          playingId: _playingId,
                          onPick: _switch,
                          strip: true,
                          compact: compact,
                          onTouch: _poke,
                          playingFocus: _guide,
                          initialGroup: item.liveGroup,
                          trailing: compact ? null : Row(mainAxisSize: MainAxisSize.min, children: _optionButtons(portrait: false)),
                        ),
                      if (!item.live && isDesktop) _pcBar(p, hasNext),
                      if (!item.live && !isDesktop) ...[
                        Align(
                          alignment: Alignment.centerRight,
                          // a narrow (upright) phone: a second line, so Fit and the last buttons stay on screen (#120)
                          child: Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, children: _optionButtons(portrait: false)),
                        ),
                        const SizedBox(height: 4),
                        Row(children: [
                          Text('${fmtTime(drag != null ? (drag! * dur.inSeconds).round() : pos.inSeconds)}${MediaQuery.of(context).size.width >= 600 ? _chapName : ''}', style: const TextStyle(fontSize: 13, fontFeatures: [FontFeature.tabularFigures()])),
                          Expanded(
                            child: ExcludeFocus(
                              excluding: Engine.tv,
                              child: _withMarks(SliderTheme(
                                data: SliderTheme.of(context).copyWith(trackHeight: 3.5, activeTrackColor: AppTheme.accent, thumbColor: AppTheme.accent, inactiveTrackColor: Colors.white24, overlayShape: SliderComponentShape.noOverlay),
                                child: Slider(
                                  value: p.clamp(0.0, 1.0),
                                  onChangeStart: (_) => hideT?.cancel(),
                                  onChanged: (v) => setState(() => drag = v),
                                  onChangeEnd: (v) {
                                    player.seek(Duration(milliseconds: (v * dur.inMilliseconds).round()));
                                    setState(() => drag = null);
                                    _poke();
                                  },
                                ),
                              ), 10),
                            ),
                          ),
                          Text(fmtTime(dur.inSeconds), style: const TextStyle(fontSize: 13, color: Colors.white70)),
                          if (hasNext)
                            TextButton.icon(
                              onPressed: () {
                                final n = item.next?.call();
                                if (n != null) {
                                  _save();
                                  _open(n);
                                }
                              },
                              icon: const Icon(Icons.skip_next_rounded, color: Colors.white),
                              label: Text(t('Next', 'পরের পর্ব'), style: const TextStyle(color: Colors.white)),
                            ),
                        ]),
                      ],
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
        // locked: a tap shows this for 3 s; nothing else reacts to touch
        if (locked && unlockShown)
          SafeArea(
            child: Align(
              alignment: const Alignment(0, 0.75),
              child: Material(
                color: Colors.black.withValues(alpha: 0.7),
                shape: const StadiumBorder(side: BorderSide(color: Colors.white24)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: _unlock,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.lock_open_rounded, size: 22),
                      const SizedBox(width: 10),
                      Text(t('Tap to unlock', 'আনলক করতে চাপুন'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]);
    if (!isDesktop) return stage;
    return Listener(
      onPointerSignal: (signal) {
        if (signal is PointerScrollEvent && signal.scrollDelta.dy != 0) {
          _stepVol(signal.scrollDelta.dy < 0 ? 5 : -5);
          _poke();
        }
      },
      child: stage,
    );
  }
}

/// Top-bar action button with crystal-clear Netflix/Google TV white focus ring,
/// smooth scale feedback, and reliable D-Pad OK/Select activation.
class _TvTopButton extends StatefulWidget {
  const _TvTopButton({
    this.focusNode,
    required this.icon,
    this.label,
    this.color = Colors.white,
    this.tooltip,
    required this.onTap,
  });

  final FocusNode? focusNode;
  final IconData icon;
  final String? label;
  final Color color;
  final String? tooltip;
  final VoidCallback onTap;

  @override
  State<_TvTopButton> createState() => _TvTopButtonState();
}

class _TvTopButtonState extends State<_TvTopButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final child = Focus(
      focusNode: widget.focusNode,
      onFocusChange: (f) {
        if (mounted && _focused != f) setState(() => _focused = f);
      },
      onKeyEvent: (_, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        final k = e.logicalKey;
        if (k == LogicalKeyboardKey.select ||
            k == LogicalKeyboardKey.enter ||
            k == LogicalKeyboardKey.numpadEnter ||
            k == LogicalKeyboardKey.space) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: AnimatedScale(
        scale: _focused ? 1.08 : 1.0,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeOut,
        child: Material(
          color: _focused ? Colors.white.withValues(alpha: 0.24) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(12),
            onTap: widget.onTap,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: widget.label == null ? 9 : 11, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: _focused ? Colors.white : Colors.transparent,
                  width: 2.0,
                ),
                boxShadow: _focused
                    ? [BoxShadow(color: Colors.white.withValues(alpha: 0.28), blurRadius: 10, spreadRadius: 0)]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.icon, size: 22, color: _focused ? Colors.white : widget.color),
                  if (widget.label != null) ...[
                    const SizedBox(width: 6),
                    Text(
                      widget.label!,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: _focused ? Colors.white : widget.color,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: widget.tooltip == null ? child : Tooltip(message: widget.tooltip!, child: child),
    );
  }
}

/// PC: dark rounded button with an icon and/or a label (like the Janala app on a PC)
class _PcButton extends StatelessWidget {
  const _PcButton({this.icon, this.label, required this.onTap, this.tooltip});
  final IconData? icon;
  final String? label, tooltip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final b = Material(
      color: Colors.white.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: label == null ? 12 : 16, vertical: 11),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) Icon(icon, size: 20, color: Colors.white),
            if (icon != null && label != null) const SizedBox(width: 8),
            if (label != null) Text(label!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          ]),
        ),
      ),
    );
    return Padding(padding: const EdgeInsets.only(left: 8), child: tooltip == null ? b : Tooltip(message: tooltip!, child: b));
  }
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.size, required this.onTap, this.tooltip});
  final String? tooltip;
  final IconData icon;
  final double size;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkResponse(
        canRequestFocus: !Engine.tv,
        onTap: onTap,
        radius: size,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: 0.35)),
          child: Icon(icon, size: size, color: Colors.white, semanticLabel: tooltip),
        ),
      );
}

/// in the Audio & subtitles sheet: subtitle timing (−0.5 s / +0.5 s, kept per video) and size (all videos).
/// Plain buttons in a row, so a TV remote reaches them with ← → and touch / mouse just tap.
class _SubTuning extends StatefulWidget {
  const _SubTuning({required this.progressKey, required this.set, required this.lift, required this.onLift, required this.onStyle});
  final VoidCallback onStyle;
  final String progressKey;
  final Future<void> Function(String, String) set;
  final double lift;
  final void Function(double) onLift;
  @override
  State<_SubTuning> createState() => _SubTuningState();
}

class _SubTuningState extends State<_SubTuning> {
  late double delay = LocalVideos.subDelay(widget.progressKey);
  late double scale = LocalVideos.subScale;
  late double lift = widget.lift;

  void _lift(double v) {
    setState(() => lift = v);
    widget.onLift(v);
  }

  void _delay(double v) {
    setState(() => delay = double.parse(v.clamp(-30.0, 30.0).toStringAsFixed(1)));
    LocalVideos.setSubDelay(widget.progressKey, delay);
    widget.set('sub-delay', delay.toStringAsFixed(2));
  }

  void _scale(double v) {
    setState(() => scale = double.parse(v.clamp(0.6, 2.2).toStringAsFixed(1)));
    LocalVideos.subScale = scale;
    widget.set('sub-scale', scale.toStringAsFixed(2));
    widget.onStyle();
  }

  late int color = LocalVideos.subColor;
  void _color(int i) {
    setState(() => color = i);
    LocalVideos.subColor = i;
    final c = kSubColors[i] & 0xFFFFFF;
    widget.set('sub-color', '#${c.toRadixString(16).padLeft(6, '0')}'); // when mpv draws the subtitles itself
    widget.onStyle();
  }

  Widget _btn(String label, VoidCallback onTap, {String? tip}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Tooltip(
          message: tip ?? label,
          child: OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(52, 40),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              side: const BorderSide(color: Colors.white24),
              foregroundColor: Colors.white,
            ),
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final d = delay == 0 ? '0.0s' : '${delay > 0 ? '+' : ''}${delay.toStringAsFixed(1)}s';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(t('Subtitle timing', 'সাবটাইটেলের সময়'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
        Text(t('Words come too early? Press +. Too late? Press −.', 'লেখা আগে আসে? + চাপুন। পরে আসে? − চাপুন।'),
            style: const TextStyle(color: Colors.white38, fontSize: 12)),
        const SizedBox(height: 6),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 6, children: [
          _btn('−0.5', () => _delay(delay - 0.5), tip: t('Subtitle earlier', 'সাবটাইটেল আগে')),
          Container(
            constraints: const BoxConstraints(minWidth: 64),
            alignment: Alignment.center,
            child: Text(bnNum(d), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          _btn('+0.5', () => _delay(delay + 0.5), tip: t('Subtitle later', 'সাবটাইটেল পরে')),
          if (delay != 0) _btn(t('Reset', 'আগের মতো'), () => _delay(0)),
        ]),
        const SizedBox(height: 12),
        Text(t('Subtitle size', 'সাবটাইটেলের মাপ'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 6, children: [
          _btn('A−', () => _scale(scale - 0.1), tip: t('Smaller', 'ছোট')),
          Container(
            constraints: const BoxConstraints(minWidth: 64),
            alignment: Alignment.center,
            child: Text('${bnNum((scale * 100).round())}%', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          _btn('A+', () => _scale(scale + 0.1), tip: t('Bigger', 'বড়')),
        ]),
        const SizedBox(height: 12),
        // subtitle colour (#127), for every video
        Text(t('Subtitle colour', 'সাবটাইটেলের রং'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(runSpacing: 6, children: [
          for (var i = 0; i < kSubColors.length; i++)
            _btn('${i == color ? '✓ ' : ''}${t(kSubColorNames[i].$1, kSubColorNames[i].$2)}', () => _color(i)),
        ]),
        const SizedBox(height: 12),
        // with the remote (or mouse): the same as pressing and dragging the subtitles on the picture (#120)
        Text(t('Subtitle position', 'সাবটাইটেলের জায়গা'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
        Text(t('Or press and hold the subtitles and drag them', 'অথবা সাবটাইটেল চেপে ধরে টেনে সরান'), style: const TextStyle(color: Colors.white38, fontSize: 12)),
        const SizedBox(height: 6),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, runSpacing: 6, children: [
          _btn('▼', () => _lift(liftStep(lift, false)), tip: t('Lower', 'নিচে')),
          Container(
            constraints: const BoxConstraints(minWidth: 64),
            alignment: Alignment.center,
            child: Text(lift == 0 ? t('Bottom', 'নিচে') : '+${bnNum((lift * 100).round())}%', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          _btn('▲', () => _lift(liftStep(lift, true)), tip: t('Higher', 'উপরে')),
          if (lift != 0) _btn(t('Reset', 'আগের মতো'), () => _lift(0)),
        ]),
      ]),
    );
  }
}

/// chapter marks on the seek bar (plan 12)
class _MarksPainter extends CustomPainter {
  _MarksPainter(this.at, this.inset);
  final List<double> at;
  final double inset;
  @override
  void paint(Canvas c, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.8);
    final w = size.width - inset * 2;
    for (final f in at) {
      if (f <= 0 || f >= 1) continue;
      final x = inset + w * f;
      c.drawRect(Rect.fromLTWH(x - 1, size.height / 2 - 4, 2, 8), paint);
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) => old.at != at || old.inset != inset;
}
