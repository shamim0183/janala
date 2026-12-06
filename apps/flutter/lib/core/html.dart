/// Tiny dependency-free HTML helpers (port of packages/core/src/html.ts): never executes anything.
library;

const _ent = {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' ', '#39': "'"};

String decodeEntities(String s) => s.replaceAllMapped(RegExp(r'&(#x?[0-9a-f]+|[a-z]+|#39);', caseSensitive: false), (m) {
      final e = m[1]!;
      final known = _ent[e] ?? _ent[e.toLowerCase()];
      if (known != null) return known;
      if (e.startsWith('#')) {
        final hex = e.length > 1 && (e[1] == 'x' || e[1] == 'X');
        final n = int.tryParse(hex ? e.substring(2) : e.substring(1), radix: hex ? 16 : 10);
        return n != null && n > 0 && n < 0x110000 ? String.fromCharCode(n) : '';
      }
      return m[0]!;
    });

String stripTags(String s) => decodeEntities(s
        .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<[^>]+>'), ' '))
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

String? attr(String tag, String name) {
  final m = RegExp('\\s$name\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s>]+))', caseSensitive: false).firstMatch(tag);
  if (m == null) return null;
  return decodeEntities(m[1] ?? m[2] ?? m[3] ?? '');
}

class Anchor {
  final String href; // absolute
  final String rawHref;
  final String text;
  final String inner;

  /// index in the source html just after </a> (to read text that follows, e.g. autoindex dates)
  final int end;
  const Anchor(this.href, this.rawHref, this.text, this.inner, this.end);
}

final _anchorRe = RegExp(r'<a\b([^>]*)>([\s\S]*?)</a>', caseSensitive: false);

List<Anchor> anchors(String html, String base) {
  final out = <Anchor>[];
  final b = Uri.parse(base);
  for (final m in _anchorRe.allMatches(html)) {
    final raw = attr(' ${m[1]}', 'href');
    if (raw == null || raw.isEmpty || raw.startsWith('javascript:') || raw.startsWith('mailto:') || raw.startsWith('tel:')) continue;
    String href;
    try {
      href = b.resolve(raw).toString();
    } catch (_) {
      continue;
    }
    out.add(Anchor(href, raw, stripTags(m[2]!), m[2]!, m.end));
  }
  return out;
}

String titleOf(String html) => stripTags(RegExp(r'<title[^>]*>([\s\S]*?)</title>', caseSensitive: false).firstMatch(html)?[1] ?? '');
