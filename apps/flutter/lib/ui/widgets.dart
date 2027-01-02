/// Pieces every screen uses: poster cards, rows, the loader ring, the scan status strip.
library;

import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';

import '../core/catalog.dart';
import '../engine/engine.dart';
import '../engine/new_episodes.dart';
import 'app.dart';
import '../features/local/data/local_videos.dart';
import '../features/local/presentation/screens/local_videos_screen.dart';
import '../features/catalog/presentation/screens/title_screen.dart';

/// Something you can tap on a phone, click on a PC, or pick with the TV remote's arrows + OK:
/// shows a white ring while the remote is on it and scrolls itself into view.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.onTap, required this.child, this.radius = 10, this.autofocus = false, this.ringInside = false, this.focusNode});
  final VoidCallback onTap;
  final FocusNode? focusNode;
  final Widget child;
  final double radius;
  final bool autofocus;
  /// draw the ring on the child's edge (cards in a tight row) instead of around it
  final bool ringInside;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool lit = false;
  @override
  Widget build(BuildContext context) {
    final ring = BoxDecoration(
      borderRadius: BorderRadius.circular(widget.radius),
      border: Border.all(color: lit ? Colors.white : Colors.transparent, width: 3),
    );
    return FocusableActionDetector(
      autofocus: widget.autofocus,
      focusNode: widget.focusNode,
      mouseCursor: SystemMouseCursors.click,
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
      },
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
      onShowFocusHighlight: (v) {
        if (!mounted) return;
        setState(() => lit = v);
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: widget.ringInside
            ? Container(foregroundDecoration: ring, child: widget.child)
            : Container(padding: const EdgeInsets.all(3), decoration: ring, child: widget.child),
      ),
    );
  }
}

/// Turning brand ring with the logo in the middle (same as the current app).
class LoaderRing extends StatefulWidget {
  const LoaderRing({super.key, this.size = 72});
  final double size;
  @override
  State<LoaderRing> createState() => _LoaderRingState();
}

class _LoaderRingState extends State<LoaderRing> with SingleTickerProviderStateMixin {
  late final c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: Stack(alignment: Alignment.center, children: [
        Container(decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white10, width: 4))),
        RotationTransition(
          turns: c,
          child: CustomPaint(size: Size.square(s), painter: _Arc()),
        ),
        ClipRRect(borderRadius: BorderRadius.circular(s * 0.14), child: Image.asset('assets/icon.png', width: s * 0.5, height: s * 0.5)),
      ]),
    );
  }
}

class _Arc extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(2, 2, size.width - 4, size.height - 4);
    canvas.drawArc(
      r,
      -1.57,
      1.9,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..shader = const SweepGradient(colors: [brand, amber]).createShader(r),
    );
  }

  @override
  bool shouldRepaint(_) => false;
}

/// "4K / FHD / HD / SD / CAM"
String? qualityLabel(Title t) {
  if (t.tags.contains('CAM') && t.sources.every((s) => s.tags.contains('CAM'))) return 'CAM';
  return switch (t.quality) { '2160p' => '4K', '1080p' => 'FHD', '720p' => 'HD', null => null, _ => 'SD' };
}

/// A poster that tries the next guess when one doesn't load (DhakaFlix a_AL_.jpg, poster.jpg …).
class Poster extends StatefulWidget {
  const Poster({super.key, required this.title, this.fit = BoxFit.cover});
  final Title title;
  final BoxFit fit;
  @override
  State<Poster> createState() => _PosterState();
}

class _PosterState extends State<Poster> {
  int i = 0;
  String? _lastPoster;
  bool _listening = false;

  static final _tmdbPosterRe = RegExp(r'/t/p/(w342|w500|w780|original)/');
  List<String> get urls {
    final tv = Engine.tv || AppState.tv;
    final raw = [if (widget.title.poster != null) widget.title.poster!, ...widget.title.posterCandidates];
    if (!tv) return raw;
    return [for (final u in raw) u.contains('image.tmdb.org/t/p/') ? u.replaceFirst(_tmdbPosterRe, '/t/p/w185/') : u];
  }

  void _syncListener() {
    final need = widget.title.poster == null;
    if (need && !_listening) {
      Engine.changed.addListener(_onMeta);
      _listening = true;
    } else if (!need && _listening) {
      Engine.changed.removeListener(_onMeta);
      _listening = false;
    }
  }

  void _onMeta() {
    if (!mounted) return;
    if (widget.title.poster != _lastPoster && widget.title.poster != null) {
      _lastPoster = widget.title.poster;
      _syncListener();
      setState(() => i = 0);
    }
  }

  @override
  void initState() {
    super.initState();
    _lastPoster = widget.title.poster;
    _syncListener();
  }

  @override
  void didUpdateWidget(covariant Poster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title.key != widget.title.key || widget.title.poster != _lastPoster) {
      i = 0;
      _lastPoster = widget.title.poster;
      _syncListener();
    }
  }

  @override
  void dispose() {
    if (_listening) Engine.changed.removeListener(_onMeta);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = urls;
    if (i >= l.length) return _Placeholder(widget.title);
    return CachedNetworkImage(
      key: ValueKey(l[i]),
      imageUrl: l[i],
      fit: widget.fit,
      filterQuality: FilterQuality.low,
      fadeInDuration: Duration.zero,
      fadeOutDuration: Duration.zero,
      memCacheWidth: (Engine.tv || AppState.tv) ? 185 : 260,
      placeholder: (_, __) => _Placeholder(widget.title),
      errorWidget: (_, __, ___) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => i++);
        });
        return _Placeholder(widget.title);
      },
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder(this.tt);
  final Title tt;
  @override
  Widget build(BuildContext context) {
    final hue = (tt.key.hashCode % 360).abs().toDouble();
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [HSLColor.fromAHSL(1, hue, .45, .28).toColor(), HSLColor.fromAHSL(1, (hue + 40) % 360, .5, .12).toColor()]),
      ),
      padding: const EdgeInsets.all(10),
      alignment: Alignment.bottomLeft,
      child: Text(tt.name, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, height: 1.15)),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
        decoration: BoxDecoration(color: color ?? Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(5)),
        child: Text(text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.3)),
      );
}

void openTitle(BuildContext context, Title t) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => TitlePage(titleKey: t.key, initial: t)));

/// A poster card: tap opens the title.
class TitleCard extends StatelessWidget {
  const TitleCard(this.title, {super.key, this.width = 118, this.showProgress = false, this.news, this.onRemove});
  final Title title;

  /// what is new, instead of "NEW": "New S2 E5"
  final String? news;
  final double width;
  final bool showProgress;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final tt = title;
    Engine.wantMeta(tt);
    final q = qualityLabel(tt);
    final isNew = tt.addedAt != null && DateTime.now().millisecondsSinceEpoch - tt.addedAt! < 7 * 86400000;
    final frac = showProgress ? Progress.fraction(tt.key) : null;
    final accent = AppTheme.accent;
    final year = tt.year ?? tt.meta?.year;
    final r = tt.meta?.rating;
    final rating = r != null && r > 0 ? r : null;
    return RepaintBoundary(
      child: SizedBox(
      width: width,
      child: Pressable(
        onTap: () => openTitle(context, tt),
        ringInside: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(fit: StackFit.expand, children: [
                Poster(title: tt),
                Positioned(
                  top: 5,
                  left: 5,
                  right: 5,
                  child: Row(children: [
                    if (news != null) Tag(news!, color: accent) else if (isNew) Tag(t('NEW', 'নতুন'), color: accent),
                    const Spacer(),
                    if (onRemove != null && !AppState.tv)
                      Tooltip(
                        message: t('Remove', 'সরান'),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: onRemove,
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.72),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white24),
                              ),
                              alignment: Alignment.center,
                              child: const Icon(Icons.close_rounded, size: 15, color: Colors.white),
                            ),
                          ),
                        ),
                      )
                    else if (q != null)
                      Tag(q, color: q == 'CAM' ? const Color(0xFFB45309) : null),
                  ]),
                ),
                // release year (and IMDb rating) on a soft dark fade at the bottom of the poster
                if (year != null || rating != null)
                  Positioned(left: 0, right: 0, bottom: 0, child: _YearStrip(year: year, rating: rating, lift: frac != null)),
                if (frac != null)
                  Positioned(left: 0, right: 0, bottom: 0, child: LinearProgressIndicator(value: frac, minHeight: 3.5, color: accent, backgroundColor: Colors.black54)),
              ]),
            ),
          ),
        ]),
      ),
    ),
    );
  }
}

/// Bottom of a poster card: "2017" in a frosted pill + "★ 8.4", over a dark fade so it reads on any poster.
/// Plain gradient + text (no blur), so it stays cheap on 2 GB TV boxes.
class _YearStrip extends StatelessWidget {
  const _YearStrip({required this.year, required this.rating, required this.lift});
  final int? year;
  final double? rating;
  final bool lift; // a progress bar sits under it

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0xB3000000), Color(0xE6000000)],
            stops: [0, 0.55, 1],
          ),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(6, 18, 6, lift ? 8 : 5),
          child: Row(children: [
            if (year != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.28), width: 0.8),
                ),
                child: Text(bnNum(year!), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: 0.4, height: 1.2)),
              ),
            const Spacer(),
            if (rating != null) ...[
              const Icon(Icons.star_rounded, size: 12.5, color: Color(0xFFF5C518)),
              const SizedBox(width: 2),
              Text(bnNum(rating!.toStringAsFixed(1)), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, height: 1.2)),
            ],
          ]),
        ),
      );
}

/// A titled horizontal row of cards.
class ShelfView extends StatelessWidget {
  const ShelfView({super.key, required this.shelf, this.onAll, this.onRemove});
  final Shelf shelf;
  final VoidCallback? onAll;
  final void Function(Title)? onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: AppState.tv || onAll == null ? 18 : 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Expanded(child: Text(t(shelf.title, shelf.titleBn), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            if (onAll != null)
              Pressable(
                onTap: onAll!,
                radius: 8,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: AppState.tv ? 2 : 11), // phones: easy to tap
                  child: Row(children: [
                  Text(t('See all', 'সব দেখুন'), style: const TextStyle(fontSize: 13, color: Colors.white60)),
                  const Icon(Icons.chevron_right, size: 18, color: Colors.white60),
                  ]),
                ),
              ),
          ]),
        ),
        SizedBox(height: AppState.tv || onAll == null ? 10 : 0),
        SizedBox(
          height: 118 * 1.5,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: shelf.items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) => TitleCard(
              shelf.items[i],
              showProgress: shelf.id == 'continue',
              news: shelf.id == 'new-episodes' ? NewEpisodes.label(shelf.items[i].key) : null,
              onRemove: onRemove == null ? null : () => onRemove!(shelf.items[i]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// "Checking servers 12/40" / "Looking for new movies…" — a slim strip under the top bar.
/// Auto-hides after 1 minute so long background scans stay quiet while content is already playable.
class StatusStrip extends StatefulWidget {
  const StatusStrip({super.key});
  @override
  State<StatusStrip> createState() => _StatusStripState();
}

class _StatusStripState extends State<StatusStrip> {
  static int? _busySinceMs;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    Engine.status.addListener(_syncTimer);
    _syncTimer();
  }

  @override
  void dispose() {
    Engine.status.removeListener(_syncTimer);
    _hideTimer?.cancel();
    super.dispose();
  }

  void _syncTimer() {
    final busy = Engine.status.value.busy;
    if (!busy) {
      _busySinceMs = null;
      _hideTimer?.cancel();
      _hideTimer = null;
      return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    _busySinceMs ??= now;
    final remaining = 60000 - (now - _busySinceMs!);
    if (remaining > 0 && _hideTimer == null) {
      _hideTimer = Timer(Duration(milliseconds: remaining), () {
        _hideTimer = null;
        if (mounted) setState(() {});
      });
    }
  }

  bool get _expired {
    final since = _busySinceMs;
    if (since == null) return false;
    return DateTime.now().millisecondsSinceEpoch - since >= 60000;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<EngineStatus>(
      valueListenable: Engine.status,
      builder: (_, s, __) {
        if (!s.busy || _expired) return const SizedBox.shrink();
        final text = s.phase == 'checking'
            ? t('Checking servers on your internet  ${s.done}/${s.total}', 'আপনার ইন্টারনেটে সার্ভার চেক হচ্ছে  ${bnNum(s.done)}/${bnNum(s.total)}')
            : t('Looking for new movies & series…  ${s.titles}', 'নতুন মুভি-সিরিজ খোঁজা হচ্ছে…  ${bnNum(s.titles)}');
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: bdGreen.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12), border: Border.all(color: bdGreen.withValues(alpha: 0.3))),
          child: Row(children: [
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2.4, color: bdGreen)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(text, style: const TextStyle(fontSize: 13, color: Color(0xFFBBF7D0), fontWeight: FontWeight.w600)),
                if (s.phase == 'checking' && Engine.autoRecheck.value)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      t('Keeping your server list up to date (at most every 6 hours). You can keep watching.', 'সার্ভারের তালিকা হালনাগাদ হচ্ছে (৬ ঘণ্টায় সর্বোচ্চ একবার)। দেখা চালিয়ে যেতে পারেন।'),
                      style: TextStyle(fontSize: 11.5, color: const Color(0xFFBBF7D0).withValues(alpha: 0.75)),
                    ),
                  ),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

/// The ♥ in a channel tile's corner: a small circle inside a bigger touch area, so a finger doesn't start the channel instead.
class FavCorner extends StatelessWidget {
  const FavCorner({super.key, required this.isFav, required this.onTap, this.area = 44, this.dot = 28, this.inset = 4});
  final bool isFav;
  final VoidCallback? onTap;

  /// the touch area, the circle in it, and the circle's distance from the corner
  final double area, dot, inset;

  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: area,
            height: area,
            alignment: Alignment.topRight,
            padding: EdgeInsets.only(top: inset, right: inset),
            child: Container(
              width: dot,
              height: dot,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: isFav ? const Color(0xFFE11D48) : Colors.black.withValues(alpha: 0.55), shape: BoxShape.circle),
              child: Icon(isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded, size: dot * 0.56, color: Colors.white),
            ),
          ),
        ),
      );
}

/// A grid of posters (Movies / Series / Search / See all).
class PosterGrid extends StatelessWidget {
  const PosterGrid({super.key, required this.items, this.controller, this.header});
  final List<Title> items;
  final ScrollController? controller;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      controller: controller,
      cacheExtent: AppState.tv ? 400 : 1400,
      slivers: [
        if (header != null) SliverToBoxAdapter(child: header),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 130, childAspectRatio: 2 / 3, crossAxisSpacing: 10, mainAxisSpacing: 12),
            delegate: SliverChildBuilderDelegate(
              (_, i) => TitleCard(items[i], key: ValueKey(items[i].key), width: double.infinity),
              childCount: items.length,
              addAutomaticKeepAlives: false,
            ),
          ),
        ),
      ],
    );
  }
}

/// An empty Home / Movies / Series page: loading while the saved lists open or servers are checked; "no server"
/// only once that has really ended with nothing.
class EmptyHint extends StatelessWidget {
  const EmptyHint({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Engine.waiting,
      builder: (_, __) {
        final saved = Engine.opening.value || Engine.building.value;
        final busy = saved || Engine.starting.value || Engine.status.value.busy;
        return Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (busy) const LoaderRing() else const Icon(Icons.wifi_find_rounded, size: 56, color: Colors.white38),
            const SizedBox(height: 18),
            Text(
              saved
                  ? t('Opening your movies…', 'আপনার মুভির তালিকা খোলা হচ্ছে…')
                  : busy
                  ? t('Finding the movie servers your internet can open…', 'আপনার ইন্টারনেটে কোন মুভি সার্ভার চলে, খোঁজা হচ্ছে…')
                  : t('No movie server answered on this internet. Janala works on BDIX internet (most home broadband in Bangladesh).',
                      'এই ইন্টারনেটে কোনো মুভি সার্ভার পাওয়া যায়নি। জানালা BDIX ইন্টারনেটে চলে (বাংলাদেশের বেশিরভাগ বাসার ব্রডব্যান্ড)।'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, height: 1.5),
            ),
            if (!busy) ...[
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: () => Engine.start(force: true), icon: const Icon(Icons.refresh), label: Text(t('Check again', 'আবার চেক করুন'))),
              if (LocalVideos.canPick) ...[
                const SizedBox(height: 22),
                // abroad / no BDIX: Janala still plays the viewer's own movies
                Text(t('Outside Bangladesh, or no BDIX here?', 'বাংলাদেশের বাইরে, বা এখানে BDIX নেই?'), style: const TextStyle(color: Colors.white54)),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => LocalVideosScreen.open(context),
                  icon: const Icon(Icons.video_file_rounded),
                  label: Text(t('Watch a video from this device', 'এই ডিভাইসের ভিডিও দেখুন')),
                ),
              ],
            ],
          ]),
        );
      },
    );
  }
}
