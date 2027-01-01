import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/features/playback/presentation/screens/player_screen.dart';

void main() {
  MediaFile f(String url, {String name = '', String? q}) => MediaFile(url: url, name: name, quality: q);

  test('pickFallbackCopy prefers a different server host before another file on the same failed host', () {
    final dead1080 = f('http://srv1.bdix/movie.1080p.mp4', name: 'Movie 1080p', q: '1080p');
    final sameHost720 = f('http://srv1.bdix/movie.720p.mp4', name: 'Movie 720p', q: '720p');
    final otherHost720 = f('http://srv2.bdix/movie.720p.mp4', name: 'Movie 720p', q: '720p');
    final item = PlayItem(
      title: 'Test Movie',
      file: dead1080,
      titleKey: 'movie:test',
      alternatives: [sameHost720, otherHost720],
    );

    final firstPick = pickFallbackCopy(item, {dead1080.url});
    expect(firstPick?.url, otherHost720.url);

    // If srv2 also fails, fall back to the remaining untried copy on srv1
    final secondPick = pickFallbackCopy(item.withFile(otherHost720), {dead1080.url, otherHost720.url});
    expect(secondPick?.url, sameHost720.url);

    // Once all copies have been tried, return null so the error notice shows
    final exhausted = pickFallbackCopy(item.withFile(sameHost720), {dead1080.url, otherHost720.url, sameHost720.url});
    expect(exhausted, isNull);
  });

  test('pickFallbackCopy returns null when there are no alternative copies', () {
    final only = f('http://srv1.bdix/only.mp4', name: 'Only 1080p', q: '1080p');
    final item = PlayItem(title: 'Single Copy', file: only, titleKey: 'movie:single');
    expect(pickFallbackCopy(item, {only.url}), isNull);
  });
}
