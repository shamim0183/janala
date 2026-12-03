import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'core.dart';
import 'detail.dart';
import 'live.dart';

Route<T> fade<T>(Widget w) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: const Duration(milliseconds: 150),
      pageBuilder: (_, __, ___) => w,
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    );

void openMeta(BuildContext context, List<Meta> list, int i) {
  final m = list[i];
  if (m.type == 'tv') {
    playLive(context, list, i);
  } else {
    Navigator.of(context).push(fade(DetailScreen(meta: m)));
  }
}

/// Anything the TV remote can land on: shows focus, OK/Enter/tap runs [onTap],
/// and the focused item scrolls to the middle of its row / list.
class TvFocus extends StatefulWidget {
  const TvFocus({super.key, required this.onTap, required this.builder, this.autofocus = false, this.onFocus, this.focusNode});
  final VoidCallback onTap;
  final Widget Function(BuildContext context, bool focused) builder;
  final bool autofocus;
  final ValueChanged<bool>? onFocus;
  final FocusNode? focusNode;

  @override
  State<TvFocus> createState() => _TvFocusState();
}

class _TvFocusState extends State<TvFocus> {
  bool _f = false;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
        autofocus: widget.autofocus,
        focusNode: widget.focusNode,
        onFocusChange: (v) {
          setState(() => _f = v);
          widget.onFocus?.call(v);
          if (v) Scrollable.ensureVisible(context, alignment: 0.5, duration: const Duration(milliseconds: 120));
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            widget.onTap();
            return null;
          }),
        },
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onTap, child: widget.builder(context, _f)),
      );
}

class Img extends StatelessWidget {
  const Img(this.url, {super.key, required this.w, required this.h, this.label = '', this.fit = BoxFit.cover, this.cacheW});
  final String? url;
  final double w, h;
  final String label;
  final BoxFit fit;
  final int? cacheW;

  @override
  Widget build(BuildContext context) {
    final u = url;
    if (u == null || u.endsWith('.svg')) return _fallback();
    return CachedNetworkImage(
      imageUrl: u,
      width: w,
      height: h,
      fit: fit,
      // decode small: a TV box has little memory for full-size posters
      memCacheWidth: cacheW ?? (w * 2).round(),
      fadeInDuration: const Duration(milliseconds: 120),
      placeholder: (_, __) => const ColoredBox(color: card),
      errorWidget: (_, __, ___) => _fallback(),
    );
  }

  Widget _fallback() => Container(
        width: w,
        height: h,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(10),
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2A1015), card]),
        ),
        child: Text(label, textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      );
}

class PosterCard extends StatelessWidget {
  const PosterCard({super.key, required this.meta, required this.w, required this.h, required this.onTap, this.onFocus, this.autofocus = false, this.wide = false});
  final Meta meta;
  final double w, h;
  final VoidCallback onTap;
  final ValueChanged<Meta>? onFocus;
  final bool autofocus, wide;

  @override
  Widget build(BuildContext context) => TvFocus(
        autofocus: autofocus,
        onTap: onTap,
        onFocus: (v) {
          if (v) onFocus?.call(meta);
        },
        builder: (c, f) => Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: w,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedScale(
                scale: f ? 1.08 : 1,
                duration: const Duration(milliseconds: 120),
                child: Container(
                  width: w,
                  height: h,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(10)),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: f ? Colors.white : Colors.transparent, width: 3),
                  ),
                  child: Stack(fit: StackFit.expand, children: [
                    wide
                        ? Padding(padding: const EdgeInsets.all(10), child: Img(meta.poster, w: w, h: h, fit: BoxFit.contain, label: meta.name))
                        : Img(meta.poster, w: w, h: h, label: meta.name),
                    if (meta.progress != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(value: meta.progress, minHeight: 4, color: accent, backgroundColor: Colors.black54),
                      ),
                  ]),
                ),
              ),
              const SizedBox(height: 8),
              Text(meta.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: f ? Colors.white : Colors.white60, fontWeight: f ? FontWeight.w600 : FontWeight.w400)),
            ]),
          ),
        ),
      );
}

/// One horizontal row of posters. Shows the last saved copy at once, then refreshes.
class CatalogRow extends StatefulWidget {
  const CatalogRow({super.key, required this.title, this.url, this.items, this.wide = false, this.keep = true, this.onFocus, this.onLoaded});
  final String title;
  final String? url;
  final List<Meta>? items;
  final bool wide, keep;
  final ValueChanged<Meta>? onFocus, onLoaded;

  @override
  State<CatalogRow> createState() => _CatalogRowState();
}

class _CatalogRowState extends State<CatalogRow> {
  List<Meta>? items;

  @override
  void initState() {
    super.initState();
    if (widget.items != null) {
      items = widget.items;
      _loaded();
      return;
    }
    if (widget.url == null) return; // no list yet: grey placeholders until the parent passes items
    final c = Api.metas(Api.cached(widget.url!));
    if (c.isNotEmpty) {
      items = c;
      _loaded();
    }
    Api.catalog(widget.url!, keep: widget.keep).then((v) {
      if (!mounted) return;
      // failed with nothing saved: the row hides and the Retry bar explains why
      if (v == null) {
        if (items == null) setState(() => items = const []);
        return;
      }
      if (v.isNotEmpty || items == null) setState(() => items = v);
      _loaded();
    });
  }

  @override
  void didUpdateWidget(CatalogRow old) {
    super.didUpdateWidget(old);
    if (widget.items != null && !identical(widget.items, old.items)) {
      items = widget.items;
      _loaded();
    }
  }

  void _loaded() {
    final i = items;
    if (i != null && i.isNotEmpty) widget.onLoaded?.call(i.first);
  }

  @override
  Widget build(BuildContext context) {
    final i = items;
    if (i != null && i.isEmpty) return const SizedBox.shrink();
    final w = widget.wide ? (App.tv ? 220.0 : 170.0) : posterW;
    final h = widget.wide ? w * 9 / 16 : w * 1.5;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(pad, 16, pad, 2),
        child: Text(widget.title, style: TextStyle(fontSize: App.tv ? 20 : 17, fontWeight: FontWeight.w700)),
      ),
      SizedBox(
        height: h + 54,
        child: ListView.builder(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          padding: EdgeInsets.symmetric(horizontal: pad, vertical: 12),
          itemCount: i?.length ?? 8,
          itemBuilder: (c, n) => Padding(
            padding: const EdgeInsets.only(right: 14),
            child: i == null
                ? Align(alignment: Alignment.topCenter, child: Container(width: w, height: h, decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(10))))
                // autofocus: the first row that loads takes the remote's focus (only if nothing has it yet)
                : PosterCard(meta: i[n], w: w, h: h, wide: widget.wide, autofocus: App.tv && n == 0, onFocus: widget.onFocus, onTap: () => openMeta(c, i, n)),
          ),
        ),
      ),
    ]);
  }
}

/// Loads one static catalog file ([Api.bundle]) for a whole screen and hands its rows to [build]:
/// rows = null while loading (placeholders), [fallback] = true when the file can't be had
/// (then the screen asks the worker row by row, as before).
class BundleView extends StatefulWidget {
  const BundleView({super.key, required this.file, required this.build});
  final String file;
  final Widget Function(BuildContext context, Map<String, List<Meta>>? rows, bool fallback) build;

  @override
  State<BundleView> createState() => _BundleViewState();
}

class _BundleViewState extends State<BundleView> {
  Map<String, List<Meta>>? rows;
  bool fallback = false;

  @override
  void initState() {
    super.initState();
    rows = Api.bundleNow(widget.file);
    if (Api.bundleFresh(widget.file)) return;
    Api.bundle(widget.file).then((v) {
      if (!mounted) return;
      setState(() {
        if (v != null) {
          rows = v;
        } else if (rows == null) {
          fallback = true;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) => widget.build(context, rows, fallback);
}

/// Shown on top of a screen while Janala's server can't be reached, with a Retry button.
class RetryBar extends StatelessWidget {
  const RetryBar({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: App.failed,
        builder: (c, failed, _) => !failed
            ? const SizedBox.shrink()
            : Container(
                width: double.infinity,
                margin: EdgeInsets.fromLTRB(pad, 12, pad, 4),
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                decoration: BoxDecoration(color: const Color(0xFF2A1015), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0x66E50914))),
                child: Row(children: [
                  const Icon(Icons.cloud_off_rounded, color: Colors.white70),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      t("Couldn't load movies right now. Check your internet, or try again in a little while.",
                          'এই মুহূর্তে মুভি লোড হচ্ছে না। ইন্টারনেট দেখুন, অথবা একটু পরে আবার চেষ্টা করুন।'),
                      style: const TextStyle(color: Colors.white, height: 1.4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Pill(icon: Icons.refresh_rounded, label: t('Retry', 'আবার'), primary: true, onTap: App.retry),
                ]),
              ),
      );
}

class Pill extends StatelessWidget {
  const Pill({super.key, required this.label, required this.onTap, this.icon, this.autofocus = false, this.primary = false});
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool autofocus, primary;

  @override
  Widget build(BuildContext context) => TvFocus(
        autofocus: autofocus,
        onTap: onTap,
        builder: (c, f) => AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          decoration: BoxDecoration(color: f ? Colors.white : (primary ? accent : Colors.white12), borderRadius: BorderRadius.circular(30)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 22, color: f ? Colors.black : Colors.white), const SizedBox(width: 8)],
            Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: f ? Colors.black : Colors.white)),
          ]),
        ),
      );
}

class TvTile extends StatelessWidget {
  const TvTile({super.key, required this.title, required this.onTap, this.subtitle, this.leading, this.autofocus = false});
  final String title;
  final String? subtitle;
  final IconData? leading;
  final VoidCallback onTap;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => TvFocus(
        autofocus: autofocus,
        onTap: onTap,
        builder: (c, f) => Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: f ? Colors.white : Colors.white10, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            if (leading != null) ...[Icon(leading, color: f ? Colors.black : Colors.white70), const SizedBox(width: 12)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: f ? Colors.black : Colors.white)),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: f ? Colors.black54 : Colors.white54)),
              ]),
            ),
          ]),
        ),
      );
}

class ChannelCard extends StatelessWidget {
  const ChannelCard({super.key, required this.meta, required this.onTap});
  final Meta meta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TvFocus(
        onTap: onTap,
        builder: (c, f) => AnimatedScale(
          scale: f ? 1.06 : 1,
          duration: const Duration(milliseconds: 120),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(12)),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: f ? Colors.white : Colors.transparent, width: 3),
            ),
            child: Column(children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Img(meta.poster, w: double.infinity, h: double.infinity, cacheW: 300, fit: BoxFit.contain, label: meta.name),
                ),
              ),
              Container(
                width: double.infinity,
                color: f ? Colors.white : const Color(0xFF0E0E14),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Text(meta.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: f ? Colors.black : Colors.white)),
              ),
            ]),
          ),
        ),
      );
}
