/// URL helpers + safety rules (port of packages/core/src/net.ts).
library;

const _secretParams = ['session', 'sess', 'token', 'api_key', 'apikey', 'key', 'auth', 'password', 'pass', 'sid', 'phpsessid', 'x-emby-token'];

/// Remove credentials & personal session tokens from a URL (used before sharing).
String stripSecrets(String raw) {
  final u = Uri.parse(raw);
  // keep the other parameters exactly as written (order and encoding)
  final kept = u.query.split('&').where((kv) => kv.isNotEmpty && !_secretParams.contains(Uri.decodeQueryComponent(kv.split('=').first).toLowerCase())).join('&');
  final out = u.replace(userInfo: '', query: kept).removeFragment().toString();
  return kept.isEmpty ? out.replaceFirst(RegExp(r'\?$'), '') : out;
}

const _plainParams = {'type', 'output', 'format', 'country', 'lang', 'language', 'category', 'group', 'raw', 'dl', 'v'};
final _publicHosts = RegExp(r'^(raw|gist)\.githubusercontent\.com$|\.github\.io$', caseSensitive: false);

/// Does this playlist link look like one person's own? (a login or code in the query or in the path)
/// Anything not clearly plain counts as personal: such a link is only used on this device.
/// Same rules as `isPersonalLink` in packages/core/src/net.ts.
bool isPersonalLink(String raw) {
  try {
    final u = Uri.parse(raw);
    if (u.host.isEmpty || u.userInfo.isNotEmpty) return true;
    for (final e in u.queryParametersAll.entries) {
      if (!_plainParams.contains(e.key.toLowerCase()) || e.value.any((v) => v.length > 24)) return true;
    }
    if (_publicHosts.hasMatch(u.host)) return false;
    final seg = u.pathSegments.where((s) => s.isNotEmpty).toList();
    if (seg.any((s) => RegExp(r'^(get|player_api|xmltv)\.php$', caseSensitive: false).hasMatch(s))) return true;
    // /live/<name>/<password>/22.m3u8 · /playlist/<name>/<password>/m3u_plus · /<name>/<password>/22
    if (seg.length >= 4 && RegExp(r'^(live|playlist|movie|series|hls|get)$', caseSensitive: false).hasMatch(seg[seg.length - 4])) return true;
    if (seg.length == 3 && RegExp(r'^\d+(\.\w+)?$').hasMatch(seg[2])) return true;
    return seg.any((s) {
      final code = s.replaceFirst(RegExp(r'\.(m3u8?|txt|php)$', caseSensitive: false), '');
      return code.contains('@') ||
          RegExp(r'^[0-9a-f-]{12,}$', caseSensitive: false).hasMatch(code) ||
          (RegExp(r'^[A-Za-z0-9]{10,}$').hasMatch(code) && RegExp(r'\d').hasMatch(code) && RegExp(r'[A-Za-z]').hasMatch(code)) ||
          RegExp(r'^[\w-]{24,}$').hasMatch(code);
    });
  } catch (_) {
    return true;
  }
}

/// Normalise user input: adds http://, trims, keeps path, drops hash.
String normalizeUrl(String input) {
  var s = input.trim();
  if (s.isEmpty) throw const FormatException('Empty URL');
  if (!RegExp(r'^[a-z]+://', caseSensitive: false).hasMatch(s)) s = 'http://$s';
  var u = Uri.parse(s);
  if (u.scheme != 'http' && u.scheme != 'https') throw const FormatException('Only http/https are supported');
  u = u.removeFragment().replace(host: u.host.toLowerCase());
  if (u.path.isEmpty) u = u.replace(path: '/');
  return u.toString();
}

String origin(String url) {
  final u = Uri.parse(url);
  return '${u.scheme}://${u.authority}/';
}

/// new URL(href, base)
String resolveUrl(String base, String href) => Uri.parse(base).resolve(href).toString();

bool isIPv4(String host) {
  final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(host);
  return m != null && host.split('.').every((p) => int.parse(p) <= 255);
}

/// RFC1918 + CGNAT(100.64/10) — where almost every BDIX server lives.
bool isPrivateIPv4(String host) {
  if (!isIPv4(host)) return false;
  final p = host.split('.').map(int.parse).toList();
  final a = p[0], b = p[1];
  return a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168) || (a == 100 && b >= 64 && b <= 127);
}

/// Development / test switch: allow 127.0.0.1 so the mock servers can be used.
class NetPolicy {
  static bool allowLoopback = false;
}

bool isForbiddenHost(String host) {
  final h = host.toLowerCase().replaceAll(RegExp(r'^\[|\]$'), '');
  if (NetPolicy.allowLoopback && (h == '127.0.0.1' || h == 'localhost')) return false;
  if (h == 'localhost' || h.endsWith('.localhost') || h == '0.0.0.0' || h == '::' || h == '::1') return true;
  if (h.endsWith('.internal') || h == 'metadata.google.internal') return true;
  if (isIPv4(h)) {
    final p = h.split('.').map(int.parse).toList();
    if (p[0] == 127 || p[0] == 0 || (p[0] == 169 && p[1] == 254) || p[0] >= 224) return true;
  }
  if (h.contains(':') && !RegExp(r'^f[cd][0-9a-f]{2}:', caseSensitive: false).hasMatch(h)) return true;
  return false;
}

bool isAllowedServerUrl(String raw) {
  try {
    final u = Uri.parse(raw);
    if (u.scheme != 'http' && u.scheme != 'https') return false;
    if (u.userInfo.isNotEmpty) return false;
    if (isForbiddenHost(u.host)) return false;
    if (raw.length > 512) return false;
    return isPrivateIPv4(u.host) ||
        RegExp(r'^[a-z0-9.-]+\.[a-z]{2,}$', caseSensitive: false).hasMatch(u.host) ||
        isIPv4(u.host) ||
        (NetPolicy.allowLoopback && u.host == 'localhost');
  } catch (_) {
    return false;
  }
}

/// 32-bit multiply that gives the same result on the Dart VM and on the web (like Math.imul)
int _imul(int a, int b) {
  final ah = (a >> 16) & 0xffff, al = a & 0xffff;
  final bh = (b >> 16) & 0xffff, bl = b & 0xffff;
  return ((al * bl) + ((((ah * bl) + (al * bh)) & 0xffff) << 16)) & 0xffffffff;
}

/// FNV-1a 32-bit → base36 (same ids as the TypeScript app)
String hashId(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = (h ^ c) & 0xffffffff;
    h = _imul(h, 0x01000193);
  }
  return h.toRadixString(36);
}

String serverIdFor(String url) {
  final u = Uri.parse(stripSecrets(normalizeUrl(url)));
  return hashId(u.authority + u.path.replaceAll(RegExp(r'/+$'), ''));
}

String decodeName(String s) {
  try {
    return Uri.decodeComponent(s);
  } catch (_) {
    return s;
  }
}

/// Last path segment of a URL, decoded, without trailing slash.
String baseName(String url) {
  final p = Uri.parse(url).path.replaceAll(RegExp(r'/+$'), '');
  return decodeName(p.substring(p.lastIndexOf('/') + 1));
}

/// encodeURI: keeps / ? & = : etc, encodes spaces and non-ASCII
String encodeUri(String s) => Uri.encodeFull(s);

final videoExt = RegExp(r'(?<!\.d)\.(mkv|mp4|m4v|avi|mov|wmv|webm|ts|m2ts|mpg|mpeg|flv|3gp)$', caseSensitive: false);
final imageExt = RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false);
