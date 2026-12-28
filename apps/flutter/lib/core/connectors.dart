/// Every server kind behind one interface: scan → titles, resolve → files/episodes, channels → live TV.
/// (ports of connectors/media-server.ts and live.ts; folder servers are in dirwalk.dart)
library;

import 'dart:async';
import 'dart:convert';

import 'dirwalk.dart';
import 'http.dart';
import 'net.dart';
import 'parse.dart';
import 'types.dart';

/// Server kinds this app can read today.
const supportedKinds = {'h5ai', 'autoindex', 'emby', 'jellyfin', 'livetv', 'm3u'};

Stream<RawItem> scanServer(Ctx ctx, ServerEntry s, {bool Function()? cancelled, void Function(ScanProgress p)? onProgress}) {
  switch (s.kind) {
    case 'h5ai':
    case 'autoindex':
      return walkDirectory(ctx, s, cancelled: cancelled, onProgress: onProgress);
    case 'emby':
    case 'jellyfin':
      return _mbScan(ctx, s, cancelled: cancelled);
    default:
      return const Stream.empty();
  }
}

Future<Resolved> resolveItem(Ctx ctx, ServerEntry s, RawItem item) {
  switch (s.kind) {
    case 'h5ai':
    case 'autoindex':
      return resolveDirectoryItem(ctx, s, item);
    case 'emby':
    case 'jellyfin':
      return _mbResolve(ctx, s, item);
    default:
      return Future.value(const Resolved());
  }
}

const _iptvHeaders = {'User-Agent': 'VLC/3.0.18'};

Future<List<Channel>> channelsOf(Ctx ctx, ServerEntry s) async {
  if (s.kind == 'livetv') return _panelChannels(ctx, s);
  if (s.kind == 'm3u') {
    final res = await getText(ctx, s.url, headers: _iptvHeaders, timeout: const Duration(seconds: 25));
    return parseM3U(res.text, res.url.isNotEmpty ? res.url : s.url, s.id);
  }
  return const [];
}

/// Live TV links often carry short-lived tokens — ask the panel again right before playing.
/// [maxAge]: background checks share one answer for a moment. The panel sends its WHOLE channel list each time;
/// asking once per checked channel froze the app and took the bandwidth of the channel being watched.
Future<String> freshChannelUrl(Ctx ctx, ServerEntry s, Channel c, {Duration maxAge = Duration.zero}) async {
  if (s.kind != 'livetv') return c.url;
  try {
    if (maxAge > Duration.zero) {
      final hit = _panelUrls[s.url];
      if (hit != null && DateTime.now().difference(hit.$1) < maxAge) return (await hit.$2)[c.id] ?? c.url;
    }
    final urls = _panelChannels(ctx, s).then((l) => {for (final x in l.reversed) x.id: x.url});
    _panelUrls[s.url] = (DateTime.now(), urls);
    // no list (line or panel down): don't share that, the next check asks again
    void forget() {
      if (identical(_panelUrls[s.url]?.$2, urls)) _panelUrls.remove(s.url);
    }

    unawaited(urls.then((u) => u.isEmpty ? forget() : null, onError: (_) => forget()));
    return (await urls)[c.id] ?? c.url;
  } catch (_) {
    return c.url;
  }
}

final _panelUrls = <String, (DateTime, Future<Map<String, String>>)>{};

// ── Live TV ─────────────────────────────────────────────────────────────────

Future<List<Channel>> _panelChannels(Ctx ctx, ServerEntry s) async {
  final data = await getJson(ctx, resolveUrl(origin(s.url), 'api/channels'), headers: _iptvHeaders, timeout: const Duration(seconds: 20));
  final arr = data is List ? data : (data is Map ? (data['channels'] ?? data['data'] ?? []) : []) as List;
  final out = <Channel>[];
  for (final c in arr.take(2000)) {
    if (c is! Map) continue;
    final url = c['url'] ?? c['stream'];
    final name = c['name'] ?? c['title'];
    if (url == null || name == null) continue;
    out.add(Channel(
      id: '${c['id'] ?? name}',
      serverId: s.id,
      name: '$name'.trim(),
      logo: c['logo'] != null && '${c['logo']}'.isNotEmpty ? resolveUrl(s.url, '${c['logo']}') : null,
      category: (c['category'] ?? c['group'])?.toString(),
      url: resolveUrl(s.url, '$url'),
    ));
  }
  return out;
}

List<Channel> parseM3U(String text, String base, String serverId) {
  final out = <Channel>[];
  String? name, logo, group, id;
  var pending = false;
  for (final raw in const LineSplitter().convert(text)) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('#EXTINF')) {
      name = line.substring(line.lastIndexOf(',') + 1).trim();
      logo = RegExp(r'tvg-logo="([^"]*)"').firstMatch(line)?[1];
      group = RegExp(r'group-title="([^"]*)"').firstMatch(line)?[1];
      id = RegExp(r'tvg-id="([^"]*)"').firstMatch(line)?[1];
      pending = true;
    } else if (!line.startsWith('#') && pending) {
      try {
        final url = resolveUrl(base, line);
        out.add(Channel(
          id: (id?.isNotEmpty == true ? id : name) ?? url,
          serverId: serverId,
          name: name?.isNotEmpty == true ? name! : url,
          logo: logo?.isNotEmpty == true ? logo : null,
          category: group?.isNotEmpty == true ? group : null,
          url: url,
        ));
      } catch (_) {}
      pending = false;
    }
    if (out.length >= 5000) break;
  }
  return out;
}

// ── Emby & Jellyfin ─────────────────────────────────────────────────────────

const _client = 'MediaBrowser Client="Janala", Device="Janala", DeviceId="janala", Version="0.2.0"';

String _apiBase(ServerEntry s) => origin(s.url) + (s.kind == 'emby' ? 'emby/' : '');

Map<String, String> _auth(ServerEntry s) {
  final h = {'Accept': 'application/json', 'X-Emby-Authorization': _client};
  final tok = s.secret['token'];
  if (tok != null) {
    h['X-Emby-Token'] = tok;
    h['X-Emby-Authorization'] = '$_client, Token="$tok"';
  }
  return h;
}

/// Log in once (guest or a real account) and keep token + userId in server.secret.
Future<void> mediaServerLogin(Ctx ctx, ServerEntry s) async {
  if (s.secret['token'] != null && s.secret['userId'] != null) return;
  final base = _apiBase(s);
  Future<void> login(String user, String pw) async {
    final res = await ctx.http(HttpReq('${base}Users/AuthenticateByName',
        method: 'POST',
        headers: {'Content-Type': 'application/json', 'X-Emby-Authorization': _client},
        body: jsonEncode({'Username': user, 'Pw': pw, 'Password': pw})));
    if (res.status >= 400) throw Exception('login failed');
    final j = jsonDecode(res.text) as Map;
    s.secret = {...s.secret, 'token': '${j['AccessToken']}', 'userId': '${(j['User'] as Map)['Id']}'};
  }

  if (s.secret['username'] != null) return login(s.secret['username']!, s.secret['password'] ?? '');
  // public user list → first user without a password (the common "guest" setup)
  final users = await getJson(ctx, '${base}Users/Public', headers: {'X-Emby-Authorization': _client});
  final guest = (users as List).whereType<Map>().where((u) => u['HasPassword'] != true).firstOrNull;
  if (guest == null) throw Exception('This server needs a username and password');
  await login('${guest['Name']}', '');
}

Stream<RawItem> _mbScan(Ctx ctx, ServerEntry s, {bool Function()? cancelled}) async* {
  await mediaServerLogin(ctx, s);
  final base = _apiBase(s);
  const limit = 200;
  for (var start = 0; start < 50000; start += limit) {
    if (cancelled?.call() ?? false) return;
    final q = Uri(queryParameters: {
      'IncludeItemTypes': 'Movie,Series',
      'Recursive': 'true',
      'SortBy': 'DateCreated',
      'SortOrder': 'Descending',
      'Fields': 'ProductionYear,DateCreated,Genres,Path',
      'StartIndex': '$start',
      'Limit': '$limit',
    }).query;
    final page = await getJson(ctx, '${base}Users/${s.secret['userId']}/Items?$q', headers: _auth(s)) as Map;
    final items = (page['Items'] as List? ?? const []).whereType<Map>();
    for (final it in items) {
      final tag = (it['ImageTags'] as Map?)?['Primary'];
      yield RawItem(
        serverId: s.id,
        ref: '${it['Id']}',
        title: '${it['Name']}',
        year: (it['ProductionYear'] as num?)?.toInt(),
        type: it['Type'] == 'Series' ? 'series' : 'movie',
        categories: categorize([it['Path'] as String?, ((it['Genres'] as List?) ?? const []).join(' ')]),
        addedAt: DateTime.tryParse('${it['DateCreated']}')?.millisecondsSinceEpoch,
        poster: tag != null ? '${base}Items/${it['Id']}/Images/Primary?maxWidth=400&tag=$tag' : null,
      );
    }
    if (start + limit >= ((page['TotalRecordCount'] as num?)?.toInt() ?? 0)) return;
  }
}

Future<Resolved> _mbResolve(Ctx ctx, ServerEntry s, RawItem item) async {
  await mediaServerLogin(ctx, s);
  final base = _apiBase(s);
  final token = s.secret['token']!;
  String stream(String id) => '${base}Videos/$id/stream?static=true&api_key=${Uri.encodeComponent(token)}';
  if (item.type == 'movie') return Resolved(files: [MediaFile(url: stream(item.ref), name: item.title)]);
  final eps = await getJson(ctx, '${base}Shows/${item.ref}/Episodes?UserId=${s.secret['userId']}&Fields=Path', headers: _auth(s)) as Map;
  var i = 0;
  final episodes = (eps['Items'] as List? ?? const []).whereType<Map>().map((e) {
    i++;
    return Episode(
      season: (e['ParentIndexNumber'] as num?)?.toInt() ?? 1,
      episode: (e['IndexNumber'] as num?)?.toInt() ?? i,
      title: '${e['Name']}',
      files: [MediaFile(url: stream('${e['Id']}'), name: '${e['Name']}')],
    );
  }).toList();
  return Resolved(episodes: episodes);
}

/// Is this what a .m3u8 address should send: a list with some video in it (or the stream itself)? Panels also answer
/// "200 OK" with an empty list or an error text for channels that are off.
bool isPlaylist(String text) {
  final s = text.replaceFirst('\uFEFF', '').trimLeft();
  if (s.startsWith('G')) return true; // MPEG-TS itself
  return s.startsWith('#EXTM3U') && (RegExp('#EXT(INF|-X-STREAM-INF|-X-PART|-X-MAP)').hasMatch(s) || s.length > 3000);
}
