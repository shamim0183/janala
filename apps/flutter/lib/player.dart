import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'core.dart';
import 'widgets.dart';

class PlayItem {
  final String title, url, key;
  final List<Sub> subs;
  final Map<String, dynamic>? meta;
  final Future<PlayItem?> Function()? next;
  final bool live;
  const PlayItem({required this.title, required this.url, required this.key, this.subs = const [], this.meta, this.next, this.live = false});
}

/// mpv-based player: MKV / HEVC / any audio, embedded + online subtitles.
/// Remote: OK = play/pause · ←/→ = 10 s · ↑/↓ = controls (live: channel) · Back = hide controls, then leave.
class PlayerScreen extends StatefulWidget {
  const PlayerScreen({super.key, required this.item, this.channels, this.channelIndex = 0});
  final PlayItem item;
  final List<Meta>? channels;
  final int channelIndex;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  final player = Player(configuration: const PlayerConfiguration(bufferSize: 48 * 1024 * 1024));
  late final vc = VideoController(player);
  late PlayItem item = widget.item;
  late int ch = widget.channelIndex;
  final root = FocusNode();
  final playBtn = FocusNode();
  final subs = <StreamSubscription>[];
  Duration pos = Duration.zero, dur = Duration.zero;
  bool playing = false, buffering = true, osd = true;
  String? flash;
  Timer? hideT, flashT, saveT;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (!App.tv) SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    subs.addAll([
      player.stream.position.listen((p) {
        final tick = p.inSeconds != pos.inSeconds;
        pos = p;
        if (tick && (osd || flash != null) && mounted) setState(() {});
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
    ]);
    _open(item);
    saveT = Timer.periodic(const Duration(seconds: 15), (_) => _save());
    WidgetsBinding.instance.addPostFrameCallback((_) => _poke(focusButtons: true));
  }

  @override
  void dispose() {
    _save();
    Future.microtask(() => App.changed.value++);
    for (final s in subs) {
      s.cancel();
    }
    hideT?.cancel();
    flashT?.cancel();
    saveT?.cancel();
    player.dispose();
    root.dispose();
    playBtn.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    if (!App.tv) SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  Future<void> _open(PlayItem it) async {
    setState(() {
      item = it;
      pos = Duration.zero;
      dur = Duration.zero;
      buffering = true;
    });
    await player.open(Media(it.url));
    if (it.live) return;
    final p = Progress.pos(it.key);
    if (p <= 5) return;
    var d = player.state.duration;
    if (d <= Duration.zero) {
      d = await player.stream.duration.firstWhere((x) => x > Duration.zero).timeout(const Duration(seconds: 20), onTimeout: () => Duration.zero);
    }
    if (d > Duration.zero && mounted) await player.seek(Duration(seconds: p));
  }

  void _save() {
    if (!item.live && dur > Duration.zero) Progress.save(item.key, pos.inSeconds, dur.inSeconds, item.meta);
  }

  Future<void> _ended() async {
    if (item.live) return;
    _save();
    final n = await item.next?.call();
    if (!mounted) return;
    if (n == null) {
      Navigator.of(context).pop();
      return;
    }
    _flash(t('Next episode', 'পরের পর্ব'));
    await _open(n);
  }

  Future<void> _next() async {
    if (item.next == null) return;
    _save();
    _flash(t('Loading next episode…', 'পরের পর্ব আসছে…'));
    final n = await item.next!.call();
    if (!mounted) return;
    if (n == null) {
      _flash(t('Next episode has no working link', 'পরের পর্বের লিংক চলছে না'));
      return;
    }
    await _open(n);
  }

  Future<void> _channel(int d) async {
    final list = widget.channels;
    if (list == null || list.isEmpty) return;
    ch = (ch + d) % list.length;
    final c = list[ch];
    _flash(c.name);
    final s = (await Api.streams('tv', c.id)).where((x) => x.url != null).toList();
    if (!mounted || list[ch].id != c.id) return;
    if (s.isEmpty) {
      _flash(t('${c.name}: not available', '${c.name}: চলছে না'));
      return;
    }
    await _open(PlayItem(title: c.name, url: s.first.url!, key: c.id, live: true));
  }

  void _seek(int s) {
    if (item.live) return;
    var to = pos + Duration(seconds: s);
    if (to < Duration.zero) to = Duration.zero;
    if (dur > Duration.zero && to > dur) to = dur;
    player.seek(to);
    _flash('${s > 0 ? '+' : '−'}${s.abs()}s');
  }

  void _flash(String s) {
    flashT?.cancel();
    setState(() => flash = s);
    flashT = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => flash = null);
    });
  }

  void _poke({bool focusButtons = false}) {
    hideT?.cancel();
    if (!osd) setState(() => osd = true);
    if (focusButtons && App.tv) playBtn.requestFocus();
    hideT = Timer(const Duration(seconds: 4), _hide);
  }

  void _hide() {
    if (!mounted) return;
    hideT?.cancel();
    // a track dialog is open on top: keep the controls until it closes
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) {
      hideT = Timer(const Duration(seconds: 4), _hide);
      return;
    }
    setState(() => osd = false);
    root.requestFocus();
  }

  bool _is(LogicalKeyboardKey k, List<LogicalKeyboardKey> ks) => ks.contains(k);

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (_is(k, [LogicalKeyboardKey.mediaPlayPause, LogicalKeyboardKey.mediaPlay, LogicalKeyboardKey.mediaPause])) {
      player.playOrPause();
      _poke();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaFastForward) {
      _seek(30);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaRewind) {
      _seek(-30);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.channelUp || k == LogicalKeyboardKey.channelDown) {
      _channel(k == LogicalKeyboardKey.channelUp ? -1 : 1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaTrackNext) {
      _next();
      return KeyEventResult.handled;
    }
    // controls on screen: the remote moves between the buttons
    if (osd) {
      _poke();
      return KeyEventResult.ignored;
    }
    if (_is(k, [LogicalKeyboardKey.select, LogicalKeyboardKey.enter, LogicalKeyboardKey.numpadEnter, LogicalKeyboardKey.space, LogicalKeyboardKey.gameButtonA])) {
      if (!item.live) player.playOrPause();
      _poke(focusButtons: true);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      _seek(k == LogicalKeyboardKey.arrowLeft ? -10 : 10);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      if (item.live && widget.channels != null) {
        _channel(k == LogicalKeyboardKey.arrowUp ? -1 : 1);
      } else {
        _poke(focusButtons: true);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  String _label(List<String?> parts, String fallback) {
    final s = parts.whereType<String>().where((x) => x.isNotEmpty).join(' · ');
    return s.isEmpty ? fallback : s;
  }

  Future<void> _pick(bool audio) async {
    hideT?.cancel();
    final tr = player.state.tracks;
    final opts = <(String, VoidCallback)>[];
    if (audio) {
      final a = tr.audio.where((x) => x.id != 'auto' && x.id != 'no').toList();
      for (var i = 0; i < a.length; i++) {
        final x = a[i];
        opts.add((_label([x.title, x.language], t('Track ${i + 1}', 'ট্র্যাক ${i + 1}')), () => player.setAudioTrack(x)));
      }
      if (opts.length < 2) {
        _flash(t('Only one audio track', 'একটাই অডিও ট্র্যাক'));
        _poke();
        return;
      }
    } else {
      opts.add((t('Off', 'বন্ধ'), () => player.setSubtitleTrack(SubtitleTrack.no())));
      final s = tr.subtitle.where((x) => x.id != 'auto' && x.id != 'no').toList();
      for (var i = 0; i < s.length; i++) {
        final x = s[i];
        opts.add((_label([x.title, x.language], t('Subtitle ${i + 1}', 'সাবটাইটেল ${i + 1}')), () => player.setSubtitleTrack(x)));
      }
      for (final x in item.subs) {
        opts.add(('${_label([x.lang], 'Subtitle')} (online)', () => player.setSubtitleTrack(SubtitleTrack.uri(x.url, title: x.lang, language: x.lang))));
      }
      if (opts.length < 2) {
        _flash(t('No subtitles in this video', 'এই ভিডিওতে সাবটাইটেল নেই'));
        _poke();
        return;
      }
    }
    await showDialog<void>(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: const Color(0xF2101016),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440, maxHeight: 460),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(18), children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(audio ? t('Audio', 'অডিও') : t('Subtitles', 'সাবটাইটেল'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            ),
            for (var i = 0; i < opts.length; i++)
              TvTile(
                autofocus: i == 0,
                title: opts[i].$1,
                onTap: () {
                  opts[i].$2();
                  Navigator.of(c).pop();
                },
              ),
          ]),
        ),
      ),
    );
    if (mounted) _poke(focusButtons: true);
  }

  double get _frac => dur.inMilliseconds <= 0 ? 0 : (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0).toDouble();

  Widget _btn(IconData icon, String label, VoidCallback onTap, {FocusNode? node, bool big = false}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: TvFocus(
          focusNode: node,
          onTap: () {
            _poke();
            onTap();
          },
          builder: (c, f) => Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: big ? 64 : 52,
              height: big ? 64 : 52,
              decoration: BoxDecoration(shape: BoxShape.circle, color: f ? Colors.white : const Color(0x33FFFFFF)),
              child: Icon(icon, size: big ? 36 : 28, color: f ? Colors.black : Colors.white),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 86,
              child: Text(label,
                  textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: f ? Colors.white : Colors.white60)),
            ),
          ]),
        ),
      );

  Widget _osd() {
    final live = item.live;
    final surf = live && widget.channels != null;
    return Stack(children: [
      Positioned(
        left: 0,
        right: 0,
        top: 0,
        child: Container(
          padding: EdgeInsets.fromLTRB(App.tv ? 48 : 12, App.tv ? 32 : 12, App.tv ? 48 : 20, 40),
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xCC000000), Color(0x00000000)])),
          child: Row(children: [
            if (!App.tv) IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.arrow_back_rounded)),
            Expanded(child: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: App.tv ? 24 : 18, fontWeight: FontWeight.w700))),
            if (live)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(6)),
                child: const Text('LIVE', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
              ),
          ]),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Container(
          padding: EdgeInsets.fromLTRB(App.tv ? 48 : 20, 60, App.tv ? 48 : 20, App.tv ? 28 : 12),
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0xE6000000), Color(0x00000000)])),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!live)
              Row(children: [
                Text(fmt(pos.inSeconds), style: const TextStyle(fontSize: 14)),
                const SizedBox(width: 14),
                Expanded(
                  child: App.tv
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(value: _frac, minHeight: 5, color: accent, backgroundColor: Colors.white24),
                        )
                      : Slider(
                          value: _frac,
                          activeColor: accent,
                          onChanged: (v) {
                            player.seek(dur * v);
                            _poke();
                          },
                        ),
                ),
                const SizedBox(width: 14),
                Text(fmt(dur.inSeconds), style: const TextStyle(fontSize: 14)),
              ]),
            const SizedBox(height: 14),
            FittedBox(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (!live) _btn(Icons.replay_10_rounded, t('Back 10s', '১০ সে পিছনে'), () => _seek(-10)),
                if (surf) _btn(Icons.skip_previous_rounded, t('Prev channel', 'আগের চ্যানেল'), () => _channel(-1)),
                _btn(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, playing ? t('Pause', 'থামান') : t('Play', 'চালান'), () => player.playOrPause(),
                    node: playBtn, big: true),
                if (!live) _btn(Icons.forward_10_rounded, t('Forward 10s', '১০ সে সামনে'), () => _seek(10)),
                if (surf) _btn(Icons.skip_next_rounded, t('Next channel', 'পরের চ্যানেল'), () => _channel(1)),
                const SizedBox(width: 28),
                _btn(Icons.audiotrack_rounded, t('Audio', 'অডিও'), () => _pick(true)),
                _btn(Icons.subtitles_rounded, t('Subtitles', 'সাবটাইটেল'), () => _pick(false)),
                if (item.next != null) _btn(Icons.skip_next_rounded, t('Next episode', 'পরের পর্ব'), _next),
              ]),
            ),
          ]),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !osd || !App.tv,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _hide();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: root,
          autofocus: true,
          onKeyEvent: _key,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => osd ? _hide() : _poke(),
            onDoubleTapDown: (d) => _seek(d.localPosition.dx < MediaQuery.sizeOf(context).width / 2 ? -10 : 10),
            onDoubleTap: () {},
            child: Stack(fit: StackFit.expand, children: [
              Video(controller: vc, controls: NoVideoControls, fill: Colors.black),
              if (buffering) const Center(child: SizedBox(width: 56, height: 56, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3))),
              if (flash != null)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                    decoration: BoxDecoration(color: const Color(0xB3000000), borderRadius: BorderRadius.circular(30)),
                    child: Text(flash!, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  ),
                ),
              IgnorePointer(
                ignoring: !osd,
                child: AnimatedOpacity(opacity: osd ? 1 : 0, duration: const Duration(milliseconds: 160), child: _osd()),
              ),
              if (!osd && !item.live && flash != null && dur > Duration.zero)
                Positioned(left: 0, right: 0, bottom: 0, child: LinearProgressIndicator(value: _frac, minHeight: 4, color: accent, backgroundColor: Colors.white24)),
            ]),
          ),
        ),
      ),
    );
  }
}
