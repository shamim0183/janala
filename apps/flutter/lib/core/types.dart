/// Data types shared by the scanner, the catalog and the screens (port of packages/core/src/types.ts).
library;

class ServerEntry {
  final String id;
  final String url;

  /// h5ai | autoindex | emby | jellyfin | livetv | m3u | cms | flixhub | softin | portal
  final String kind;
  String name;
  List<String> roots;

  /// personal login for Emby/Jellyfin — stays on this phone
  Map<String, String> secret;
  bool? reachable;
  int? latencyMs;
  int? lastScan;
  /// when a full read of this server last started (a big one takes minutes; if the app is
  /// closed half-way it isn't started over on the next open)
  int? lastTry;
  String source; // user | directory | discovered
  bool enabled;

  /// a playlist (m3u) the viewer chose to share with everyone; otherwise it stays on this device
  bool shared;

  ServerEntry({
    required this.id,
    required this.url,
    required this.kind,
    required this.name,
    List<String>? roots,
    Map<String, String>? secret,
    this.reachable,
    this.latencyMs,
    this.lastScan,
    this.lastTry,
    this.source = 'directory',
    this.enabled = true,
    this.shared = false,
  })  : roots = roots ?? [],
        secret = secret ?? {};

  bool get isLive => kind == 'livetv' || kind == 'm3u';

  factory ServerEntry.fromJson(Map<String, dynamic> j) => ServerEntry(
        id: '${j['id']}',
        url: '${j['url']}',
        kind: '${j['kind']}',
        name: '${j['name'] ?? j['url']}',
        roots: (j['roots'] as List?)?.map((e) => '$e').toList(),
        secret: (j['secret'] as Map?)?.map((k, v) => MapEntry('$k', '$v')),
        reachable: j['reachable'] as bool?,
        latencyMs: (j['latencyMs'] as num?)?.toInt(),
        lastScan: (j['lastScan'] as num?)?.toInt(),
        lastTry: (j['lastTry'] as num?)?.toInt(),
        source: '${j['source'] ?? 'directory'}',
        enabled: j['enabled'] != false,
        shared: j['shared'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'url': url,
        'kind': kind,
        'name': name,
        if (roots.isNotEmpty) 'roots': roots,
        if (secret.isNotEmpty) 'secret': secret,
        if (reachable != null) 'reachable': reachable,
        if (latencyMs != null) 'latencyMs': latencyMs,
        if (lastScan != null) 'lastScan': lastScan,
        if (lastTry != null) 'lastTry': lastTry,
        'source': source,
        'enabled': enabled,
        if (shared) 'shared': true,
      };
}

class Sub {
  final String url, label;
  const Sub(this.url, this.label);
  Map<String, dynamic> toJson() => {'url': url, 'label': label};
  factory Sub.fromJson(Map<String, dynamic> j) => Sub('${j['url']}', '${j['label']}');
}

class MediaFile {
  final String url, name;
  final int? size;
  final String? quality;

  /// hls | file | dash | web
  final String format;
  List<Sub> subs;
  MediaFile({required this.url, required this.name, this.size, this.quality, this.format = 'file', List<Sub>? subs}) : subs = subs ?? [];

  Map<String, dynamic> toJson() => {
        'url': url,
        'name': name,
        if (size != null) 'size': size,
        if (quality != null) 'quality': quality,
        'format': format,
        if (subs.isNotEmpty) 'subs': subs.map((s) => s.toJson()).toList(),
      };
  factory MediaFile.fromJson(Map<String, dynamic> j) => MediaFile(
        url: '${j['url']}',
        name: '${j['name']}',
        size: (j['size'] as num?)?.toInt(),
        quality: j['quality'] as String?,
        format: '${j['format'] ?? 'file'}',
        subs: (j['subs'] as List?)?.whereType<Map>().map((s) => Sub.fromJson(Map<String, dynamic>.from(s))).toList(),
      );
}

/// One title as seen on ONE server. The catalog merges these across servers.
class RawItem {
  final String serverId;

  /// unique within the server (path, id, slug …)
  final String ref;
  final String title;
  final int? year;

  /// movie | series
  final String type;
  final List<String> categories;
  String? poster;
  final List<String> posterCandidates;

  /// epoch ms when this title appeared on the server
  final int? addedAt;
  final String? quality;
  final List<String> tags;
  final int hits;
  List<MediaFile>? files;

  RawItem({
    required this.serverId,
    required this.ref,
    required this.title,
    this.year,
    required this.type,
    List<String>? categories,
    this.poster,
    List<String>? posterCandidates,
    this.addedAt,
    this.quality,
    List<String>? tags,
    this.hits = 0,
    this.files,
  })  : categories = categories ?? [],
        posterCandidates = posterCandidates ?? [],
        tags = tags ?? [];

  Map<String, dynamic> toJson() => {
        's': serverId,
        'r': ref,
        't': title,
        if (year != null) 'y': year,
        'k': type,
        if (categories.isNotEmpty) 'c': categories,
        if (poster != null) 'p': poster,
        if (posterCandidates.isNotEmpty) 'pc': posterCandidates,
        if (addedAt != null) 'a': addedAt,
        if (quality != null) 'q': quality,
        if (tags.isNotEmpty) 'g': tags,
        if (hits != 0) 'h': hits,
        if (files != null) 'f': files!.map((f) => f.toJson()).toList(),
      };

  factory RawItem.fromJson(Map<String, dynamic> j) => RawItem(
        serverId: '${j['s']}',
        ref: '${j['r']}',
        title: '${j['t']}',
        year: (j['y'] as num?)?.toInt(),
        type: '${j['k']}',
        categories: (j['c'] as List?)?.map((e) => '$e').toList(),
        poster: j['p'] as String?,
        posterCandidates: (j['pc'] as List?)?.map((e) => '$e').toList(),
        addedAt: (j['a'] as num?)?.toInt(),
        quality: j['q'] as String?,
        tags: (j['g'] as List?)?.map((e) => '$e').toList(),
        hits: (j['h'] as num?)?.toInt() ?? 0,
        files: (j['f'] as List?)?.whereType<Map>().map((f) => MediaFile.fromJson(Map<String, dynamic>.from(f))).toList(),
      );
}

class Episode {
  final int season, episode;
  final String title;
  final List<MediaFile> files;
  const Episode({required this.season, required this.episode, required this.title, required this.files});
}

class Channel {
  final String id, serverId, name, url;
  final String? logo, category;
  const Channel({required this.id, required this.serverId, required this.name, required this.url, this.logo, this.category});
  Map<String, dynamic> toJson() => {'id': id, 's': serverId, 'n': name, 'u': url, if (logo != null) 'l': logo, if (category != null) 'c': category};
  factory Channel.fromJson(Map<String, dynamic> j) =>
      Channel(id: '${j['id']}', serverId: '${j['s']}', name: '${j['n']}', url: '${j['u']}', logo: j['l'] as String?, category: j['c'] as String?);
}

class DirEntry {
  final String name;

  /// absolute URL
  final String url;
  final bool isDir;
  final int? size;
  final int? mtime;
  const DirEntry({required this.name, required this.url, required this.isDir, this.size, this.mtime});
}

/// What a title page needs to play: files (movie) or episodes (series), maybe a poster.
class Resolved {
  final List<MediaFile> files;
  final List<Episode>? episodes;
  final String? poster;

  /// a season's folder did not answer: episodes are missing
  final bool partial;
  const Resolved({this.files = const [], this.episodes, this.poster, this.partial = false});
}

/// Details from Cinemeta (IMDb) / TMDB.
class Meta {
  final String? imdbId, title, poster, backdrop, overview, runtime, trailer;
  final int? year;
  final double? rating;
  final List<String> genres, cast, director;
  const Meta({
    this.imdbId,
    this.title,
    this.poster,
    this.backdrop,
    this.overview,
    this.runtime,
    this.trailer,
    this.year,
    this.rating,
    this.genres = const [],
    this.cast = const [],
    this.director = const [],
  });

  Map<String, dynamic> toJson() => {
        if (imdbId != null) 'imdbId': imdbId,
        if (title != null) 'title': title,
        if (poster != null) 'poster': poster,
        if (backdrop != null) 'backdrop': backdrop,
        if (overview != null) 'overview': overview,
        if (runtime != null) 'runtime': runtime,
        if (trailer != null) 'trailer': trailer,
        if (year != null) 'year': year,
        if (rating != null) 'rating': rating,
        if (genres.isNotEmpty) 'genres': genres,
        if (cast.isNotEmpty) 'cast': cast,
        if (director.isNotEmpty) 'director': director,
      };

  factory Meta.fromJson(Map<String, dynamic> j) {
    List<String> l(dynamic v) => v is List ? v.map((e) => '$e').toList() : (v is String && v.isNotEmpty ? [v] : const []);
    return Meta(
      imdbId: j['imdbId'] as String?,
      title: j['title'] as String?,
      poster: j['poster'] as String?,
      backdrop: j['backdrop'] as String?,
      overview: j['overview'] as String?,
      runtime: j['runtime'] as String?,
      trailer: j['trailer'] as String?,
      year: (j['year'] as num?)?.toInt(),
      rating: (j['rating'] as num?)?.toDouble(),
      genres: l(j['genres']),
      cast: l(j['cast']),
      director: l(j['director']),
    );
  }
}
