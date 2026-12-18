/// "My videos" on Home, so people actually find it:
///  • before they ever used it: a small "New" card (once; ✕ hides it for good)
///  • after: a row of their own videos with where they stopped, + "All" → My videos
/// Hidden on the web build (no file access) and when switched off in Customize ("my-videos").
library;

import 'package:flutter/material.dart';

import '../../../../engine/engine.dart';
import '../../../../ui/app.dart';
import '../../../../ui/view_prefs.dart';
import '../../data/local_videos.dart';
import '../screens/local_videos_screen.dart';

class MyVideosHome extends StatefulWidget {
  const MyVideosHome({super.key});
  @override
  State<MyVideosHome> createState() => _MyVideosHomeState();
}

class _MyVideosHomeState extends State<MyVideosHome> {
  static const _tipKey = 'local:homeTipDone';
  bool _tipDone = Engine.prefs.getBool(_tipKey) ?? false;

  void _hideTip() {
    Engine.prefs.setBool(_tipKey, true);
    setState(() => _tipDone = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!LocalVideos.canPick) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([LocalVideos.list, ViewPrefs.homeHidden, AppState.lang]),
      builder: (context, _) {
        if (!ViewPrefs.showsHome('my-videos')) return const SizedBox.shrink();
        final list = LocalVideos.list.value;
        if (list.isNotEmpty) return _Row(list: list.take(12).toList());
        if (_tipDone) return const SizedBox.shrink();
        return _NewCard(onOpen: () => LocalVideosScreen.pickAndPlay(context), onMore: () => LocalVideosScreen.open(context), onClose: _hideTip);
      },
    );
  }
}

class _NewCard extends StatelessWidget {
  const _NewCard({required this.onOpen, required this.onMore, required this.onClose});
  final VoidCallback onOpen, onMore, onClose;
  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [accent.withValues(alpha: 0.20), ink800]),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: 0.35)),
        ),
        child: Row(children: [
          const Icon(Icons.video_file_rounded, size: 30, color: amber),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: amber, borderRadius: BorderRadius.circular(5)),
                  child: Text(t('NEW', 'নতুন'), style: const TextStyle(color: Colors.black, fontSize: 10.5, fontWeight: FontWeight.w900)),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(t('Watch your own videos in Janala', 'ফোনের যেকোনো ভিডিও জানালায় দেখুন'),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
              ]),
              const SizedBox(height: 3),
              Text(
                t('Downloaded movies, camera or WhatsApp videos — with your own subtitles. No BDIX needed.',
                    'নামানো সিনেমা, ক্যামেরা বা WhatsApp-এর ভিডিও — নিজের সাবটাইটেলসহ। BDIX লাগবে না।'),
                style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.3),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                FilledButton.icon(
                  onPressed: onOpen,
                  style: FilledButton.styleFrom(backgroundColor: accent, visualDensity: VisualDensity.compact),
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: Text(t('Open a video', 'ভিডিও খুলুন')),
                ),
                TextButton(onPressed: onMore, child: Text(t('My videos', 'আমার ভিডিও'))),
              ]),
            ]),
          ),
          IconButton(
            tooltip: t('Hide this', 'এটা লুকান'),
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, size: 20, color: Colors.white38),
          ),
        ]),
      ),
    );
  }
}

/// the viewer's own videos as a Home row (name + progress; no posters for local files)
class _Row extends StatelessWidget {
  const _Row({required this.list});
  final List<LocalVideo> list;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
          child: Row(children: [
            const Icon(Icons.video_file_rounded, size: 19, color: amber),
            const SizedBox(width: 6),
            Expanded(child: Text(t('My videos', 'আমার ভিডিও'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            TextButton.icon(
              onPressed: () => LocalVideosScreen.open(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(t('Open / all', 'খুলুন / সব')),
            ),
          ]),
        ),
        SizedBox(
          height: 96,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, i) => _Tile(v: list[i]),
          ),
        ),
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.v});
  final LocalVideo v;
  @override
  Widget build(BuildContext context) {
    final frac = LocalVideos.fraction(v.key);
    final p = LocalVideos.pos(v.key);
    return SizedBox(
      width: 230,
      child: Material(
        color: ink900,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => LocalVideosScreen.play(context, v),
          focusColor: Colors.white.withValues(alpha: 0.16),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.play_circle_fill_rounded, size: 26, color: Colors.white70),
                const SizedBox(width: 8),
                Expanded(child: Text(v.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, height: 1.25))),
              ]),
              const Spacer(),
              Text(
                p > 0 ? t('stopped at ${fmtTime(p)}', '${fmtTime(p)}-এ থেমেছিলেন') : LocalVideos.sizeLabel(v.size),
                style: const TextStyle(color: Colors.white54, fontSize: 11.5),
              ),
              if (frac != null) ...[
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(value: frac, minHeight: 3, color: AppTheme.accent, backgroundColor: Colors.white12),
                ),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
