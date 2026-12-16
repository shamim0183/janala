import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/features/local/data/local_videos.dart';

void main() {
  test('a file keeps the same id (progress / subtitle survive a restart)', () {
    const a = 'content://com.android.providers.media.documents/document/video%3A1234';
    expect(LocalVideos.keyOf(a), LocalVideos.keyOf(a));
    expect(LocalVideos.keyOf(a), startsWith('local:'));
    expect(LocalVideos.keyOf(a).length, 'local:'.length + 16);
    expect(LocalVideos.keyOf(a), isNot(LocalVideos.keyOf('$a#2')));
    expect(LocalVideos.keyOf(r'C:\Movies\Coco.2017.mkv'), isNot(LocalVideos.keyOf(r'C:\Movies\Coco.2017.mp4')));
    expect(LocalVideos.isLocalKey(LocalVideos.keyOf(a)), isTrue);
    expect(LocalVideos.isLocalKey('tt1234567'), isFalse);
  });

  test('video and subtitle files are told apart by their extension', () {
    for (final n in ['Coco.2017.1080p.mkv', 'a.MP4', 'clip.avi', 'x.m2ts', 'y.webm']) {
      expect(LocalVideos.looksLikeVideo(n), isTrue, reason: n);
    }
    for (final n in ['movie.srt', 'readme.txt', 'noext', 'photo.jpg']) {
      expect(LocalVideos.looksLikeVideo(n), isFalse, reason: n);
    }
    for (final n in ['Coco.bn.srt', 'x.ASS', 'y.vtt', 'z.ssa']) {
      expect(LocalVideos.looksLikeSubtitle(n), isTrue, reason: n);
    }
    expect(LocalVideos.looksLikeSubtitle('movie.mkv'), isFalse);
  });

  test('sizes read like people say them', () {
    expect(LocalVideos.sizeLabel(null), '');
    expect(LocalVideos.sizeLabel(0), '');
    expect(LocalVideos.sizeLabel(700 * 1024 * 1024), '700 MB');
    expect(LocalVideos.sizeLabel((2.1 * 1024 * 1024 * 1024).round()), '2.1 GB');
  });

  test('saved entries read back, broken ones are skipped', () {
    const v = LocalVideo(uri: 'content://x/1', name: 'Coco.mkv', size: 10, addedAt: 1, lastAt: 2, subUri: '/c/s.srt', subName: 's.srt');
    final back = LocalVideo.fromJson(v.toJson())!;
    expect(back.uri, v.uri);
    expect(back.subName, 's.srt');
    expect(LocalVideo.fromJson({'n': 'no uri'}), isNull);
    expect(LocalVideo.fromJson('junk'), isNull);
  });
}
