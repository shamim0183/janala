/// Domain logic for ranking sports channels on the user's own ISP IPTV first.
library;

import '../../../core/types.dart';
import '../../../ui/football.dart';

const Map<String, List<String>> leagueChannelKeywords = {
  'eng.1': ['star sports select 1', 'star sports select 2', 'star sports select', 'star sports 1', 'bein sports', 't sports'],
  'uefa.champions': ['sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 5', 'sony ten 5', 'sony sports', 'bein sports', 't sports'],
  'uefa.europa': ['sony sports ten 2', 'sony ten 2', 'sony sports ten 1', 'sony ten 1', 'sony sports ten 5', 'sony ten 5', 'sony sports', 'bein sports', 't sports'],
  'esp.1': ['t sports', 'sports 18', 'bein sports', 'sony sports', 'star sports'],
  'ita.1': ['sony sports ten 2', 'sony ten 2', 'sony sports', 'bein sports', 't sports', 'star sports'],
  'ger.1': ['sony sports ten 2', 'sony ten 2', 'sony sports', 'bein sports', 't sports', 'star sports'],
  'fra.1': ['bein sports', 'sports 18', 'sony sports', 't sports', 'star sports'],
  'cricket': ['t sports', 'gazi tv', 'gtv', 'star sports 1', 'star sports 2', 'star sports', 'sony sports', 'ptv sports', 'a sports', 'willow'],
};

final RegExp _sportRe = RegExp(
  r'\b(sport|sports|espn|bein|tsport|t sport|sony ten|star sport|ptv sport|a sport|gtv|gazi|football|soccer|willow|eurosport)\b',
  caseSensitive: false,
);

/// True when the channel URL looks like a local ISP / BDIX IPTV IP (rather than a global public playlist).
bool isLocalIspChannelUrl(String url) {
  final uri = Uri.tryParse(url);
  final host = uri?.host.toLowerCase() ?? '';
  if (host.isEmpty) return false;
  if (host.endsWith('.bd') || host.endsWith('.local')) return true;
  final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(host);
  if (m == null) return false;
  final a = int.tryParse(m.group(1)!) ?? 0;
  final b = int.tryParse(m.group(2)!) ?? 0;
  if (a == 10 || a == 103) return true; // Private ISP / BD APNIC BDIX ranges
  if (a == 172 && b >= 16 && b <= 31) return true;
  if (a == 192 && b == 168) return true;
  if (a == 100 && b >= 64 && b <= 127) return true; // CGNAT ISP IPTV
  return true; // Direct numeric IPv4 IPTV servers in BD are overwhelmingly local ISP
}

/// Returns ordered unique candidate channels for [match], prioritizing local ISP IPTV channels first.
List<Channel> pickMatchCandidates(FbMatch match, List<Channel> all, {int limit = 12}) {
  final prefs = leagueChannelKeywords[match.code] ?? const ['t sports', 'sony sports', 'star sports', 'bein sports'];
  final scored = <(Channel, int)>[];
  final seenIds = <String>{};

  for (var i = 0; i < all.length; i++) {
    final c = all[i];
    if (!seenIds.add(c.id)) continue;
    final nameLow = c.name.toLowerCase();
    var kwRank = -1;
    for (var k = 0; k < prefs.length; k++) {
      if (nameLow.contains(prefs[k])) {
        kwRank = k;
        break;
      }
    }
    final isSport = kwRank >= 0 || _sportRe.hasMatch('${c.name} ${c.category ?? ''}');
    if (!isSport) continue;

    final localBonus = isLocalIspChannelUrl(c.url) ? 1000 : 0;
    final kwScore = kwRank >= 0 ? (200 - kwRank * 10) : 20;
    // Slight preference for channels earlier in Engine.channels (which is already sorted by fastest ISP server)
    final orderBonus = (50 - (i ~/ 200)).clamp(0, 50);
    scored.add((c, localBonus + kwScore + orderBonus));
  }

  scored.sort((a, b) => b.$2.compareTo(a.$2));
  return scored.take(limit).map((e) => e.$1).toList();
}
