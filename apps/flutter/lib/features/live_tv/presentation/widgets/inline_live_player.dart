/// Live TV's small player, like Normal Janala: a channel plays in a box at the top of the Live TV page and the
/// channel list stays under it (PC: a big picture with the channel's logo and name beside it, as in Normal). It grows only when the viewer asks (full-screen button, double-tap, OK on the
/// picture with the remote, or picking the channel that is already playing).
library;

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../../../../core/types.dart';
import '../../../../engine/bg_music.dart';
import '../../../../engine/sound_focus.dart';
import '../../../../engine/engine.dart';
import '../../../../engine/live_switch.dart';
import '../../../../engine/live_presence.dart';
import '../../../../engine/sleep_timer.dart';
import '../../../../ui/app.dart';
import '../../../../ui/sleep_ui.dart';
import '../../../playback/presentation/screens/player_screen.dart';

class InlineLivePlayer extends StatefulWidget {
  const InlineLivePlayer({super.key, required this.channel, required this.onFullScreen, required this.onClose, this.onCopy, this.logo, this.channelCount = 0});
  final Channel channel;

  /// the channel's own logo (not a playlist stamp), shown beside the picture on wide screens
  final String? logo;
  final int channelCount;
  final VoidCallback onFullScreen;
  final VoidCallback onClose;

  /// which server's copy plays now (it changes by itself when one stalls)
  final ValueChanged<Channel>? onCopy;

  @override
  State<InlineLivePlayer> createState() => _InlineLivePlayerState();
}

class _InlineLivePlayerState extends State<InlineLivePlayer> {
  final player = Player(
    configuration: PlayerConfiguration(
      bufferSize: (Engine.constrained ? 16 : 32) * 1024 * 1024,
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
  final subs = <StreamSubscription>[];
  late final AppLifecycleListener _life;
  final _box = FocusNode(debugLabel: 'live-inline');
  bool loading = true;
  bool failed = false;

  /// ✕, sound and full screen: gone 5 s after the last touch / mouse move, back with one tap. A TV remote needs them always.
  bool _buttons = true;
  Timer? _hide;
  bool switching = false; // on the way to another server's copy
  late final LiveWatch _watch;
  VoidCallback _sound = () {}; // a phone call pauses the picture
  bool muted = false;
  /// sound 0–100, remembered (Normal Janala's live player has the same bar)
  double vol = (Engine.prefs.getDouble('live-inline-vol') ?? 100).clamp(0, 100).toDouble();
  bool boxLit = false;
  int _seq = 0;

  /// on screen: the Live TV tab, with no big player over it
  bool get _onLiveTab => AppState.tab.value == 3 && PlayerScreen.open.value == 0;

  @override
  void initState() {
    super.initState();
    _hold();
    SleepTimer.add(this, plays: () => _onLiveTab && !failed, stop: () => widget.onClose());
    subs.addAll([
      // the theme music stays quiet exactly while this small player plays (paused on another tab → music may return)
      player.stream.playing.listen((v) => BgMusic.hold(this, v)),
      player.stream.buffering.listen((v) {
        if (!mounted || failed || (v == loading && (v || !switching))) return;
        setState(() {
          loading = v;
          if (!v) switching = false; // same picture size as before → no new width event to clear it
        });
      }),
      player.stream.width.listen((w) {
        if (!mounted || (w ?? 0) <= 0) return;
        final c = _watch.current;
        if (c != null) Engine.channelPlayed(c);
        if (loading || switching) setState(() => loading = switching = false);
      }),
    ]);
    // same as the big player: another server's copy when this one doesn't open or keeps stalling
    _watch = LiveWatch(
      player,
      play: (c) {
        if (!mounted) return;
        switching = true;
        _open(c);
      },
      gaveUp: _fail,
    );
    _sound = SoundFocus.follow(player.stream.playing, play: () => mounted && _onLiveTab && !failed ? player.play() : null, pause: player.pause);
    // another tab, or the app in the background: no sound from a picture nobody sees
    AppState.tab.addListener(_onTab);
    PlayerScreen.open.addListener(_onTab);
    _life = AppLifecycleListener(
      onHide: () => player.pause(),
      onShow: () {
        if (_onLiveTab && !failed) player.play();
      },
    );
    _pick();
  }

  /// background work (channel checks, scans) waits exactly while this picture is on screen
  void _hold() {
    final active = _onLiveTab && !failed;
    Engine.setPlaybackActive(active, this);
    if (active) {
      LivePresence.setActivity(kind: 'live', title: widget.channel.name, sub: widget.channel.category ?? '');
    } else if (PlayerScreen.open.value == 0) {
      LivePresence.clearActivity();
    }
  }

  void _fail() {
    if (!mounted) return;
    setState(() {
      failed = true;
      loading = switching = false;
    });
    _hold();
  }

  void _showButtons() {
    if (AppState.tv) return;
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _buttons = false);
    });
    if (!_buttons && mounted) setState(() => _buttons = true);
  }

  void _pick() {
    _showButtons();
    switching = false;
    _watch.picked(widget.channel);
    _hold();
    _open(widget.channel);
  }

  void _onTab() {
    _hold();
    if (_onLiveTab) {
      if (!failed) player.play();
    } else {
      player.pause();
    }
  }

  @override
  void didUpdateWidget(covariant InlineLivePlayer old) {
    super.didUpdateWidget(old);
    if (old.channel.id != widget.channel.id) _pick();
  }

  Future<void> _open(Channel c) async {
    final n = ++_seq;
    loading = true;
    failed = false;
    _hold();
    widget.onCopy?.call(c);
    if (n > 1) setState(() {}); // the first open runs from initState, before the first build
    try {
      // session tokens on live panels last minutes: always ask right before playing
      final url = await Engine.channelUrl(c);
      if (!mounted || n != _seq) return;
      await tuneMpvPlayer(player, live: true);
      if (!mounted || n != _seq) return;
      await player.open(Media(url), play: _onLiveTab);
      await player.setVolume(muted ? 0 : vol);
    } catch (_) {
      if (n == _seq) {
        _watch.stop();
        _fail();
      }
    }
  }

  void _toggleMute() {
    setState(() {
      muted = !muted;
      if (!muted && vol < 5) vol = 60; // unmuting a bar that was pulled to zero
    });
    player.setVolume(muted ? 0 : vol);
  }

  void _setVol(double v) {
    setState(() {
      vol = v;
      muted = v < 1;
    });
    player.setVolume(v);
    Engine.prefs.setDouble('live-inline-vol', v);
  }

  /// mute + sound bar (TV: the remote's own volume keys, so only mute)
  Widget _soundBar() {
    final icon = muted || vol < 1 ? Icons.volume_off_rounded : (vol < 50 ? Icons.volume_down_rounded : Icons.volume_up_rounded);
    final mute = _round(icon, muted ? t('Sound on', 'শব্দ চালু') : t('Mute', 'শব্দ বন্ধ'), _toggleMute);
    if (AppState.tv) return mute;
    return Container(
      padding: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        mute,
        SizedBox(
          width: 96,
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white24,
              thumbColor: Colors.white,
            ),
            child: Slider(value: muted ? 0 : vol, min: 0, max: 100, onChanged: _setVol),
          ),
        ),
        SizedBox(
          width: 36,
          child: Text('${(muted ? 0 : vol).round()}%', textAlign: TextAlign.right, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white70)),
        ),
      ]),
    );
  }

  @override
  void dispose() {
    _hide?.cancel();
    SleepTimer.remove(this);
    AppState.tab.removeListener(_onTab);
    PlayerScreen.open.removeListener(_onTab);
    _life.dispose();
    for (final s in subs) {
      s.cancel();
    }
    BgMusic.hold(this, false);
    _sound();
    _watch.dispose();
    Engine.setPlaybackActive(false, this);
    if (PlayerScreen.open.value == 0) LivePresence.clearActivity();
    player.dispose();
    _box.dispose();
    super.dispose();
  }

  Widget _round(IconData icon, String tip, VoidCallback onTap) => Tooltip(
        message: tip,
        child: Material(
          color: Colors.black54,
          shape: const CircleBorder(),
          child: IconButton(
            onPressed: onTap,
            icon: Icon(icon, color: Colors.white, size: 20),
            visualDensity: VisualDensity.compact,
            focusColor: Colors.white24,
          ),
        ),
      );

  Widget _fading(Widget child) {
    final on = _buttons || failed;
    return IgnorePointer(ignoring: !on, child: AnimatedOpacity(opacity: on ? 1 : 0, duration: const Duration(milliseconds: 200), child: child));
  }

  Widget _picture() {
    return FocusableActionDetector(
      focusNode: _box,
      mouseCursor: SystemMouseCursors.click,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.keyF): ActivateIntent(),
      },
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onFullScreen())},
      onShowFocusHighlight: (v) {
        if (mounted) setState(() => boxLit = v);
      },
      onFocusChange: (_) => _showButtons(),
      child: Listener(
        onPointerDown: (_) => _showButtons(),
        onPointerMove: (_) => _showButtons(),
        onPointerHover: (_) => _showButtons(),
        child: GestureDetector(
        onDoubleTap: widget.onFullScreen,
        child: Container(
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: boxLit ? Colors.white : Colors.white12, width: boxLit ? 3 : 1),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: ColoredBox(
              color: Colors.black,
              child: Stack(fit: StackFit.expand, children: [
                Video(controller: vc, controls: NoVideoControls, fit: BoxFit.contain),
                if (loading && !failed) const Center(child: SizedBox(width: 30, height: 30, child: CircularProgressIndicator(strokeWidth: 2.5, color: brand))),
                if (switching && !failed)
                  Align(
                    alignment: const Alignment(0, 0.45),
                    child: Text(t('Trying another server…', 'অন্য সার্ভারে চেষ্টা হচ্ছে…'), style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
                if (failed)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(
                          t('This channel is not playing right now', 'এই চ্যানেলটা এখন চলছে না'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _pick,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: Text(t('Try again', 'আবার চেষ্টা করুন')),
                          style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white),
                        ),
                      ]),
                    ),
                  ),
                Positioned(top: 4, right: 4, child: _fading(_round(Icons.close_rounded, t('Close', 'বন্ধ করুন'), widget.onClose))),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: _fading(Row(children: [
                    _soundBar(),
                    const SizedBox(width: 6),
                    _round(Icons.fullscreen_rounded, t('Full screen', 'ফুল স্ক্রিন'), widget.onFullScreen),
                  ])),
                ),
              ]),
            ),
          ),
        ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.sizeOf(context).height;
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth - 24;
      final wide = w >= 700;
      // phones: the full width; TV / PC / landscape: a box of about 40% of the screen height, details beside it
      // phones: the full width; PC / TV: a big picture of about 62% of the width (Normal Janala's layout),
      // never taller than about half the screen so the channels stay in view
      var pw = wide ? w * 0.62 : w;
      var h = pw * 9 / 16;
      final cap = screenH * (wide ? 0.52 : 0.36);
      if (h > cap) {
        h = cap;
        pw = h * 16 / 9;
      }
      final pic = SizedBox(width: pw, height: h, child: _picture());
      if (!wide) return Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 4), child: Center(child: pic));
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          pic,
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 6),
              Row(children: [
                Container(width: 9, height: 9, decoration: const BoxDecoration(color: brand, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text(t('NOW PLAYING', 'এখন চলছে'), style: const TextStyle(color: Colors.white54, fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
              ]),
              if (widget.logo != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: 112,
                  height: 64,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                  child: CachedNetworkImage(imageUrl: widget.logo!, fit: BoxFit.contain, errorWidget: (_, __, ___) => const Icon(Icons.live_tv_rounded, color: Colors.black38)),
                ),
              ],
              const SizedBox(height: 10),
              Text(widget.channel.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, height: 1.15)),
              const SizedBox(height: 4),
              Text(
                widget.channelCount > 0 ? t('Live TV · ${widget.channelCount} channels', 'লাইভ টিভি · ${widget.channelCount}টি চ্যানেল') : t('Live TV', 'লাইভ টিভি'),
                style: const TextStyle(color: Colors.white54, fontSize: 13.5),
              ),
              const SizedBox(height: 14),
              Wrap(spacing: 10, runSpacing: 10, children: [
                FilledButton.icon(
                  onPressed: widget.onFullScreen,
                  icon: const Icon(Icons.fullscreen_rounded),
                  label: Text(t('Full screen', 'ফুল স্ক্রিন')),
                  style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onClose,
                  icon: const Icon(Icons.stop_rounded),
                  label: Text(t('Stop', 'বন্ধ করুন')),
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                ),
                SleepBuilder(
                  builder: (context) => OutlinedButton.icon(
                    onPressed: () => pickSleep(context),
                    icon: const Icon(Icons.bedtime_outlined),
                    label: Text(sleepShort() ?? t('Sleep timer', 'স্লিপ টাইমার')),
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              Text(
                AppState.tv
                    ? t('OK on the picture or the button for full screen', 'ফুল স্ক্রিনের জন্য ছবিতে বা বোতামে OK চাপুন')
                    : t('Double-tap the picture for full screen', 'ফুল স্ক্রিনের জন্য ছবিতে দুইবার চাপুন'),
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ]),
          ),
        ]),
      );
    });
  }
}
