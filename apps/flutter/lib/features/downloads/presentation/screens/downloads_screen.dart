import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/types.dart';
import '../../../../ui/app.dart';
import '../../../playback/presentation/screens/player_screen.dart';
import '../../domain/entities/download_item.dart';
import '../providers/downloads_provider.dart';
import '../widgets/download_fill_backdrop.dart';

/// Netflix-style In-App Offline Downloads screen (Phone & PC only; hidden on TV).
class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  String _fmtSpeed(int bps) {
    if (bps <= 0) return '';
    final mb = bps / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB/s';
    return '${(bps / 1024).round()} KB/s';
  }

  String _fmtBytes(int bytes) {
    const u = ['B', 'KB', 'MB', 'GB', 'TB'];
    var v = bytes.toDouble();
    var i = 0;
    while (v >= 1024 && i < u.length - 1) {
      v /= 1024;
      i++;
    }
    return '${v.toStringAsFixed(v >= 100 || i < 2 ? 0 : 1)} ${u[i]}';
  }

  Future<void> _playOffline(BuildContext context, DownloadItem item) async {
    final f = File(item.filePath);
    if (!await f.exists()) {
      if (context.mounted) {
        toast(context, t('Downloaded file was removed from storage', 'ডাউনলোড করা ফাইলটি স্টোরেজে পাওয়া যায়নি'), ok: false);
      }
      return;
    }
    if (!context.mounted) return;
    final media = MediaFile(
      url: item.filePath,
      name: item.title,
      size: item.totalBytes,
      subs: [
        for (final s in item.subs) Sub(s.path, s.label),
      ],
    );
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          item: PlayItem(
            title: item.subtitle.isNotEmpty ? '${item.title} · ${item.subtitle}' : item.title,
            file: media,
            titleKey: item.titleKey,
            season: item.season,
            episode: item.episode,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(downloadsProvider);
    final ctrl = ref.read(downloadsProvider.notifier);
    final totalBytes = ctrl.totalBytesUsed;

    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, AppTheme.current]),
      builder: (context, _) => Scaffold(
        backgroundColor: AppTheme.spec.bg,
        appBar: AppBar(
          backgroundColor: AppTheme.spec.bg,
          title: Text(t('Offline Downloads', 'অফলাইন ডাউনলোডস'), style: const TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            if (totalBytes > 0)
              Center(
                child: Container(
                  margin: const EdgeInsets.only(right: 14),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                  ),
                  child: Text(
                    _fmtBytes(totalBytes),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white70),
                  ),
                ),
              ),
          ],
        ),
        body: items.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.06),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                        ),
                        child: const Icon(Icons.download_for_offline_rounded, size: 36, color: Colors.white54),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        t('No offline downloads yet', 'এখনো কিছু ডাউনলোড করা হয়নি'),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        t(
                          'Open any movie or episode and tap Download to watch offline without internet (with subtitles).',
                          'যেকোনো মুভি বা এপিসোডে ঢুকে Download চাপলেই আপনার ডিভাইসে সেভ হবে — ইন্টারনেট ছাড়াই সাবটাইটেল সহ দেখতে পারবেন।',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white60, fontSize: 13.5, height: 1.5),
                      ),
                    ],
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final d = items[i];
                  final isDone = d.status == DownloadStatus.completed;
                  final isDown = d.status == DownloadStatus.downloading || d.status == DownloadStatus.queued;
                  final isPaused = d.status == DownloadStatus.paused;
                  final isFail = d.status == DownloadStatus.failed;
                  final accent = isDone ? bdGreen : (isFail ? Colors.redAccent : AppTheme.accent);
                  final speedStr = _fmtSpeed(d.speedBps);

                  return DownloadFillBackdrop(
                    progress: d.progress,
                    isActive: isDown,
                    isPaused: isPaused,
                    isDone: isDone,
                    isFailed: isFail,
                    borderRadius: 16,
                    vivid: false,
                    backgroundColor: AppTheme.surface900,
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: isDone ? () => _playOffline(context, d) : null,
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: d.poster != null && d.poster!.isNotEmpty
                                ? CachedNetworkImage(imageUrl: d.poster!, width: 58, height: 82, fit: BoxFit.cover)
                                : Container(
                                    width: 58,
                                    height: 82,
                                    color: Colors.white10,
                                    child: const Icon(Icons.movie_rounded, color: Colors.white38),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                                if (d.subtitle.isNotEmpty)
                                  Text(d.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.white60)),
                                const SizedBox(height: 6),
                                if (isDone)
                                  Row(children: [
                                    const Icon(Icons.check_circle_rounded, color: bdGreen, size: 15),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${t('Ready offline', 'অফলাইনে দেখার জন্য তৈরি')} · ${_fmtBytes(d.totalBytes)}',
                                      style: const TextStyle(fontSize: 12, color: bdGreen, fontWeight: FontWeight.w700),
                                    ),
                                  ])
                                else ...[
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(99),
                                    child: LinearProgressIndicator(
                                      value: d.totalBytes > 0 ? d.progress : null,
                                      minHeight: 5,
                                      backgroundColor: Colors.white12,
                                      color: accent,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    isFail
                                        ? '${t('Failed', 'ব্যর্থ')} · ${d.error ?? ''}'
                                        : isDown
                                            ? '${d.percent}% · ${_fmtBytes(d.receivedBytes)}${d.totalBytes > 0 ? ' / ${_fmtBytes(d.totalBytes)}' : ''}${speedStr.isNotEmpty ? ' · $speedStr' : ''}'
                                            : '${t('Paused', 'পজ করা')} · ${d.percent}% (${_fmtBytes(d.receivedBytes)})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11.5, color: isFail ? Colors.redAccent : Colors.white70),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (isDone)
                            IconButton(
                              tooltip: t('Play offline', 'অফলাইনে চালান'),
                              icon: const Icon(Icons.play_circle_fill_rounded, color: bdGreen, size: 32),
                              onPressed: () => _playOffline(context, d),
                            )
                          else if (isDown)
                            IconButton(
                              tooltip: t('Pause', 'পজ'),
                              icon: const Icon(Icons.pause_circle_filled_rounded, color: Colors.white, size: 30),
                              onPressed: () => ctrl.pause(d.id),
                            )
                          else
                            IconButton(
                              tooltip: t('Resume', 'চালু করুন'),
                              icon: Icon(Icons.play_circle_outline_rounded, color: AppTheme.accent, size: 30),
                              onPressed: () => ctrl.resume(d.id),
                            ),
                          IconButton(
                            tooltip: t('Delete', 'মুছুন'),
                            icon: const Icon(Icons.delete_outline_rounded, color: Colors.white54, size: 22),
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  backgroundColor: AppTheme.surface900,
                                  title: Text(t('Delete download?', 'ডাউনলোড মুছবেন?')),
                                  content: Text(t('This will free up ${_fmtBytes(d.receivedBytes)} on your device.', 'এতে আপনার ডিভাইস থেকে ${_fmtBytes(d.receivedBytes)} জায়গা খালি হবে।')),
                                  actions: [
                                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('Cancel', 'বাতিল'))),
                                    FilledButton(
                                      style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
                                      onPressed: () => Navigator.pop(ctx, true),
                                      child: Text(t('Delete', 'মুছুন')),
                                    ),
                                  ],
                                ),
                              );
                              if (ok == true) {
                                await ctrl.delete(d.id);
                                if (context.mounted) toast(context, t('Deleted ✓', 'মুছে ফেলা হয়েছে ✓'), ok: true);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
              ),
      ),
    );
  }
}
