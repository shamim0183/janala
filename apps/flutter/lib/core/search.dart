/// Forgiving search for people who type (or SAY) titles in Bangla or English
/// (port of packages/core/src/search.ts): "জেইলার" → "Jailer", "avngers endgam" → "Avengers: Endgame".
library;

import 'dart:math' as math;

import 'catalog.dart';
import 'parse.dart' show fold;

const _bn = {
  'অ': 'o', 'আ': 'a', 'ই': 'i', 'ঈ': 'i', 'উ': 'u', 'ঊ': 'u', 'ঋ': 'ri', 'এ': 'e', 'ঐ': 'oi', 'ও': 'o', 'ঔ': 'ou', //
  'ক': 'k', 'খ': 'kh', 'গ': 'g', 'ঘ': 'gh', 'ঙ': 'ng', 'চ': 'ch', 'ছ': 'ch', 'জ': 'j', 'ঝ': 'jh', 'ঞ': 'n',
  'ট': 't', 'ঠ': 'th', 'ড': 'd', 'ঢ': 'dh', 'ণ': 'n', 'ত': 't', 'থ': 'th', 'দ': 'd', 'ধ': 'dh', 'ন': 'n',
  'প': 'p', 'ফ': 'f', 'ব': 'b', 'ভ': 'bh', 'ম': 'm', 'য': 'j', 'র': 'r', 'ল': 'l', 'শ': 'sh', 'ষ': 'sh', 'স': 's', 'হ': 'h',
  'ড়': 'r', 'ঢ়': 'rh', 'য়': 'y', 'ৎ': 't', 'ং': 'ng', 'ঃ': 'h', 'ঁ': 'n',
  'া': 'a', 'ি': 'i', 'ী': 'i', 'ু': 'u', 'ূ': 'u', 'ৃ': 'ri', 'ে': 'e', 'ৈ': 'oi', 'ো': 'o', 'ৌ': 'ou', '্': '',
  '০': '0', '১': '1', '২': '2', '৩': '3', '৪': '4', '৫': '5', '৬': '6', '৭': '7', '৮': '8', '৯': '9',
  '়': '', // nukta (when ড় is written as ড + ়)
};

const _hi = {
  'अ': 'a', 'आ': 'a', 'इ': 'i', 'ई': 'i', 'उ': 'u', 'ऊ': 'u', 'ऋ': 'ri', 'ए': 'e', 'ऐ': 'ai', 'ओ': 'o', 'औ': 'au', //
  'क': 'k', 'ख': 'kh', 'ग': 'g', 'घ': 'gh', 'ङ': 'n', 'च': 'ch', 'छ': 'ch', 'ज': 'j', 'झ': 'jh', 'ञ': 'n',
  'ट': 't', 'ठ': 'th', 'ड': 'd', 'ढ': 'dh', 'ण': 'n', 'त': 't', 'थ': 'th', 'द': 'd', 'ध': 'dh', 'न': 'n',
  'प': 'p', 'फ': 'f', 'ब': 'b', 'भ': 'bh', 'म': 'm', 'य': 'y', 'र': 'r', 'ल': 'l', 'व': 'v', 'श': 'sh', 'ष': 'sh', 'स': 's', 'ह': 'h',
  'ं': 'n', 'ँ': 'n', 'ः': 'h', 'ा': 'a', 'ि': 'i', 'ी': 'i', 'ु': 'u', 'ू': 'u', 'ृ': 'ri', 'े': 'e', 'ै': 'ai', 'ो': 'o', 'ौ': 'au', '्': '', '़': '',
  '०': '0', '१': '1', '२': '2', '३': '3', '४': '4', '५': '5', '६': '6', '७': '7', '८': '8', '९': '9',
};

/// Bangla and Hindi script → rough Latin, so spoken titles match English file names.
String toLatin(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    b.write(_bn[ch] ?? _hi[ch] ?? ch);
  }
  return b.toString();
}

String norm(String s) => fold(toLatin(s)).replaceAll('&', ' and ').replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

/// consonant skeleton: "jailer" → "jlr", "jeilar" → "jlr"
String skeleton(String s) => norm(s)
    .replaceAll('ph', 'f')
    .replaceAllMapped(RegExp(r'(kh|gh)'), (m) => m[0]![0])
    .replaceAllMapped(RegExp(r'(ch|sh|th|dh|bh|jh)'), (m) => m[0]![0])
    .replaceAll(RegExp(r'[aeiouyw\s]'), '')
    .replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);

int _lev(String a, String b, int max) {
  if ((a.length - b.length).abs() > max) return max + 1;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    var best = i;
    for (var j = 1; j <= b.length; j++) {
      cur[j] = math.min(math.min(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
      if (cur[j] < best) best = cur[j];
    }
    if (best > max) return max + 1;
    prev = cur;
  }
  return prev[b.length];
}

class _Prep {
  final String n, sk;
  final String? mn, msk;
  const _Prep(this.n, this.sk, this.mn, this.msk);
}

final _cache = Expando<_Prep>();
_Prep _prep(Title t) {
  final c = _cache[t];
  if (c != null) return c;
  final n = norm(t.title);
  final mt = t.meta?.title;
  final mn = mt != null ? norm(mt) : '';
  final p = _Prep(n, skeleton(t.title), mn.isNotEmpty && mn != n ? mn : null, mn.isNotEmpty && mn != n ? skeleton(mt!) : null);
  _cache[t] = p;
  return p;
}

class _Query {
  final String q;
  final int? year;
  final List<String> words;
  final String sk;
  /// True when the query explicitly asked for a season ("Signal season 2", "Signal S02").
  final bool wantSeries;
  /// Fallback base title when the user typed a trailing 1-2 digit number ("signal 2" -> "signal").
  final String? baseQ;
  final List<String> baseWords;
  final String baseSk;
  const _Query(
    this.q,
    this.year,
    this.words,
    this.sk, {
    this.wantSeries = false,
    this.baseQ,
    this.baseWords = const [],
    this.baseSk = '',
  });
}

final _reSeasonMarker = RegExp(r'\b(?:season\s*\d{1,2}|s0?\d{1,2})\b');
final _reTrailingNum = RegExp(r'^(.+?)\s+(\d{1,2})$');

_Query? _prepare(String raw) {
  final nq = norm(raw);
  if (nq.isEmpty) return null;
  final y = RegExp(r'\b(19|20)\d{2}\b').firstMatch(nq)?[0];
  var q = y != null ? nq.replaceFirst(y, '').replaceAll(RegExp(r'\s+'), ' ').trim() : nq;
  // Series live as one title per show with all seasons inside; strip explicit season markers
  // ("Signal season 2", "Signal S02") so the show ranks #1 instead of missing the cutoff (#220).
  var wantSeries = false;
  if (_reSeasonMarker.hasMatch(q)) {
    final stripped = q.replaceAll(_reSeasonMarker, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (stripped.isNotEmpty) {
      q = stripped;
      wantSeries = true;
    }
  }
  String? baseQ;
  var baseWords = const <String>[];
  var baseSk = '';
  if (!wantSeries) {
    final m = _reTrailingNum.firstMatch(q);
    if (m != null && m.group(1)!.length >= 2) {
      baseQ = m.group(1)!.trim();
      baseWords = baseQ.split(' ').where((w) => w.length > 1).toList();
      baseSk = skeleton(baseQ);
    }
  }
  return _Query(
    q,
    y != null ? int.parse(y) : null,
    q.split(' ').where((w) => w.length > 1).toList(),
    skeleton(q),
    wantSeries: wantSeries,
    baseQ: baseQ,
    baseWords: baseWords,
    baseSk: baseSk,
  );
}

String _head(String s, int n) => s.length <= n ? s : s.substring(0, n);

double _scoreText(String q, List<String> words, String sq, String nt, String st) {
  if (q.isEmpty) return 0;
  double s = 0;
  if (nt == q) {
    s = 100;
  } else if (nt.startsWith(q)) {
    s = 80;
  } else if (q.length >= 2 && nt.contains(q)) {
    s = 60;
  } else {
    final hit = words.where((w) => nt.contains(w)).length;
    if (words.isNotEmpty && hit == words.length) {
      s = 55;
    } else if (hit > 0) {
      s = 20 + (25 * hit) / words.length;
    }
    // typo-tolerant matching is the expensive part: only for titles that start alike
    if (sq.length >= 2 && st.isNotEmpty && st[0] == sq[0]) {
      if (st == sq) {
        s = math.max(s, 70);
      } else if (st.startsWith(sq)) {
        s = math.max(s, 50);
      } else {
        final d = _lev(sq, _head(st, sq.length + 1), 2);
        if (d <= math.max(1, sq.length ~/ 4)) s = math.max(s, 40.0 - d * 5);
      }
    }
    if (q.length >= 4 && nt.isNotEmpty && nt[0] == q[0] && s < 45) {
      final d = _lev(q, _head(nt, q.length + 2), 3);
      if (d <= 2) s = math.max(s, 45.0 - d * 5);
    }
  }
  return s;
}

double _score(_Query Q, Title t) {
  final p = _prep(t);
  // year-only search (e.g. "2026") matches titles from that year
  if (Q.q.isEmpty && Q.year != null) return t.year == Q.year ? 60.0 : 0;
  var s = _scoreText(Q.q, Q.words, Q.sk, p.n, p.sk);
  if (p.mn != null && p.msk != null) s = math.max(s, _scoreText(Q.q, Q.words, Q.sk, p.mn!, p.msk!));
  // "signal 2": still prefer an exact "Pushpa 2" sequel (100), while letting series "Signal"
  // surface cleanly (90) when Season 2 is stored inside the single "Signal" series entry (#220).
  if (Q.baseQ != null && t.type == 'series') {
    var bs = _scoreText(Q.baseQ!, Q.baseWords, Q.baseSk, p.n, p.sk);
    if (p.mn != null && p.msk != null) bs = math.max(bs, _scoreText(Q.baseQ!, Q.baseWords, Q.baseSk, p.mn!, p.msk!));
    if (bs >= 55) s = math.max(s, (bs * 0.9).roundToDouble());
  }
  if (s > 0 && Q.wantSeries && t.type == 'series') s += 8;
  if (s > 0 && Q.year != null && t.year == Q.year) s += 15;
  return s;
}

List<Title> search(List<Title> catalog, String q, {int limit = 60}) {
  final Q = _prepare(q);
  if (Q == null) return [];
  final out = <(Title, double)>[];
  for (final t in catalog) {
    final s = _score(Q, t);
    if (s >= 30) out.add((t, s));
  }
  out.sort((a, b) {
    final c = b.$2.compareTo(a.$2);
    if (c != 0) return c;
    final y = (b.$1.year ?? 0).compareTo(a.$1.year ?? 0);
    if (y != 0) return y;
    final add = (b.$1.addedAt ?? 0).compareTo(a.$1.addedAt ?? 0);
    if (add != 0) return add;
    return b.$1.sources.length.compareTo(a.$1.sources.length);
  });
  return out.take(limit).map((e) => e.$1).toList();
}

/// Ultra-fast (< 2 ms) in-memory autocomplete suggestions for TV typing: zero Isolate copying,
/// zero image decoding, zero network calls. Prefers exact/prefix matches, then word-start matches.
List<String> suggestTitles(List<Title> catalog, String raw, {int limit = 8}) {
  final q = norm(raw);
  if (q.isEmpty) return const [];
  final wordQ = ' $q';
  final best = <String, (String name, int tier, int year, int sources)>{};
  for (final t in catalog) {
    final p = _prep(t);
    int tier = 0;
    if (p.n == q || p.mn == q) {
      tier = 3;
    } else if (p.n.startsWith(q) || (p.mn != null && p.mn!.startsWith(q))) {
      tier = 2;
    } else if (q.length >= 2 && (p.n.contains(wordQ) || (p.mn != null && p.mn!.contains(wordQ)))) {
      tier = 1;
    }
    if (tier == 0) continue;
    final name = t.name.trim();
    if (name.isEmpty) continue;
    final key = name.toLowerCase();
    final y = t.year ?? 0;
    final src = t.sources.length;
    final prev = best[key];
    if (prev == null || tier > prev.$2 || (tier == prev.$2 && (y > prev.$3 || (y == prev.$3 && src > prev.$4)))) {
      best[key] = (name, tier, y, src);
    }
  }
  if (best.isEmpty) return const [];
  final list = best.values.toList()
    ..sort((a, b) {
      final tc = b.$2.compareTo(a.$2);
      if (tc != 0) return tc;
      final sc = b.$4.compareTo(a.$4);
      if (sc != 0) return sc;
      final yc = b.$3.compareTo(a.$3);
      if (yc != 0) return yc;
      return a.$1.length.compareTo(b.$1.length);
    });
  return list.take(limit).map((e) => e.$1).toList();
}
