/// নতুন পর্ব: ♥ সিরিজে নতুন পর্ব এলে হোমে দেখায়। কতক্ষণ পরপর খুঁজবে: [NewEpisodes._every]।
///
/// "New episodes" on Home: a favourite (♥) series has an episode after the last one its servers had before
/// (same rules as Normal Janala's newEpisodes.ts).
///
/// How it works:
///  1. A few times a day the app opens the folders of the ♥ series on the viewer's own servers ([NewEpisodes.round]).
///  2. [lookEpisodes] compares what is there with what was there last time. The first look only remembers.
///  3. A later episode becomes news: Home shows the series in the "New episodes" row with a small label.
///  4. Opening the series takes the news away ([NewEpisodes.seen]).
///
/// Everything stays on this device; no server of Janala is asked.
///
/// To look more or less often: [NewEpisodes._every]. To keep the news longer or shorter on Home: [NewEpisodes._keep].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/types.dart';
import '../ui/app.dart' show MyLists, t;
import 'engine.dart';

/// what is new and not seen by the viewer yet: from S[season] E[episode] on, [n] episodes, since [at] (ms)
class EpisodeNews {
  const EpisodeNews(this.season, this.episode, this.n, this.at);
  final int season, episode, n, at;
}

/// what is known about one series
class Follow {
  const Follow({required this.at, required this.servers, required this.last, this.news});

  /// the last look that got an answer (ms)
  final int at;

  /// servers whose episodes are known: a server that answers for the first time brings no news
  final Set<String> servers;

  /// the last episode so far, as one number: season × 10000 + episode
  final int last;
  final EpisodeNews? news;

  Map<String, dynamic> toJson() => {
        'at': at,
        'srv': [...servers],
        'last': last,
        if (news case final x?) 'news': [x.season, x.episode, x.n, x.at],
      };

  static Follow? fromJson(dynamic j) {
    if (j is! Map || j['at'] is! int || j['last'] is! int || j['srv'] is! List) return null;
    final x = j['news'];
    return Follow(
      at: j['at'] as int,
      servers: {for (final s in j['srv'] as List) '$s'},
      last: j['last'] as int,
      news: x is List && x.length == 4 && x.every((v) => v is int) ? EpisodeNews(x[0] as int, x[1] as int, x[2] as int, x[3] as int) : null,
    );
  }
}

/// one server's answer; [partial]: a season's folder did not answer
typedef EpisodeAnswer = ({String server, List<(int season, int episode)> episodes, bool partial});

/// [prev] after the servers' [answers]. Only episodes after the last known one are news: an old season that is added
/// later is not.
Follow lookEpisodes(Follow? prev, List<EpisodeAnswer> answers, int now) {
  final known = {...?prev?.servers};
  final before = prev?.last ?? 0;
  final fresh = <int>{};
  var last = before;
  for (final a in answers) {
    for (final (s, e) in a.episodes) {
      if (s < 1 || s > 999 || e < 1 || e > 9999) continue; // specials, odd file names
      final code = s * 10000 + e;
      if (before > 0 && code > before && known.contains(a.server)) fresh.add(code);
      last = max(last, code);
    }
  }
  for (final a in answers) {
    if (!a.partial && a.episodes.isNotEmpty) known.add(a.server);
  }
  var news = prev?.news;
  if (fresh.isNotEmpty) {
    final first = fresh.reduce(min);
    news = news == null ? EpisodeNews(first ~/ 10000, first % 10000, fresh.length, now) : EpisodeNews(news.season, news.episode, news.n + fresh.length, now);
  }
  return Follow(at: now, servers: known, last: last, news: news);
}

class NewEpisodes {
  NewEpisodes._();

  static const _key = 'new-episodes';
  static const _hour = 3600 * 1000;

  /// one series is looked at again after this long
  static const _every = 6 * _hour;

  /// nobody opened the series for this long: the news is old
  static const _keep = 14 * 24 * _hour;

  /// series key → what is known; Home listens to it
  static ValueNotifier<Map<String, Follow>>? _all;
  static ValueNotifier<Map<String, Follow>> get all => _all ??= ValueNotifier(_read());

  static Map<String, Follow> _read() {
    try {
      final j = jsonDecode(Engine.prefs.getString(_key) ?? '{}') as Map;
      return {
        for (final e in j.entries)
          if (Follow.fromJson(e.value) case final f?) '${e.key}': f,
      };
    } catch (_) {
      return {};
    }
  }

  static void _save(Map<String, Follow> next) {
    all.value = next;
    Engine.prefs.setString(_key, jsonEncode(next));
  }

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  /// favourites with news, the newest first (the Home row)
  static List<String> keys(List<String> favs) => withNews(all.value, favs, _now);

  @visibleForTesting
  static List<String> withNews(Map<String, Follow> all, List<String> favs, int now) =>
      favs.where((k) => all[k]?.news != null && now - all[k]!.news!.at < _keep).toList()..sort((a, b) => all[b]!.news!.at.compareTo(all[a]!.news!.at));

  /// whose turn it is: never looked at first, then the longest ago
  @visibleForTesting
  static List<String> due(Map<String, Follow> all, List<String> favs, int now) =>
      favs.where((k) => all[k] == null || now - all[k]!.at >= _every || all[k]!.at > now).toList()
        ..sort((a, b) => (all[a]?.at ?? 0).compareTo(all[b]?.at ?? 0));

  /// "New S2 E5" / "3 new episodes" on the poster
  static String? label(String key) {
    final x = all.value[key]?.news;
    if (x == null) return null;
    if (x.n == 1) return t('New S${x.season} E${x.episode}', 'নতুন S${x.season} E${x.episode}');
    final bn = '${x.n}'.replaceAllMapped(RegExp(r'\d'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);
    return t('${x.n} new episodes', '$bnটা নতুন পর্ব');
  }

  static List<EpisodeAnswer> _answers(List<(ServerEntry, Resolved)> found) => [
        for (final (server, res) in found)
          if (res.episodes case final list?) (server: server.id, episodes: [for (final e in list) (e.season, e.episode)], partial: res.partial),
      ];

  /// the viewer opened the series: nothing is new any more. [found]: what its servers have now, once they answered
  static void seen(String key, [List<(ServerEntry, Resolved)> found = const []]) {
    final old = all.value[key];
    if (old == null) return;
    final answers = _answers(found);
    if (old.news == null && answers.isEmpty) return;
    final f = answers.isEmpty ? old : lookEpisodes(old, answers, _now);
    _save({...all.value, key: Follow(at: f.at, servers: f.servers, last: f.last)});
  }

  static bool _running = false;

  /// when a series was last asked for since the app opened: one whose servers do not answer waits an hour
  static final _asked = <String, int>{};

  /// [away]: the app is not on screen
  static bool away = false;
  static bool get _busy => away || Engine.playing || Engine.status.value.busy;

  /// first look once the start has calmed down, then whenever a series is due
  static void start() {
    Timer(Duration(seconds: Engine.constrained ? 45 : 15), round);
    Timer.periodic(const Duration(minutes: 10), (_) => round());
  }

  /// one series after the other, so nothing else gets slower
  static Future<void> round() async {
    if (_running || _busy) return;
    _running = true;
    try {
      final favs = MyLists.keys('fav');
      final gone = all.value.keys.where((k) => !favs.contains(k)).toSet();
      if (gone.isNotEmpty) _save({...all.value}..removeWhere((k, _) => gone.contains(k)));
      final series = {
        for (final x in Engine.catalog.value)
          if (x.type == 'series' && favs.contains(x.key)) x.key: x,
      };
      for (final k in due(all.value, series.keys.toList(), _now)) {
        if (_busy) return;
        if (_now - (_asked[k] ?? 0) < _hour) continue;
        _asked[k] = _now;
        final got = _answers(await Engine.resolve(series[k]!));
        if (got.isNotEmpty && MyLists.has('fav', k)) _save({...all.value, k: lookEpisodes(all.value[k], got, _now)});
      }
    } finally {
      _running = false;
    }
  }
}
