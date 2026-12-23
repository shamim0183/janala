/// Search by actor / director (#148): first the cast and directors Janala already knows on this device, then the
/// person's filmography from the same movie-info site as the posters. Port of apps/web/src/lib/people.ts.
library;

import '../core/catalog.dart';
import '../core/people.dart';
import '../core/search.dart' show norm, toLatin;
import 'meta.dart';

/// whole = every question was answered; otherwise (line down) the same name is asked again next time
typedef _Found = ({({String name, List<Work> works})? who, bool whole});
final _asked = <String, Future<_Found>>{};

List<String> _names(dynamic v) => v is List ? [for (final e in v) '$e'] : (v is String && v.isNotEmpty ? [v] : const []);

/// the person's best-known films and series (up to 20 each), or null when the text isn't a person's name
Future<_Found> _filmography(String q, {bool again = true}) async {
  var whole = true;
  Future<dynamic> ask(String url) async {
    final r = await metaJson(url);
    if (r == null) whole = false;
    return r;
  }

  Future<List<Work>> list(String type) async {
    final r = await ask('$cinemeta/catalog/$type/top/search=${Uri.encodeComponent(q)}.json');
    return [
      for (final m in (r is Map && r['metas'] is List ? r['metas'] as List : const []).whereType<Map>())
        Work('${m['name'] ?? ''}', year: int.tryParse('${m['releaseInfo'] ?? ''}'.split(RegExp(r'[^0-9]')).first), imdbId: m['id'] as String?, type: type),
    ];
  }

  final found = await Future.wait([list('movie'), list('series')]);
  final works = <Work>[];
  String? name;
  for (final l in found) {
    final check = await Future.wait(worksToCheck(q, l).map((w) => ask('$cinemeta/meta/${w.type}/${w.imdbId}.json')));
    final who = confirmPerson(q, [
      for (final x in check)
        if (x is Map && x['meta'] is Map) [..._names((x['meta'] as Map)['cast']), ..._names((x['meta'] as Map)['director'])],
    ]);
    if (who == null) continue;
    name ??= who;
    works.addAll(l);
  }
  if (name != null) return (who: (name: name, works: works), whole: whole);
  final other = again ? respell(q, found.first) : null;
  if (other == null) return (who: null, whole: whole);
  final r = await _filmography(other, again: false);
  return (who: r.who, whole: whole && r.whole);
}

/// [on] is called with what this device knows, then again with the online list added
Future<void> findPeople(List<Title> catalog, String q, void Function(PeopleHit) on) async {
  final local = peopleInCatalog(catalog, q);
  if (local.titles.isNotEmpty) on((name: local.name, titles: newestFirst(local.titles)));
  // the online list wants the usual English spelling: the known name, or the typed text in Latin letters
  final ask = local.name.isNotEmpty ? local.name : toLatin(q).trim();
  final n = norm(ask);
  // a title's own name, a year or a very short word is not a person: nothing to ask
  if (n.length < 4 || RegExp(r'\d').hasMatch(n) || catalog.any((t) => norm(t.title) == n)) return;
  final (who: web, :whole) = await (_asked[n] ??= _filmography(ask).catchError((_) => (who: null, whole: false)));
  if (!whole) _asked.remove(n);
  if (web == null) return;
  final seen = {for (final t in local.titles) t.key};
  final titles = [...local.titles, ...worksInCatalog(catalog, web.works).where((t) => !seen.contains(t.key))];
  if (titles.isNotEmpty) on((name: web.name, titles: newestFirst(titles)));
}
