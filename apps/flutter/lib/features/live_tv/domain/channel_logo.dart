/// Channel logos that are really one playlist's stamp (e.g. an "IPTV NETWORK" picture put on thousands of
/// channels) tell the viewer nothing. A logo picture used by many different channel names is treated as no
/// logo: another copy of the channel with its own logo is used, else the channel's name is shown.
/// Same rule as Normal Janala (apps/web/src/lib/channelLogo.ts).
library;

import '../../../core/types.dart';

/// a picture shared by this many different channel names is a playlist stamp, not a channel's logo
const kGenericLogoNames = 6;

final _cache = Expando<Set<String>>();

/// logo addresses used by [kGenericLogoNames] or more different channel names in [all] (cached per list)
Set<String> genericLogos(List<Channel> all) {
  final hit = _cache[all];
  if (hit != null) return hit;
  final names = <String, Set<String>>{};
  for (final c in all) {
    final l = c.logo;
    if (l == null || l.isEmpty) continue;
    final n = c.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u0980-\u09ff]'), '');
    (names[l] ??= <String>{}).add(n);
  }
  final out = {for (final e in names.entries) if (e.value.length >= kGenericLogoNames) e.key};
  _cache[all] = out;
  return out;
}

/// the channel's own logo, or null when it has none / only a playlist stamp
String? realLogo(Channel c, Set<String> generic) {
  final l = c.logo;
  if (l == null || l.isEmpty || generic.contains(l)) return null;
  return l;
}

/// the copy to show for a group of copies: keeps [picked]'s address, takes a real logo from another copy
Channel withBestLogo(Channel picked, List<Channel> copies, Set<String> generic) {
  if (realLogo(picked, generic) != null) return picked;
  for (final x in copies) {
    final l = realLogo(x, generic);
    if (l != null) return Channel(id: picked.id, serverId: picked.serverId, name: picked.name, url: picked.url, logo: l, category: picked.category);
  }
  // no real logo anywhere: drop the stamp so the name shows
  return picked.logo == null ? picked : Channel(id: picked.id, serverId: picked.serverId, name: picked.name, url: picked.url, category: picked.category);
}

/// short name for a tile without a logo: "Star Movies HD" → "Star Movies", "T Sports (1080p)" → "T Sports"
String tileName(String name) {
  final s = name
      .replaceFirst(RegExp(r'^\s*\d+[\s.\-_:)\]]+'), '')
      .replaceAll(RegExp(r'\([^)]*\)|\[[^\]]*\]'), ' ')
      .replaceAll(RegExp(r'\b(HD|FHD|UHD|SD|4K|720p|1080p)\b', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return s.isEmpty ? name.trim() : s;
}
