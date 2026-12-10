import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/types.dart';
import '../../data/download_manager.dart';
import '../../domain/entities/download_item.dart';

/// Riverpod 3 state controller for in-app Offline Downloads.
class DownloadsNotifier extends Notifier<List<DownloadItem>> {
  @override
  List<DownloadItem> build() => DownloadManager.loadSaved();

  DownloadItem? byUrl(String url) {
    final id = DownloadManager.idFor(url);
    return state.where((x) => x.id == id).firstOrNull;
  }

  int get totalBytesUsed => state.fold<int>(0, (sum, x) => sum + x.receivedBytes);

  void _upsert(DownloadItem item, {bool persist = false}) {
    final idx = state.indexWhere((x) => x.id == item.id);
    if (idx >= 0) {
      final next = [...state];
      next[idx] = item;
      state = next;
    } else {
      state = [item, ...state];
    }
    if (persist) unawaited(DownloadManager.saveAll(state));
  }

  Future<DownloadItem> startDownload({
    required String titleKey,
    required String title,
    required MediaFile file,
    String subtitle = '',
    String? poster,
    int? season,
    int? episode,
  }) async {
    final id = DownloadManager.idFor(file.url);
    final existing = state.where((x) => x.id == id).firstOrNull;
    if (existing != null && existing.status == DownloadStatus.completed) return existing;
    if (existing != null && existing.isActive) return existing;

    final labelName = subtitle.isNotEmpty ? '$title - $subtitle' : title;
    final filePath = existing?.filePath ?? await DownloadManager.allocatePath(id, file.url, title: labelName);
    final item = (existing ??
            DownloadItem(
              id: id,
              titleKey: titleKey,
              title: title,
              subtitle: subtitle,
              poster: poster,
              url: file.url,
              filePath: filePath,
              season: season,
              episode: episode,
              createdAt: DateTime.now().millisecondsSinceEpoch,
            ))
        .copyWith(status: DownloadStatus.queued, clearError: true);

    _upsert(item, persist: true);

    // Download companion subtitles in parallel, then stream the video
    unawaited(() async {
      final subs = existing?.subs.isNotEmpty == true ? existing!.subs : await DownloadManager.downloadSubtitles(id, file.subs);
      final withSubs = item.copyWith(subs: subs);
      _upsert(withSubs, persist: true);
      await DownloadManager.run(withSubs, onUpdate: (DownloadItem u) {
        final terminal = u.status == DownloadStatus.completed || u.status == DownloadStatus.paused || u.status == DownloadStatus.failed;
        _upsert(u, persist: terminal);
      });
    }());

    return item;
  }

  void pause(String id) {
    DownloadManager.pause(id);
    final cur = state.where((x) => x.id == id).firstOrNull;
    if (cur != null) {
      _upsert(cur.copyWith(status: DownloadStatus.paused, speedBps: 0), persist: true);
    }
  }

  void resume(String id) {
    final cur = state.where((x) => x.id == id).firstOrNull;
    if (cur == null || cur.isActive || cur.status == DownloadStatus.completed) return;
    final next = cur.copyWith(status: DownloadStatus.queued, clearError: true);
    _upsert(next, persist: true);
    unawaited(DownloadManager.run(next, onUpdate: (DownloadItem u) {
      final terminal = u.status == DownloadStatus.completed || u.status == DownloadStatus.paused || u.status == DownloadStatus.failed;
      _upsert(u, persist: terminal);
    }));
  }

  Future<void> delete(String id) async {
    final cur = state.where((x) => x.id == id).firstOrNull;
    DownloadManager.cancel(id);
    state = state.where((x) => x.id != id).toList();
    await DownloadManager.saveAll(state);
    if (cur != null) await DownloadManager.deleteFiles(cur);
  }
}

final downloadsProvider = NotifierProvider<DownloadsNotifier, List<DownloadItem>>(DownloadsNotifier.new);
