/// The player (mpv via media_kit): MKV / HEVC / AC3 / DTS, audio + subtitle tracks inside the file,
/// .srt next to it. Phone gestures: tap = controls, double-tap left/right = −10 / +10 s.
library;

import 'dart:async';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/parse.dart';
import '../core/types.dart';
import '../engine/engine.dart';
import 'app.dart';
import 'live_guide.dart';
import 'widgets.dart';

class PlayItem {
  final String title;
  final MediaFile file;
  final String titleKey;
  final bool live;
  final PlayItem? Function()? next;
  final VoidCallback? onStart;

  /// other copies of the same video (other qualities / servers) for the Quality menu
  final List<MediaFile> alternatives;
  const PlayItem({required this.title, required this.file, required this.titleKey, this.live = false, this.next, this.onStart, this.alternatives = const []});

  /// the same item playing another copy
  PlayItem withFile(MediaFile f) =>
      PlayItem(title: title, file: f, titleKey: titleKey, live: live, next: next, onStart: onStart, alternatives: [file, ...alternatives].where((x) => x.url != f.url).toList());
}

const _rank = {'2160p': 5, '1080p': 4, '720p': 3, '576p': 2, '480p': 1, '360p': 0};
String? qualityOf(MediaFile f) => f.quality ?? parseName(f.name.isNotEmpty ? f.name : Uri.decodeComponent(f.url.split('/').last)).quality;

/// the playing file and its copies, best quality first, each with a short label: "1080p · HEVC · 2.1 GB · host"
List<(MediaFile, String?, String)> versionsOf(PlayItem it) {
  final seen = <String>{};
  final all = [it.file, ...it.alternatives].where((f) => seen.add(f.url)).toList();
  final l = all.map((f) {
    final q = qualityOf(f);
    final host = Uri.tryParse(f.url)?.host ?? '';
    final hevc = RegExp(r'hevc|x265|h\.?265', caseSensitive: false).hasMatch(f.name);
    return (f, q, [q ?? 'Auto', if (hevc) 'HEVC', if (f.size != null && f.size! > 0) fmtSize(f.size), if (host.isNotEmpty) host].join(' · '));
  }).toList()
    ..sort((a, b) {
      final r = (_rank[b.$2] ?? -1) - (_rank[a.$2] ?? -1);
      return r != 0 ? r : (b.$1.size ?? 0) - (a.$1.size ?? 0);
    });
  return l;
}

const _external = {
  'mx': ['com.mxtech.videoplayer.pro', 'com.mxtech.videoplayer.ad'],
  'vlc': ['org.videolan.vlc'],
};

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
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlayerScreen(item: item)));
}

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.item});
  final PlayItem item;
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final player = Player(configuration: const PlayerConfiguration(bufferSize: 64 * 1024 * 1024, title: 'Janala'));
  late final vc = VideoController(player);
  late PlayItem item = widget.item;
  final subs = <StreamSubscription>[];
  Duration pos = Duration.zero, dur = Duration.zero;
  bool playing = false, buffering = true, ui = true, fill = false;
  String? flash;
  Timer? hideT, flashT, saveT;
  double? drag; // seek bar while dragging

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    // films: landscape; live TV: turn the phone either way (portrait shows the channels under the picture)
    SystemChrome.setPreferredOrientations(widget.item.live
        ? [DeviceOrientation.portraitUp, DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
        : [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    subs.addAll([
      player.stream.position.listen((p) {
        final tick = p.inSeconds != pos.inSeconds;
        pos = p;
        if (tick && mounted && ui) setState(() {});
      }),
      player.stream.duration.listen((d) {
        if (mounted) setState(() => dur = d);
      }),
      player.stream.playing.listen((v) {
        if (mounted) setState(() => playing = v);
      }),
      player.stream.buffering.listen((v) {
        if (mounted) setState(() => buffering = v);
      }),
      player.stream.completed.listen((c) {
        if (c) _ended();
      }),
      player.stream.error.listen((e) {
        if (mounted) toast(context, t('Could not play this copy', 'এই কপিটা চালানো গেল না'));
      }),
    ]);
    _open(item);
    saveT = Timer.periodic(const Duration(seconds: 10), (_) => _save());
    _poke();
  }

  @override
  void dispose() {
    _save();
    for (final s in subs) {
      s.cancel();
    }
    hideT?.cancel();
    flashT?.cancel();
    saveT?.cancel();
    player.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  Future<void> _open(PlayItem it, {Duration? at}) async {
    setState(() {
      item = it;
      pos = Duration.zero;
      dur = Duration.zero;
      buffering = true;
    });
    it.onStart?.call();
    await player.open(Media(it.file.url));
    // subtitles sitting next to the file
    if (it.file.subs.isNotEmpty) {
      await player.setSubtitleTrack(SubtitleTrack.uri(it.file.subs.first.url, title: it.file.subs.first.label));
    }
    if (it.live) return;
    final p = at != null ? at.inSeconds : Progress.pos(it.file.url);
    if (p <= 5) return;
    var d = player.state.duration;
    if (d <= Duration.zero) {
      d = await player.stream.duration.firstWhere((x) => x > Duration.zero).timeout(const Duration(seconds: 25), onTimeout: () => Duration.zero);
    }
    if (d > Duration.zero && mounted) {
      await player.seek(Duration(seconds: p));
      if (at == null) _flash(t('Continuing from ${fmtTime(p)}', '${fmtTime(p)} থেকে চলছে'));
    }
  }

  void _save() {
    if (!item.live && dur > Duration.zero) Progress.save(item.titleKey, item.file.url, pos.inSeconds, dur.inSeconds);
  }

  Future<void> _ended() async {
    if (item.live) return;
    _save();
    final n = item.next?.call();
    if (!mounted) return;
    if (n == null) {
      Navigator.of(context).pop();
    } else {
      _flash(t('Next episode', 'পরের পর্ব'));
      await _open(n);
    }
  }

  void _poke() {
    hideT?.cancel();
    if (!ui) setState(() => ui = true);
    hideT = Timer(const Duration(seconds: 4), () {
      if (mounted && playing) setState(() => ui = false);
    });
  }

  void _toggleUi() {
    if (ui) {
      setState(() => ui = false);
    } else {
      _poke();
    }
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

  Future<void> _tracks() async {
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
          if (audio.length > 1) ...[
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
              subtitle: Text(t('file next to the video', 'ভিডিওর পাশের ফাইল'), style: const TextStyle(color: Colors.white38)),
              onTap: () {
              player.setSubtitleTrack(SubtitleTrack.uri(s.url, title: s.label));
              Navigator.pop(context);
            },
            ),
        ]),
      ),
    );
    _poke();
  }

  static const _langNames = {'eng': 'English', 'en': 'English', 'hin': 'Hindi', 'hi': 'Hindi', 'ben': 'বাংলা', 'bn': 'বাংলা', 'tam': 'Tamil', 'tel': 'Telugu', 'kor': 'Korean', 'jpn': 'Japanese', 'spa': 'Spanish', 'ara': 'Arabic'};
  String _trackName(String? title, String? lang, String fallback) {
    final l = _langNames[lang?.toLowerCase()] ?? lang;
    final parts = [if (l != null && l.isNotEmpty) l, if (title != null && title.isNotEmpty && title != l) title];
    return parts.isEmpty ? fallback : parts.join(' · ');
  }

  /// live TV: switch to another channel without leaving the player
  Future<void> _switch(Channel c) async {
    final url = await Engine.channelUrl(c);
    if (!mounted) return;
    _open(PlayItem(title: c.name, file: MediaFile(url: url, name: c.name, format: 'hls'), titleKey: 'live:${c.id}', live: true));
    _poke();
  }

  String get _playingId => item.titleKey.startsWith('live:') ? item.titleKey.substring(5) : '';

  @override
  Widget build(BuildContext context) {
    final portrait = MediaQuery.orientationOf(context) == Orientation.portrait;
    if (item.live && portrait) {
      // portrait live TV: the picture on top, every channel underneath
      return Scaffold(
        backgroundColor: bg,
        body: SafeArea(
          child: Column(children: [
            AspectRatio(aspectRatio: 16 / 9, child: ColoredBox(color: Colors.black, child: _stage(context, portrait: true))),
            const SizedBox(height: 8),
            Expanded(child: LiveGuide(playingId: _playingId, onPick: _switch)),
          ]),
        ),
      );
    }
    return Scaffold(backgroundColor: Colors.black, body: _keys(_stage(context)));
  }

  /// keyboard (PC) and TV remote: Space / Enter play-pause, ← → 10 s, ↑ ↓ volume, Esc back
  Widget _keys(Widget child) => Focus(
        autofocus: true,
        onKeyEvent: (_, e) {
          if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
          final k = e.logicalKey;
          if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.mediaPlayPause || (k == LogicalKeyboardKey.enter && !ui)) {
            if (e is KeyDownEvent) player.playOrPause();
          } else if (k == LogicalKeyboardKey.arrowLeft) {
            _jump(-10);
          } else if (k == LogicalKeyboardKey.arrowRight) {
            _jump(10);
          } else if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
            final v = (player.state.volume + (k == LogicalKeyboardKey.arrowUp ? 10 : -10)).clamp(0.0, 100.0);
            player.setVolume(v);
            _flash('🔊 ${v.round()}%');
          } else if (k == LogicalKeyboardKey.escape) {
            Navigator.maybePop(context);
          } else {
            return KeyEventResult.ignored;
          }
          _poke();
          return KeyEventResult.handled;
        },
        child: child,
      );

  Widget _stage(BuildContext context, {bool portrait = false}) {
    final p = drag ?? (dur.inMilliseconds > 0 ? pos.inMilliseconds / dur.inMilliseconds : 0.0);
    final hasNext = item.next != null;
    return Stack(fit: StackFit.expand, children: [
        Video(controller: vc, controls: NoVideoControls, fit: fill ? BoxFit.cover : BoxFit.contain),
        // gestures: tap = controls, double-tap a side = jump
        Row(children: [
          Expanded(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _toggleUi, onDoubleTap: () => _jump(-10))),
          Expanded(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _toggleUi, onDoubleTap: () => _jump(10))),
        ]),
        if (buffering) const Center(child: IgnorePointer(child: LoaderRing(size: 72))),
        if (flash != null)
          Align(
            alignment: const Alignment(0, -0.45),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(20)),
              child: Text(flash!, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ),
        AnimatedOpacity(
          opacity: ui ? 1 : 0,
          duration: const Duration(milliseconds: 220),
          child: IgnorePointer(
            ignoring: !ui,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black87, Colors.transparent, Colors.transparent, Colors.black87], stops: [0, 0.25, 0.65, 1]),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Column(children: [
                    Row(children: [
                      IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
                      Expanded(child: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                      if (item.live)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: brand, borderRadius: BorderRadius.circular(6)),
                          child: const Text('LIVE', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12)),
                        ),
                      if (!item.live)
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 8)),
                          onPressed: _quality,
                          icon: const Icon(Icons.hd_outlined, size: 22),
                          label: Text(qualityOf(item.file) ?? t('Quality', 'কোয়ালিটি'), style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      IconButton(tooltip: t('Audio & subtitles', 'অডিও ও সাবটাইটেল'), icon: const Icon(Icons.subtitles_outlined), onPressed: _tracks),
                      IconButton(
                        tooltip: t('Fill screen', 'পুরো স্ক্রিন'),
                        icon: Icon(fill ? Icons.fit_screen_rounded : Icons.aspect_ratio_rounded),
                        onPressed: () {
              setState(() => fill = !fill);
              _poke();
            },
                      ),
                    ]),
                    const Spacer(),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (!item.live) _Round(icon: Icons.replay_10_rounded, size: 34, onTap: () {
              _jump(-10);
              _poke();
            }),
                      const SizedBox(width: 36),
                      _Round(icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 54, onTap: () {
              player.playOrPause();
              _poke();
            }),
                      const SizedBox(width: 36),
                      if (!item.live) _Round(icon: Icons.forward_10_rounded, size: 34, onTap: () {
              _jump(10);
              _poke();
            }),
                    ]),
                    const Spacer(),
                    // landscape live TV: categories + channels, see-through, over the bottom of the picture
                    if (item.live && !portrait)
                      LiveGuide(playingId: _playingId, onPick: _switch, strip: true, onTouch: _poke),
                    if (!item.live)
                      Row(children: [
                        Text(fmtTime(drag != null ? (drag! * dur.inSeconds).round() : pos.inSeconds), style: const TextStyle(fontSize: 13, fontFeatures: [FontFeature.tabularFigures()])),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(context).copyWith(trackHeight: 3.5, activeTrackColor: brand, thumbColor: brand, inactiveTrackColor: Colors.white24, overlayShape: SliderComponentShape.noOverlay),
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
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]);
  }
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.size, required this.onTap});
  final IconData icon;
  final double size;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkResponse(
        onTap: onTap,
        radius: size,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: 0.35)),
          child: Icon(icon, size: size, color: Colors.white),
        ),
      );
}
