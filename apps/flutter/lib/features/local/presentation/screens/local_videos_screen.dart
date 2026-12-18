/// "My videos": open a movie that is on this phone / tablet / PC (from anywhere, no BDIX needed)
/// and pick it up again later. One big "Open a video" button on top (focused first on a TV remote),
/// then the recent files with how far you got.
library;

import 'package:flutter/material.dart';

import '../../../../ui/app.dart';
import '../../../playback/presentation/screens/player_screen.dart';
import '../../data/local_videos.dart';

class LocalVideosScreen extends StatelessWidget {
  const LocalVideosScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LocalVideosScreen()));

  /// pick a video and play it at once
  static Future<void> pickAndPlay(BuildContext context) async {
    final (res, v) = await LocalVideos.pickVideo();
    if (!context.mounted) return;
    switch (res) {
      case PickResult.ok:
        await play(context, v!);
      case PickResult.unsupported:
        toast(context, t('This device has no file picker. Copy the video to a phone or PC and open it there.', 'এই ডিভাইসে ফাইল বাছাইয়ের ব্যবস্থা নেই। ভিডিওটা ফোন বা PC-তে নিয়ে সেখানে খুলুন।'));
      case PickResult.notVideo:
        toast(context, t('That is not a video file (mp4, mkv, avi …)', 'এটা ভিডিও ফাইল নয় (mp4, mkv, avi …)'));
      case PickResult.cancelled:
        break;
    }
  }

  /// always Janala's own player: an outside app can't open a content:// it wasn't given
  static Future<void> play(BuildContext context, LocalVideo v) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlayerScreen(item: LocalVideos.playItem(v))));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, AppTheme.current, LocalVideos.list]),
      builder: (context, _) {
        final recent = LocalVideos.list.value;
        final wide = MediaQuery.sizeOf(context).width >= 900;
        return Scaffold(
          backgroundColor: AppTheme.spec.bg,
          appBar: AppBar(
            backgroundColor: AppTheme.spec.bg,
            title: Text(t('My videos', 'আমার ভিডিও'), style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: EdgeInsets.fromLTRB(wide ? 24 : 14, 8, wide ? 24 : 14, 32),
                children: [
                  _OpenCard(onTap: () => pickAndPlay(context)),
                  const SizedBox(height: 22),
                  if (recent.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Text(t('Recently opened', 'সম্প্রতি খোলা'),
                          style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 13.5, letterSpacing: 0.3)),
                    ),
                    for (final v in recent) _RecentTile(v: v, onPlay: () => play(context, v)),
                  ] else
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Text(
                        t('Videos you open show up here, with where you stopped.', 'যে ভিডিও খুলবেন, সেটা এখানে থাকবে, কোথায় থেমেছিলেন সহ।'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white38),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// the big "Open a video" button: autofocus so a TV remote's OK opens the picker right away
class _OpenCard extends StatefulWidget {
  const _OpenCard({required this.onTap});
  final VoidCallback onTap;
  @override
  State<_OpenCard> createState() => _OpenCardState();
}

class _OpenCardState extends State<_OpenCard> {
  bool _focus = false;
  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.accent;
    return FocusableActionDetector(
      autofocus: true,
      onShowFocusHighlight: (f) => setState(() => _focus = f),
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
      mouseCursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [accent.withValues(alpha: 0.22), ink800], begin: Alignment.topLeft, end: Alignment.bottomRight),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _focus ? Colors.white : accent.withValues(alpha: 0.45), width: _focus ? 3 : 1.2),
          ),
          child: Row(children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.video_file_rounded, color: Colors.white, size: 30),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t('Open a video from this device', 'এই ডিভাইস থেকে ভিডিও খুলুন'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(
                  t('mp4, mkv, avi, mov … downloaded anywhere. Plays in Janala with your own subtitles. Nothing is uploaded. Tall videos play upright.',
                      'mp4, mkv, avi, mov … যেখান থেকেই নামানো হোক। জানালাতেই চলবে, নিজের সাবটাইটেলসহ। কোথাও আপলোড হয় না। খাড়া ভিডিও খাড়াভাবেই চলবে।'),
                  style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.35),
                ),
              ]),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded, color: Colors.white54),
          ]),
        ),
      ),
    );
  }
}

class _RecentTile extends StatelessWidget {
  const _RecentTile({required this.v, required this.onPlay});
  final LocalVideo v;
  final VoidCallback onPlay;
  @override
  Widget build(BuildContext context) {
    final frac = LocalVideos.fraction(v.key);
    final p = LocalVideos.pos(v.key);
    final meta = [
      if (LocalVideos.sizeLabel(v.size).isNotEmpty) LocalVideos.sizeLabel(v.size),
      if (p > 0) t('stopped at ${fmtTime(p)}', '${fmtTime(p)}-এ থেমেছিলেন'),
      if (v.subName != null) '💬 ${v.subName}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: ink900,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: Row(children: [
          Expanded(
            child: InkWell(
              onTap: onPlay,
              focusColor: Colors.white.withValues(alpha: 0.14),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                child: Row(children: [
                  const Icon(Icons.play_circle_fill_rounded, size: 34, color: Colors.white70),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(v.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
                      ],
                      if (frac != null) ...[
                        const SizedBox(height: 7),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(value: frac, minHeight: 3.5, color: AppTheme.accent, backgroundColor: Colors.white12),
                        ),
                      ],
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          // remove from the list only (the file stays on the device)
          IconButton(
            tooltip: t('Remove from this list (the file stays)', 'তালিকা থেকে সরান (ফাইল মুছবে না)'),
            onPressed: () => LocalVideos.forget(v.key),
            icon: const Icon(Icons.close_rounded, color: Colors.white38),
            focusColor: Colors.white.withValues(alpha: 0.18),
          ),
          const SizedBox(width: 4),
        ]),
      ),
    );
  }
}
