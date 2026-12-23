import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart' hide Title;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/types.dart';
import '../../../../ui/app.dart';
import '../../domain/entities/download_item.dart';
import 'download_fill_backdrop.dart';
import '../providers/downloads_provider.dart';
import '../screens/downloads_screen.dart';

/// Clean Riverpod 3 Download button for TitleScreen (hidden on TV & Web).
class OfflineDownloadButton extends ConsumerWidget {
  const OfflineDownloadButton({
    super.key,
    required this.titleKey,
    required this.title,
    required this.file,
    this.subtitle = '',
    this.poster,
    this.season,
    this.episode,
    this.compact = false,
  });

  final String titleKey;
  final String title;
  final MediaFile? file;
  final String subtitle;
  final String? poster;
  final int? season;
  final int? episode;

  /// only a small round button (beside each episode)
  final bool compact;

  String _fmtSpeed(int bps) {
    if (bps <= 0) return '';
    final mb = bps / (1024 * 1024);
    if (mb >= 1) return ' · ${mb.toStringAsFixed(1)} MB/s';
    return ' · ${(bps / 1024).round()} KB/s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (AppState.tv || kIsWeb || file == null) return const SizedBox.shrink();
    final items = ref.watch(downloadsProvider);
    final ctrl = ref.read(downloadsProvider.notifier);
    final existing = items.where((x) => x.url == file!.url).firstOrNull;

    final isDone = existing?.status == DownloadStatus.completed;
    final isActive = existing?.isActive ?? false;
    final isPaused = existing?.status == DownloadStatus.paused;
    final isFailed = existing?.status == DownloadStatus.failed;
    final progress = existing?.progress ?? 0.0;

    final icon = isDone
        ? Icons.download_done_rounded
        : isActive
            ? Icons.downloading_rounded
            : isPaused
                ? Icons.pause_circle_outline_rounded
                : isFailed
                    ? Icons.refresh_rounded
                    : Icons.download_rounded;

    final speedStr = isActive && existing != null ? _fmtSpeed(existing.speedBps) : '';
    final label = isDone
        ? t('Downloaded', 'ডাউনলোডড ✓')
        : isActive
            ? '${existing!.percent}%$speedStr'
            : isPaused
                ? '${t('Paused', 'পজ')} ${existing!.percent}%'
                : isFailed
                    ? t('Retry', 'আবার চেষ্টা')
                    : t('Download', 'ডাউনলোড');

    Future<void> press() async {
      if (existing != null) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DownloadsScreen()));
        return;
      }
      await ctrl.startDownload(
        titleKey: titleKey,
        title: title,
        file: file!,
        subtitle: subtitle,
        poster: poster,
        season: season,
        episode: episode,
      );
      if (context.mounted) {
        toast(
          context,
          t('Download started — view in Downloads ✓', 'ডাউনলোড শুরু হয়েছে — Downloads-এ দেখুন ✓'),
          ok: true,
        );
      }
    }

    if (compact) {
      return IconButton(
        onPressed: press,
        tooltip: '${t('Download', 'ডাউনলোড')} $subtitle',
        icon: isActive || isPaused
            ? Text('${existing!.percent}%', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800))
            : Icon(icon, size: 21, color: isDone ? const Color(0xFF86EFAC) : isFailed ? const Color(0xFFF87171) : Colors.white70),
      );
    }

    return SizedBox(
      height: 44,
      child: DownloadFillBackdrop(
        progress: progress,
        isActive: isActive,
        isPaused: isPaused,
        isDone: isDone,
        isFailed: isFailed,
        borderRadius: 12,
        vivid: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            mouseCursor: SystemMouseCursors.click,
            // same calm glass as Watch later / Favourite (no heavy grey block on hover)
            hoverColor: Colors.white.withValues(alpha: 0.07),
            focusColor: Colors.white.withValues(alpha: 0.14),
            highlightColor: Colors.white.withValues(alpha: 0.06),
            splashColor: Colors.white.withValues(alpha: 0.08),
            onTap: press,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 18, color: isDone ? const Color(0xFF86EFAC) : Colors.white),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: isDone ? const Color(0xFFDCFCE7) : Colors.white,
                          shadows: (isActive || isDone)
                              ? [Shadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 3)]
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact AppBar Downloads icon with active progress dot (Phone & PC only; hidden on TV).
class DownloadsAppBarAction extends ConsumerWidget {
  const DownloadsAppBarAction({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (AppState.tv || kIsWeb) return const SizedBox.shrink();
    final items = ref.watch(downloadsProvider);
    final active = items.any((x) => x.isActive);
    return Stack(
      alignment: Alignment.center,
      children: [
        IconButton(
          tooltip: t('Offline Downloads', 'অফলাইন ডাউনলোডস'),
          icon: Icon(active ? Icons.downloading_rounded : Icons.download_for_offline_outlined, size: 21),
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DownloadsScreen())),
        ),
        if (active)
          Positioned(
            right: 6,
            top: 6,
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(color: bdGreen, shape: BoxShape.circle),
            ),
          ),
      ],
    );
  }
}
