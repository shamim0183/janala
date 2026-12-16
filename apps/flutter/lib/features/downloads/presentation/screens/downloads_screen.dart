import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/types.dart';
import '../../../../ui/app.dart';
import '../../../playback/presentation/screens/player_screen.dart';
import '../../data/download_manager.dart';
import '../../domain/entities/download_item.dart';
import '../providers/downloads_provider.dart';
import '../widgets/download_fill_backdrop.dart';
import '../../../local/data/local_videos.dart';
import '../../../local/presentation/screens/local_videos_screen.dart';

/// Netflix-style In-App Offline Downloads screen (Phone & PC only; hidden on TV).
class DownloadsScreen extends ConsumerStatefulWidget {
  const DownloadsScreen({super.key});

  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends ConsumerState<DownloadsScreen> {
  String _saveDir = '';

  @override
  void initState() {
    super.initState();
    _loadDir();
  }

  Future<void> _loadDir() async {
    final p = await DownloadManager.getDownloadDirPath();
    if (mounted) setState(() => _saveDir = p);
  }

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

  Future<void> _chooseLocation() async {
    if (DownloadManager.isDesktop) {
      final picked = await DownloadManager.pickFolderNative(initialDir: _saveDir);
      if (picked != null && picked.isNotEmpty) {
        final err = await DownloadManager.setCustomDownloadDir(picked);
        if (!mounted) return;
        if (err != null) {
          toast(context, t('Folder is not writable: $err', 'এই ফোল্ডারে সেভ করা যাচ্ছে না: $err'), ok: false);
        } else {
          await _loadDir();
          if (mounted) toast(context, t('Download folder updated ✓', 'ডাউনলোড ফোল্ডার পরিবর্তন হয়েছে ✓'), ok: true);
        }
        return;
      }
      if (!mounted) return;
    }

    // Cross-platform dialog (Android presets + manual path + Desktop manual fallback/reset)
    final ctrl = TextEditingController(text: _saveDir);
    final defDir = await DownloadManager.getDefaultDirPath();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface900,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.folder_open_rounded, color: Colors.amberAccent, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t('Download Location', 'ডাউনলোড ফোল্ডার'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t(
                  'Choose any drive or folder where new offline downloads will be saved.',
                  'নতুন অফলাইন ডাউনলোডগুলো কোন ড্রাইভ বা ফোল্ডারে সেভ হবে তা বেছে নিন।',
                ),
                style: const TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.45),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  labelText: t('Folder path', 'ফোল্ডার পাথ'),
                  hintText: DownloadManager.isDesktop ? r'D:\JanalaDownloads' : '/storage/emulated/0/Download/Janala',
                  filled: true,
                  fillColor: Colors.black26,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.restore_rounded, size: 16),
                    label: Text(t('Default folder', 'ডিফল্ট ফোল্ডার'), style: const TextStyle(fontSize: 12)),
                    onPressed: () => ctrl.text = defDir,
                  ),
                  if (!DownloadManager.isDesktop && Platform.isAndroid)
                    ActionChip(
                      avatar: const Icon(Icons.download_rounded, size: 16),
                      label: Text(t('Public Downloads', 'পাবলিক Downloads'), style: const TextStyle(fontSize: 12)),
                      onPressed: () => ctrl.text = '/storage/emulated/0/Download/Janala',
                    ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('Cancel', 'বাতিল'))),
          FilledButton(
            onPressed: () async {
              final next = ctrl.text.trim();
              final isDef = next.isEmpty || next == defDir;
              final err = await DownloadManager.setCustomDownloadDir(isDef ? null : next);
              if (!ctx.mounted) return;
              if (err != null) {
                toast(ctx, t('Cannot write to this folder', 'এই ফোল্ডারে পারমিশন নেই বা লেখা যাচ্ছে না'), ok: false);
                return;
              }
              Navigator.pop(ctx);
              await _loadDir();
              if (mounted) toast(context, t('Download folder updated ✓', 'ডাউনলোড ফোল্ডার পরিবর্তন হয়েছে ✓'), ok: true);
            },
            child: Text(t('Save', 'সেভ')),
          ),
        ],
      ),
    );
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

  Widget _locationBar() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surface900,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          const Icon(Icons.folder_rounded, color: Colors.amberAccent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('Save location', 'ডাউনলোড লোকেশন'),
                  style: const TextStyle(fontSize: 11, color: Colors.white54, fontWeight: FontWeight.w700),
                ),
                Text(
                  _saveDir.isNotEmpty ? _saveDir : '…',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: Colors.white, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (DownloadManager.isDesktop)
            IconButton(
              tooltip: t('Open folder', 'ফোল্ডার খুলুন'),
              icon: const Icon(Icons.launch_rounded, size: 19, color: Colors.white70),
              onPressed: () => DownloadManager.openFolder(),
            ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: _chooseLocation,
            icon: const Icon(Icons.drive_folder_upload_rounded, size: 16),
            label: Text(t('Change', 'বদলান'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
            // movies downloaded elsewhere (another app, abroad): open them here too
            if (LocalVideos.canPick)
              IconButton(
                tooltip: t('Open a video from this device', 'এই ডিভাইস থেকে ভিডিও খুলুন'),
                onPressed: () => LocalVideosScreen.open(context),
                icon: const Icon(Icons.video_file_rounded),
              ),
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
        body: Column(
          children: [
            _locationBar(),
            Expanded(
              child: items.isEmpty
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
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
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
                                              Flexible(
                                                child: Text(
                                                  '${t('Ready offline', 'অফলাইনে দেখার জন্য তৈরি')} · ${_fmtBytes(d.totalBytes)}',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontSize: 12, color: bdGreen, fontWeight: FontWeight.w700),
                                                ),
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
                                    if (isDone) ...[
                                      if (DownloadManager.isDesktop)
                                        IconButton(
                                          tooltip: t('Show in folder', 'ফোল্ডারে দেখুন'),
                                          icon: const Icon(Icons.folder_open_rounded, color: Colors.white70, size: 22),
                                          onPressed: () => DownloadManager.openFolder(filePath: d.filePath),
                                        ),
                                      IconButton(
                                        tooltip: t('Play offline', 'অফলাইনে চালান'),
                                        icon: const Icon(Icons.play_circle_fill_rounded, color: bdGreen, size: 32),
                                        onPressed: () => _playOffline(context, d),
                                      ),
                                    ] else if (isDown)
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
          ],
        ),
      ),
    );
  }
}
