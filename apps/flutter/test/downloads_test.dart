import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/features/downloads/domain/entities/download_item.dart';

void main() {
  test('DownloadItem calculates progress and recovers interrupted downloads as paused', () {
    const item = DownloadItem(
      id: 'abc123',
      titleKey: 'the-odyssey-2026',
      title: 'The Odyssey',
      subtitle: '1080p',
      url: 'http://10.16.100.244/movies/odyssey.mp4',
      filePath: '/tmp/janala_downloads/abc123.mp4',
      subs: [DownloadSubtitle(label: 'English', path: '/tmp/janala_downloads/abc123_sub_0.srt', lang: 'eng')],
      status: DownloadStatus.downloading,
      receivedBytes: 500,
      totalBytes: 1000,
      speedBps: 15000000,
      createdAt: 1700000000000,
    );

    expect(item.progress, 0.5);
    expect(item.percent, 50);
    expect(item.isActive, isTrue);

    final encoded = DownloadItem.encodeList([item]);
    final decoded = DownloadItem.decodeList(encoded);
    expect(decoded.length, 1);
    expect(decoded.first.id, 'abc123');
    // Interrupted in-flight downloads recover cleanly as paused
    expect(decoded.first.status, DownloadStatus.paused);
    expect(decoded.first.subs.length, 1);
    expect(decoded.first.subs.first.lang, 'eng');
  });
}
