/// Domain logic for ranking sports channels on the user's own ISP IPTV first,
/// with hyphen-safe name normalization and series/team-aware broadcaster matching.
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
  'cricket': ['star sports 1', 'star sports 2', 't sports', 'sony sports ten 5', 'sony sports ten 1', 'sony sports', 'ptv sports', 'a sports', 'willow', 'gazi tv', 'gtv'],
};

final RegExp _sportRe = RegExp(
  r'\b(sport|sports|espn|bein|tsport|t sport|sony ten|star sport|ptv sport|a sport|gtv|gazi|football|soccer|willow|eurosport|supersport|sky sport|fox cricket)\b',
  caseSensitive: false,
);

/// Normalizes hyphens, underscores, and extra punctuation so `T-SPORTS-HD` matches `t sports`.
String normalizeChannelName(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

/// Picks broadcaster preference order tailored to the specific match league & teams.
List<String> keywordsForMatch(FbMatch match) {
  if (match.code != 'cricket') {
    return leagueChannelKeywords[match.code] ?? const ['t sports', 'sony sports', 'star sports', 'bein sports'];
  }
  final text = normalizeChannelName('${match.league} ${match.home} ${match.away}');
  if (RegExp(r'\b(ban|bangladesh|bpl)\b').hasMatch(text)) {
    return const ['t sports', 'gazi tv', 'gtv', 'star sports 1', 'sony sports'];
  }
  if (RegExp(r'\b(pak|pakistan|psl)\b').hasMatch(text)) {
    return const ['ptv sports', 'a sports', 't sports', 'sony sports ten 5', 'star sports 1'];
  }
  if (RegExp(r'\b(ilt20|uae|t10|abu dhabi)\b').hasMatch(text)) {
    return const ['t sports', 'sony sports ten 5', 'sony sports ten 2', 'star sports 1', 'ptv sports'];
  }
  if (RegExp(r'\b(england|eng|south africa|sa|sri lanka|sl|west indies|wi|csa)\b').hasMatch(text)) {
    return const ['sony sports ten 5', 'sony sports ten 1', 'sony sports ten 2', 'sony sports', 'star sports 2', 'star sports 1', 'supersport', 't sports'];
  }
  if (RegExp(r'\b(australia|aus|new zealand|nz|india|ind|ipl|bbl|icc|world cup)\b').hasMatch(text)) {
    return const ['star sports 1', 'star sports 2', 'star sports select 1', 'star sports select 2', 'star sports', 't sports', 'willow', 'sony sports'];
  }
  return leagueChannelKeywords['cricket']!;
}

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

/// Domestic first-class tournaments that are not televised on BD/South-Asia IPTV sports channels.
bool isUnbroadcastDomestic(FbMatch match) {
  if (match.code != 'cricket') return false;
  final text = normalizeChannelName('${match.league} ${match.home} ${match.away}');
  return RegExp(r'\b(csa 4 day|logan cup|plunket shield|sheffield shield|ranji trophy|duleep trophy|quaid e azam)\b').hasMatch(text);
}

/// Short host/IP label for display on verified active ISP match cards.
String channelHostLabel(String url) => Uri.tryParse(url)?.host ?? '';

/// Collapses messy M3U group-title strings (`News;Sports`, `SPORTS CHANNELS`, `Undefined`) into clean categories.
String cleanLiveCategory(String? raw) {
  final l = (raw ?? '').toLowerCase().trim();
  if (l.isEmpty || l == 'undefined' || l == 'uncategorized' || l == 'unknown') return 'Other';
  if (l.contains('sport') || l.contains('cricket') || l.contains('football')) return 'Sports';
  if (l.contains('bangla') || l == 'bd' || l.contains('bengali')) return 'Bangla';
  if (l.contains('news')) return 'News';
  if (l.contains('movie') || l.contains('cinema') || l.contains('film')) return 'Movies';
  if (l.contains('kid') || l.contains('cartoon') || l.contains('anim')) return 'Kids';
  if (l.contains('hindi') || l.contains('india') || l.contains('bollywood')) return 'Hindi / India';
  if (l.contains('english') || l.contains('hollywood')) return 'English';
  if (l.contains('music')) return 'Music';
  if (l.contains('docu') || l.contains('science') || l.contains('nature') || l.contains('history')) return 'Documentary';
  if (l.contains('islam') || l.contains('relig') || l.contains('quran')) return 'Islamic';
  if (l.contains('entertain') || l.contains('general') || l.contains('drama') || l.contains('lifestyle')) return 'Entertainment';
  return 'Other';
}

/// Returns ordered unique candidate channels for [match] that STRICTLY match the match's broadcaster
/// (never falls back to unrelated golf/wrestling/generic sports channels).
List<Channel> pickMatchCandidates(FbMatch match, List<Channel> all, {int limit = 12}) {
  if (isUnbroadcastDomestic(match)) return const [];
  final prefs = keywordsForMatch(match);
  final scored = <(Channel, int)>[];
  final seenIds = <String>{};

  for (var i = 0; i < all.length; i++) {
    final c = all[i];
    if (!seenIds.add(c.id)) continue;
    final normName = normalizeChannelName(c.name);
    final padded = ' $normName ';
    var kwRank = -1;
    for (var k = 0; k < prefs.length; k++) {
      if (padded.contains(' ${prefs[k]} ')) {
        kwRank = k;
        break;
      }
    }
    // Strict broadcaster match only: never open random unrelated sports/wrestling channels!
    if (kwRank < 0) continue;

    final localBonus = isLocalIspChannelUrl(c.url) ? 1000 : 0;
    final kwScore = 300 - kwRank * 20;
    final orderBonus = (50 - (i ~/ 200)).clamp(0, 50);
    scored.add((c, localBonus + kwScore + orderBonus));
  }

  scored.sort((a, b) => b.$2.compareTo(a.$2));
  return scored.take(limit).map((e) => e.$1).toList();
}
