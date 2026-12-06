/// Platform-independent HTTP for talking to BDIX servers (port of packages/core/src/http.ts).
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class HttpReq {
  final String url;
  final String method;
  final Map<String, String>? headers;
  final String? body;
  final Duration timeout;
  const HttpReq(this.url, {this.method = 'GET', this.headers, this.body, this.timeout = const Duration(seconds: 15)});
}

class HttpRes {
  final int status;

  /// final URL after redirects
  final String url;
  final String text;
  const HttpRes(this.status, this.url, this.text);
}

class HttpError implements Exception {
  final int status;
  final String url;
  const HttpError(this.status, this.url);
  @override
  String toString() => 'HTTP $status for $url';
}

/// Maximum body we ever read (protects phones from huge/malicious pages).
const maxBody = 8 * 1024 * 1024;

typedef HttpFn = Future<HttpRes> Function(HttpReq req);

/// One shared connection pool for the whole app (keep-alive makes folder walking much faster).
final http.Client _client = http.Client();

/// Overridable in tests and in the web preview (which goes through a proxy).
String Function(String url) rewriteUrl = (u) => u;

Future<HttpRes> defaultHttp(HttpReq req) async {
  final r = http.Request(req.method, Uri.parse(rewriteUrl(req.url)));
  if (req.headers != null) r.headers.addAll(req.headers!);
  if (req.body != null) r.body = req.body!;
  r.followRedirects = true;
  final res = await _client.send(r).timeout(req.timeout);
  // read at most maxBody bytes, then stop (and drop the connection)
  final bytes = <int>[];
  final done = Completer<void>();
  late StreamSubscription<List<int>> sub;
  sub = res.stream.listen(
    (chunk) {
      bytes.addAll(chunk);
      if (bytes.length >= maxBody) {
        sub.cancel();
        if (!done.isCompleted) done.complete();
      }
    },
    onDone: () => done.isCompleted ? null : done.complete(),
    onError: (Object e) => done.isCompleted ? null : done.completeError(e),
    cancelOnError: true,
  );
  await done.future.timeout(req.timeout);
  final text = utf8.decode(bytes.length > maxBody ? bytes.sublist(0, maxBody) : bytes, allowMalformed: true);
  return HttpRes(res.statusCode, res.request?.url.toString() ?? req.url, text);
}

class Ctx {
  final HttpFn http;
  const Ctx([this.http = defaultHttp]);
}

Future<HttpRes> getText(Ctx ctx, String url, {Map<String, String>? headers, Duration timeout = const Duration(seconds: 15)}) async {
  final res = await ctx.http(HttpReq(url, headers: headers, timeout: timeout));
  if (res.status >= 400) throw HttpError(res.status, url);
  return res;
}

Future<dynamic> getJson(Ctx ctx, String url, {Map<String, String>? headers, Duration timeout = const Duration(seconds: 15)}) async {
  final res = await getText(ctx, url, headers: headers, timeout: timeout);
  return safeJson(res.text);
}

dynamic safeJson(String text) {
  final t = text.trim();
  if (!t.startsWith('{') && !t.startsWith('[')) throw const FormatException('Not JSON');
  return jsonDecode(t);
}

/// Run async jobs with a concurrency limit; one failing job never stops the rest.
Future<void> pool<T>(List<T> items, int limit, Future<void> Function(T item, int i) fn, {bool Function()? cancelled}) async {
  var i = 0;
  Future<void> worker() async {
    while (i < items.length) {
      if (cancelled?.call() ?? false) return;
      final idx = i++;
      try {
        await fn(items[idx], idx);
      } catch (_) {
        // one failing request must never kill a whole scan
      }
    }
  }

  final n = limit.clamp(1, items.isEmpty ? 1 : items.length);
  await Future.wait(List.generate(n, (_) => worker()));
}

/// How fast / reachable is a server from this network?
Future<({bool ok, int ms})> probe(Ctx ctx, String url, {Duration timeout = const Duration(seconds: 3)}) async {
  final sw = Stopwatch()..start();
  try {
    final r = await ctx.http(HttpReq(url, timeout: timeout));
    // 401 = alive but wants a login (Emby/Jellyfin); proxies & firewalls answer 403/407 for unreachable hosts
    return (ok: (r.status >= 200 && r.status < 400) || r.status == 401, ms: sw.elapsedMilliseconds);
  } catch (_) {
    return (ok: false, ms: sw.elapsedMilliseconds);
  }
}
