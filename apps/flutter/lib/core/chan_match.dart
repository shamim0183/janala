/// Forgiving channel search: typed or spoken, English or Bangla, a little misheard.
/// "duranto", "দুরন্ত টিভি", "duronto tv" all find "Duronto TV". (Same rules as Normal Janala.)
library;

const _bn = <String, String>{
  'অ': 'o', 'আ': 'a', 'ই': 'i', 'ঈ': 'i', 'উ': 'u', 'ঊ': 'u', 'ঋ': 'ri', 'এ': 'e', 'ঐ': 'oi', 'ও': 'o', 'ঔ': 'ou',
  'া': 'a', 'ি': 'i', 'ী': 'i', 'ু': 'u', 'ূ': 'u', 'ৃ': 'ri', 'ে': 'e', 'ৈ': 'oi', 'ো': 'o', 'ৌ': 'ou',
  'ক': 'k', 'খ': 'kh', 'গ': 'g', 'ঘ': 'gh', 'ঙ': 'ng', 'চ': 'ch', 'ছ': 'ch', 'জ': 'j', 'ঝ': 'jh', 'ঞ': 'n',
  'ট': 't', 'ঠ': 'th', 'ড': 'd', 'ঢ': 'dh', 'ণ': 'n', 'ত': 't', 'থ': 'th', 'দ': 'd', 'ধ': 'dh', 'ন': 'n',
  'প': 'p', 'ফ': 'f', 'ব': 'b', 'ভ': 'v', 'ম': 'm', 'য': 'j', 'র': 'r', 'ল': 'l', 'শ': 'sh', 'ষ': 'sh', 'স': 's', 'হ': 'h',
  'ড়': 'r', 'ঢ়': 'r', 'য়': 'y', 'ৎ': 't', 'ং': 'ng', 'ঃ': 'h', 'ঁ': '', '্': '',
  '০': '0', '১': '1', '২': '2', '৩': '3', '৪': '4', '৫': '5', '৬': '6', '৭': '7', '৮': '8', '৯': '9',
};
const _words = <String, String>{
  'টিভি': 'tv', 'tivi': 'tv', 'tee vee': 'tv', 'চ্যানেল': 'channel', 'নিউজ': 'news',
  'স্পোর্টস': 'sports', 'মুভি': 'movie', 'মিউজিক': 'music', 'কার্টুন': 'cartoon', 'বাংলা': 'bangla', 'জি': 'zee', 'স্টার': 'star', 'সনি': 'sony',
};

String latin(String s) {
  var t = s.toLowerCase();
  _words.forEach((w, r) => t = t.replaceAll(w, r));
  final b = StringBuffer();
  for (final ch in t.runes.map(String.fromCharCode)) {
    b.write(_bn[ch] ?? ch);
  }
  return b.toString().replaceAll('&', ' and ').replaceAll(RegExp(r'[^a-z0-9 ]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// sound skeleton: no vowels, letters that sound alike merged
String _skel(String s) => s
    .replaceAll('ph', 'f')
    .replaceAll(RegExp(r'bh|v|w'), 'b')
    .replaceAll(RegExp(r'kh|q|c(?!h)'), 'k')
    .replaceAll('gh', 'g')
    .replaceAll('ch', 'c')
    .replaceAll(RegExp(r'jh|z'), 'j')
    .replaceAll('sh', 's')
    .replaceAll('th', 't')
    .replaceAll('dh', 'd')
    .replaceAll(RegExp(r'[aeiouy ]'), '')
    .replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);

int _dist(String a, String b) {
  if ((a.length - b.length).abs() > 3) return 9;
  final d = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    var prev = d[0];
    d[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final tmp = d[j];
      d[j] = [d[j] + 1, d[j - 1] + 1, prev + (a[i - 1] == b[j - 1] ? 0 : 1)].reduce((x, y) => x < y ? x : y);
      prev = tmp;
    }
  }
  return d[b.length];
}

/// 0 = no match; higher = better
int score(String name, String query) {
  final q = latin(query);
  if (q.isEmpty) return 0;
  final n = latin(name);
  if (n == q) return 100;
  if (n.startsWith(q)) return 90;
  if (n.contains(q)) return 80;
  final nTok = n.split(' ');
  var total = 0;
  for (final w in q.split(' ').where((w) => w.isNotEmpty)) {
    var best = 0;
    final sw = _skel(w);
    for (final t in nTok) {
      if (t.startsWith(w)) {
        best = best > 10 ? best : 10;
      } else if (sw.isNotEmpty && _skel(t).startsWith(sw)) {
        best = best > 8 ? best : 8;
      } else if (w.length >= 4 && _dist(w, t.length > w.length + 1 ? t.substring(0, w.length + 1) : t) <= (w.length >= 7 ? 2 : 1)) {
        best = best > 6 ? best : 6;
      } else if (sw.length >= 3 && _dist(sw, _skel(t)) <= 1) {
        best = best > 5 ? best : 5;
      }
    }
    if (best == 0 && w.length > 2) return 0; // every real word has to match something
    total += best;
  }
  if (total == 0) {
    final a = _skel(q), b = _skel(n);
    if (a.length >= 3 && (b.contains(a) || _dist(a, b.length > a.length ? b.substring(0, a.length) : b) <= 1)) return 40;
  }
  return total > 0 ? 20 + total : 0;
}

/// best-first items for any of the heard guesses
List<T> searchByName<T>(List<T> items, String Function(T) name, List<String> queries) {
  final qs = queries.map((q) => q.trim()).where((q) => q.isNotEmpty).toList();
  if (qs.isEmpty) return items;
  final scored = <(T, int)>[];
  for (final c in items) {
    var s = 0;
    for (final q in qs) {
      final v = score(name(c), q);
      if (v > s) s = v;
    }
    if (s > 0) scored.add((c, s));
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final x in scored) x.$1];
}
