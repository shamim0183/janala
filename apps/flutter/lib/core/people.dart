/// Search by actor / director (#148), same rules as packages/core/src/people.ts.
/// Names come from the details already known for a title (cast, director) and from an online
/// filmography; only titles on the viewer's own servers are shown.
library;

import 'dart:math' as math;

import 'catalog.dart';
import 'search.dart' show norm, skeleton;

/// a film or series of a person, from an online filmography
class Work {
  const Work(this.title, {this.year, this.imdbId, this.type});
  final String title;
  final int? year;
  final String? imdbId;

  /// movie | series
  final String? type;
}

/// the films of an actor / director found on the viewer's servers
typedef PeopleHit = ({String name, List<Title> titles});
const PeopleHit noPeople = (name: '', titles: <Title>[]);

/// does the typed text mean this person? "rukh khan" → Shah Rukh Khan; Bangla spelling by its sound
bool isPerson(String q, String name) {
  final nq = norm(q), nn = norm(name);
  if (nq.length < 3 || nn.isEmpty) return false;
  if (nq == nn) return true;
  final words = nn.split(' ');
  if (nq.length >= 4 && nq.split(' ').every(words.contains)) return true;
  // another script or spelling ("শাহরুখ খান", "Shahrukh Khan"): the same consonants, full name only
  final sq = skeleton(q);
  return sq.length >= 4 && sq == skeleton(name);
}

String? _top(Map<String, int> count) => count.isEmpty ? null : (count.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;

/// titles whose known cast / director matches, and that person's name as written there ('' = nobody)
PeopleHit peopleInCatalog(List<Title> catalog, String q) {
  if (norm(q).length < 3) return noPeople;
  final titles = <Title>[];
  final count = <String, int>{};
  final known = <String, bool>{}; // a name is compared once, not once per film
  for (final t in catalog) {
    var hit = false;
    for (final n in [...?t.meta?.cast, ...?t.meta?.director]) {
      if (known[n] ??= isPerson(q, n)) {
        hit = true;
        count[n] = (count[n] ?? 0) + 1;
      }
    }
    if (hit) titles.add(t);
  }
  return (name: _top(count) ?? '', titles: titles);
}

/// the titles on the viewer's servers that are in this filmography (same IMDb id, or same name and year)
List<Title> worksInCatalog(List<Title> catalog, List<Work> works) {
  final ids = {for (final w in works) if (w.imdbId != null) w.imdbId!};
  final byName = <String, List<Work>>{};
  for (final w in works) {
    final n = norm(w.title);
    if (n.isNotEmpty) (byName[n] ??= []).add(w);
  }
  return [
    for (final t in catalog)
      if (t.meta?.imdbId != null
          ? ids.contains(t.meta!.imdbId)
          : (byName[norm(t.title)] ?? const <Work>[]).any((w) =>
              (w.type == null || w.type == (t.type == 'series' ? 'series' : 'movie')) &&
              (t.year != null && w.year != null ? (t.year! - w.year!).abs() <= 1 : norm(t.title).length >= 5)))
        t,
  ];
}

/// one list: titles named like the query, then the person's titles (newest first), then the looser matches
List<Title> mergePeople(String q, List<Title> results, List<Title> people) {
  if (people.isEmpty) return results;
  final nq = norm(q);
  final seen = <String>{};
  return [
    ...results.where((t) => norm(t.title).contains(nq) || (t.meta?.title != null && norm(t.meta!.title!).contains(nq))),
    ...newestFirst(people),
    ...results,
  ].where((t) => seen.add(t.key)).toList();
}

List<Title> newestFirst(List<Title> l) => [...l]..sort((a, b) => (b.year ?? 0).compareTo(a.year ?? 0));

/// which works to look at to be sure the text is a person: not the ones that only have it in their title
List<Work> worksToCheck(String q, List<Work> works, {int max = 4}) {
  final nq = norm(q);
  return works.where((w) => w.imdbId != null && !norm(w.title).contains(nq)).take(max).toList();
}

/// the person's name when at least half of the checked works (two or more) really have them, else null.
/// "khan" or "avatar" also bring back films online, but not one person's films.
String? confirmPerson(String q, List<List<String>> credits) {
  final count = <String, int>{};
  for (final names in credits) {
    for (final n in names.toSet()) {
      if (isPerson(q, n)) count[n] = (count[n] ?? 0) + 1;
    }
  }
  final best = _top(count);
  return best != null && count[best]! >= math.max(math.min(2, credits.length), credits.length / 2) ? best : null;
}

/// the usual spelling of a name, seen in the titles that came back: "shahrukh khan" → "shah rukh khan"
/// (from "Up Close and Personal with Shah Rukh Khan"); null when there is none
String? respell(String q, List<Work> works) {
  final nq = norm(q), sq = skeleton(q);
  if (sq.length < 4) return null;
  for (final w in works) {
    final words = norm(w.title).split(' ');
    for (var n = 2; n <= 4; n++) {
      for (var i = 0; i + n <= words.length; i++) {
        final s = words.sublist(i, i + n).join(' ');
        if (s != nq && skeleton(s) == sq) return s;
      }
    }
  }
  return null;
}
