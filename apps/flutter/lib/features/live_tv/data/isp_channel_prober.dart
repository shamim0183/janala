/// Fast cached ISP stream prober so Live Match cards only open channels active on the user's ISP.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../core/types.dart';
import '../../../engine/engine.dart';
import '../presentation/screens/football_screen.dart';
import '../domain/isp_channel_probe.dart';

class IspChannelProber {
  static const _ttlMs = 5 * 60 * 1000; // 5 min cache per channel URL
  static final Map<String, ({bool ok, int at})> _cache = {};
  static final Map<String, Future<bool>> _inFlight = {};

  static bool? cachedStatus(String channelId) {
    final hit = _cache[channelId];
    if (hit == null) return null;
    if (DateTime.now().millisecondsSinceEpoch - hit.at > _ttlMs) {
      _cache.remove(channelId);
      return null;
    }
    return hit.ok;
  }

  /// Checks whether [channel] responds with an active HTTP 2xx/3xx stream on this ISP.
  static Future<bool> isActiveOnIsp(Channel channel) {
    final cached = cachedStatus(channel.id);
    if (cached != null) return Future.value(cached);
    final running = _inFlight[channel.id];
    if (running != null) return running;

    final fut = _probe(channel).whenComplete(() => _inFlight.remove(channel.id));
    _inFlight[channel.id] = fut;
    return fut;
  }

  static Future<bool> _probe(Channel channel) async {
    if (kIsWeb) {
      // Browser CORS blocks raw cross-origin IPTV probes; trust local ISP rank ordering.
      return true;
    }
    final client = http.Client();
    try {
      final url = await Engine.channelUrl(channel, maxAge: const Duration(seconds: 60));
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.hasScheme) {
        _set(channel.id, false);
        return false;
      }
      final req = http.Request('GET', uri)
        ..followRedirects = true
        ..maxRedirects = 3
        ..headers['User-Agent'] = 'VLC/3.0.20 LibVLC/3.0.20';
      final res = await client.send(req).timeout(const Duration(seconds: 3));
      final ok = res.statusCode == 200;
      unawaited(res.stream.listen((_) {}).cancel());
      _set(channel.id, ok);
      return ok;
    } catch (_) {
      _set(channel.id, false);
      return false;
    } finally {
      client.close();
    }
  }

  /// what was found while the line was down doesn't count
  static void forget(Iterable<Channel> l) => l.forEach((c) => _cache.remove(c.id));

  static void _set(String id, bool ok) {
    _cache[id] = (ok: ok, at: DateTime.now().millisecondsSinceEpoch);
  }

  /// Returns the first candidate channel for [match] that is verified active on this ISP.
  static Future<Channel?> resolveActiveChannel(FbMatch match, List<Channel> all) async {
    final cands = pickMatchCandidates(match, all, limit: 12);
    if (cands.isEmpty) return null;

    // Fast path: return first candidate already cached as active.
    for (final c in cands) {
      if (cachedStatus(c.id) == true) return c;
    }

    // Probe in small parallel batches of 4 to stay fast without flooding the ISP router.
    for (var i = 0; i < cands.length; i += 4) {
      final batch = cands.sublist(i, (i + 4).clamp(0, cands.length));
      final results = await Future.wait(batch.map(isActiveOnIsp));
      for (var j = 0; j < batch.length; j++) {
        if (results[j]) return batch[j];
      }
    }
    return null;
  }

  /// Resolves active ISP channels across all simultaneous [liveMatches] together
  /// so a single TV channel (e.g. `T-SPORTS-HD`) is NEVER assigned to two live matches at once.
  static Future<Map<String, Channel?>> resolveExclusiveActiveChannels(
    List<FbMatch> liveMatches,
    List<Channel> all,
  ) async {
    final candsByMatch = <String, List<Channel>>{};
    final uniqueChans = <String, Channel>{};
    for (final m in liveMatches) {
      final cands = pickMatchCandidates(m, all, limit: 8);
      candsByMatch[m.id] = cands;
      for (final c in cands) {
        uniqueChans[c.id] = c;
      }
    }
    final toProbe = uniqueChans.values.toList();
    final activeIds = <String>{};
    for (var i = 0; i < toProbe.length; i += 6) {
      final batch = toProbe.sublist(i, (i + 6).clamp(0, toProbe.length));
      final results = await Future.wait(batch.map(isActiveOnIsp));
      for (var j = 0; j < batch.length; j++) {
        if (results[j]) activeIds.add(batch[j].id);
      }
    }
    final activeByMatch = <String, List<Channel>>{
      for (final m in liveMatches)
        m.id: (candsByMatch[m.id] ?? const []).where((c) => activeIds.contains(c.id)).toList(),
    };
    return assignExclusiveChannels(liveMatches, activeByMatch);
  }
}
