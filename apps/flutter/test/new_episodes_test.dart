import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/new_episodes.dart';

/// the same cases as Normal Janala's newEpisodes.test.ts
void main() {
  EpisodeAnswer at(String server, Map<int, List<int>> seasons, {bool partial = false}) =>
      (server: server, episodes: [for (final s in seasons.entries) for (final e in s.value) (s.key, e)], partial: partial);
  const hour = 3600 * 1000;

  test('the first look brings no news, the next episode does', () {
    final a = lookEpisodes(null, [at('A', {1: [1, 2, 3]})], 1);
    expect(a.news, isNull);
    expect(lookEpisodes(a, [at('A', {1: [1, 2, 3]})], 2).news, isNull);
    final b = lookEpisodes(a, [at('A', {1: [1, 2, 3, 4]}), at('A', {1: [4]})], 2);
    expect((b.news!.season, b.news!.episode, b.news!.n), (1, 4, 1));
    final c = lookEpisodes(b, [at('A', {1: [1, 2, 3, 4, 5]})], 3);
    expect((c.news!.episode, c.news!.n, c.news!.at), (4, 2, 3));
    final back = Follow.fromJson(c.toJson())!;
    expect((back.last, back.servers.single, back.news!.n), (10005, 'A', 2));
  });

  test('a server that answers for the first time, a season added late and specials are no news', () {
    final a = lookEpisodes(null, [at('A', {2: [1, 2]})], 1);
    final b = lookEpisodes(a, [at('A', {2: [1, 2]}), at('B', {2: [1, 2, 3]})], 2);
    expect(b.news, isNull);
    expect(lookEpisodes(b, [at('A', {2: [1, 2, 3]})], 3).news, isNull);
    expect(lookEpisodes(a, [at('A', {1: [1, 2], 0: [9], 2: [1, 2]})], 2).news, isNull);
  });

  test('a season whose folder did not answer the first time is no news later', () {
    final a = lookEpisodes(null, [at('A', {1: [1, 2]}, partial: true)], 1);
    final b = lookEpisodes(a, [at('A', {1: [1, 2], 2: [1, 2]})], 2);
    expect(b.news, isNull);
    expect(lookEpisodes(b, [at('A', {1: [1, 2], 2: [1, 2, 3]})], 3).news!.episode, 3);
  });

  test('Home shows favourites with news, newest first, for two weeks', () {
    Follow f(int t) => Follow(at: t, servers: {'A'}, last: 10002, news: EpisodeNews(1, 2, 1, t));
    final all = {'a': f(1), 'b': f(2), 'c': f(3), 'd': const Follow(at: 1, servers: {}, last: 1)};
    expect(NewEpisodes.withNews(all, ['a', 'b', 'd'], 10), ['b', 'a']);
    expect(NewEpisodes.withNews(all, ['a'], 15 * 24 * hour), isEmpty);
    expect(
      NewEpisodes.due({'a': const Follow(at: 0, servers: {}, last: 1), 'b': const Follow(at: 5 * hour, servers: {}, last: 1)}, ['b', 'a', 'x'], 6 * hour),
      ['a', 'x'],
    );
  });
}
