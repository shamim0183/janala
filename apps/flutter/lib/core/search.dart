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
  const _Query(this.q, this.year, this.words, this.sk);
}

_Query? _prepare(String raw) {
  final nq = norm(raw);
  if (nq.isEmpty) return null;
  final y = RegExp(r'\b(19|20)\d{2}\b').firstMatch(nq)?[0];
  final q = y != null ? nq.replaceFirst(y, '').trim() : nq;
  return _Query(q, y != null ? int.parse(y) : null, q.split(' ').where((w) => w.length > 1).toList(), skeleton(q));
}

String _head(String s, int n) => s.length <= n ? s : s.substring(0, n);

double _scoreText(_Query Q, String nt, String st) {
  final q = Q.q;
  if (q.isEmpty) return 0;
  double s = 0;
  if (nt == q) {
    s = 100;
  } else if (nt.startsWith(q)) {
    s = 80;
  } else if (q.length >= 2 && nt.contains(q)) {
    s = 60;
  } else {
    final hit = Q.words.where((w) => nt.contains(w)).length;
    if (Q.words.isNotEmpty && hit == Q.words.length) {
      s = 55;
    } else if (hit > 0) {
      s = 20 + (25 * hit) / Q.words.length;
    }
    final sq = Q.sk;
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
  var s = _scoreText(Q, p.n, p.sk);
  if (p.mn != null && p.msk != null) s = math.max(s, _scoreText(Q, p.mn!, p.msk!));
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
