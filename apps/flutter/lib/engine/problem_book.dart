/// Automatic problem reports: the part that decides what is kept and what may be sent.
/// No titles, search text, links, addresses, IPs or passwords; the last steps are fixed code words.
/// Normal Janala has the same rules in packages/core/src/problems.ts: change both.
library;

import 'dart:convert';

const kProblemKinds = {'crash', 'error', 'start', 'blank', 'freeze', 'video-start', 'video-stuck', 'video-black', 'button', 'search', 'load'};

/// at most this many requests a day from one device
const kProblemRequests = 2;
const kProblemBatch = 5;
const _maxQueue = 8, _maxSeen = 60, _maxSteps = 20;

final _link = RegExp(r'[a-z][a-z0-9+.-]*:\/\/[^\s)]+', caseSensitive: false);
final _mail = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');
final _ip = RegExp(r'\b\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?\b');
final _quoted = RegExp('(reading |property |method )?["\'`“‘]([^"\'`”’\\n]{1,300})["\'`”’]');
final _word = RegExp(r'^[\w$]{1,40}$');
final _file = RegExp(r'\S*\.(?:mkv|mp4|avi|m3u8?|ts|srt|ass|vtt|jpe?g|png)\b\S*', caseSensitive: false);

/// Takes out everything that could be a title, link, address or name. Only the first line is read: a parser's
/// message goes on with a piece of the page it was reading.
String cleanProblemText(Object? s, [int max = 200]) {
  var v = '${s ?? ''}'.trimLeft().split('\n').first;
  if (v.length > 4000) v = v.substring(0, 4000);
  v = v
      .replaceAll(_link, '[link]')
      .replaceAll(_mail, '[mail]')
      .replaceAll(_ip, '[ip]')
      .replaceAllMapped(_quoted, (m) => m[1] != null && _word.hasMatch(m[2]!) ? '${m[1]}${m[2]}' : '${m[1] ?? ''}[text]')
      .replaceAll(_file, '[file]')
      .replaceAll(RegExp(r'[^\x20-\x7e]+'), '?')
      .replaceAll(RegExp(r'\d{6,}'), '#')
      .replaceAll(RegExp(r'[<>]'), '')
      .trim();
  return v.length > max ? v.substring(0, max) : v;
}

final _codeLine = RegExp(r'^[\w$.<>#:() \-/\[\]*+@,]{3,160}$');
final _codePlace = RegExp(r'\.(js|java|kt|dart|so)\b|dart:|Native Method');
final _notCode = RegExp(r':\/\/|\d+\.\d+\.\d+\.\d+');

/// Only code positions stay: "#1 _Home.build (package:janala_next/ui/home.dart:12:3)".
String cleanStack(Object? s) => '${s ?? ''}'
    .split('\n')
    .map((l) => l.trim().replaceAll(RegExp(r'\s+'), ' '))
    .where((l) => _codeLine.hasMatch(l) && !_notCode.hasMatch(l) && _codePlace.hasMatch(l))
    .take(12)
    .join('\n');

/// Noise that is no fault of the app: no internet, a server that doesn't answer, a poster that doesn't load.
bool isNoise(String type, String msg) =>
    RegExp(r'^(_?(ClientException|SocketException|ClientSocketException|HttpException|HandshakeException|TlsException|TimeoutException|WebSocketException|NetworkImageLoadException))').hasMatch(type) ||
    RegExp(r'^(ClientException|SocketException|HttpException|HandshakeException|TimeoutException|Connection (closed|reset|refused|failed)|Failed host lookup)|HTTP request failed').hasMatch(msg);

/// May reports go out today? Off when switched off; without a choice, off when statistics are off, and only from
/// the day after this version first ran.
bool problemsOn(bool? choice, bool? stats, String? from, String today) => choice ?? (stats != false && from != null && from.isNotEmpty && today.compareTo(from) > 0);

class Problem {
  Problem({required this.kind, required this.place, required this.detail, required this.stack, required this.n, required this.first, required this.steps, required this.ver});
  final String kind, place, detail, stack, ver;
  final List<String> steps;

  /// how often on this device since the last report
  int n;

  /// this device never reported this problem before
  final bool first;

  String get key => problemKey(kind, place, detail);

  Map<String, dynamic> toJson() => {'kind': kind, 'place': place, 'detail': detail, 'stack': stack, 'n': n, 'first': first, 'steps': steps, 'ver': ver};
  static Problem? fromJson(Object? j) {
    if (j is! Map || !kProblemKinds.contains(j['kind'])) return null;
    return Problem(
      kind: '${j['kind']}',
      place: '${j['place']}',
      detail: '${j['detail']}',
      stack: '${j['stack'] ?? ''}',
      n: j['n'] is int ? j['n'] as int : 1,
      first: j['first'] == true,
      steps: [for (final s in (j['steps'] is List ? j['steps'] as List : const [])) '$s'],
      ver: '${j['ver'] ?? ''}',
    );
  }
}

String problemKey(String kind, String place, String detail) => '$kind|$place|${detail.replaceAll(RegExp(r'\d+'), '#')}';

/// Everything a device remembers about its problems. The same problem is sent at most once a day, with a count.
class ProblemBook {
  ProblemBook({required String? saved, required this.write, required this.ver, required this.today, int Function()? now}) : now = now ?? (() => DateTime.now().millisecondsSinceEpoch) {
    try {
      final j = jsonDecode(saved ?? 'null');
      if (j is Map && j['q'] is List && j['seen'] is Map) {
        _q.addAll([for (final p in j['q'] as List) ?Problem.fromJson(p)]);
        (j['seen'] as Map).forEach((k, v) {
          if (v is Map) _seen['$k'] = (day: '${v['day']}', n: v['n'] is int ? v['n'] as int : 0);
        });
        _next = j['next'] is int ? j['next'] as int : 0;
        _day = '${j['day'] ?? ''}';
        _used = j['used'] is int ? j['used'] as int : 0;
      }
    } catch (_) {
      // start clean
    }
  }

  final void Function(String v) write;
  final String ver;
  final String Function() today;
  final int Function() now;

  final _q = <Problem>[];
  final _seen = <String, ({String day, int n})>{};
  int _next = 0, _used = 0;
  String _day = '';
  final steps = <String>[];

  int get waiting => _q.length;

  void step(String word) {
    final w = cleanProblemText(word, 50);
    if (steps.isNotEmpty) {
      // "ok play" pressed five times is one step: "ok play x5"
      final m = RegExp(r'^(.*?)(?: x(\d+))?$').firstMatch(steps.last);
      if (m != null && m[1] == w) {
        steps.last = '$w x${int.parse(m[2] ?? '1') + 1}';
        return;
      }
    }
    steps.add(w);
    if (steps.length > _maxSteps) steps.removeAt(0);
  }

  void add(String kind, {required String place, required String detail, Object? stack, List<String>? steps, String? ver}) {
    final d = cleanProblemText(detail);
    var pl = place.replaceAll(RegExp(r'[^\w-]'), '');
    if (pl.length > 24) pl = pl.substring(0, 24);
    if (pl.isEmpty) pl = 'app';
    final key = problemKey(kind, pl, d);
    final old = _q.where((x) => x.key == key).firstOrNull;
    final known = _seen[key];
    if (old != null) {
      old.n++;
    } else if (known != null && known.day == today()) {
      _seen[key] = (day: known.day, n: known.n + 1);
    } else if (_q.length < _maxQueue) {
      final st = steps ?? this.steps;
      _q.add(Problem(
        kind: kind,
        place: pl,
        detail: d,
        stack: cleanStack(stack),
        n: 1 + (known?.n ?? 0),
        first: known == null,
        steps: st.length > _maxSteps ? st.sublist(st.length - _maxSteps) : [...st],
        ver: ver ?? this.ver,
      ));
    } else {
      return;
    }
    _save();
  }

  /// what to send now (empty = nothing, or too early)
  List<Problem> due() {
    if (_q.isEmpty || now() < _next) return const [];
    if (_day == today() && _used >= kProblemRequests) return const [];
    return _q.take(kProblemBatch).toList();
  }

  /// call before sending: a request that kills the app still counts
  void sending() {
    if (_day != today()) _used = 0;
    _day = today();
    _used++;
    _save();
  }

  /// the server took them; nothing more before [waitHours]
  void sent(List<Problem> items, num waitHours) {
    for (final p in items) {
      _seen[p.key] = (day: today(), n: 0);
    }
    _q.removeWhere(items.contains);
    if (_seen.length > _maxSeen) {
      final keys = _seen.keys.toList()..sort((a, b) => _seen[a]!.day.compareTo(_seen[b]!.day));
      keys.take(_seen.length - _maxSeen).toList().forEach(_seen.remove);
    }
    later(waitHours);
  }

  void later(num hours) {
    _next = now() + (hours.clamp(1, 24 * 14) * 3600000).round();
    _save();
  }

  /// switched off: everything collected goes away
  void clear() {
    _q.clear();
    _seen.clear();
    steps.clear();
    _next = _used = 0;
    _day = '';
    _save();
  }

  void _save() {
    try {
      write(jsonEncode({
        'q': _q,
        'seen': {for (final e in _seen.entries) e.key: {'day': e.value.day, 'n': e.value.n}},
        'next': _next,
        'day': _day,
        'used': _used,
      }));
    } catch (_) {
      // storage full
    }
  }
}

/// "Pressed again and again and nothing happened": 4 quick presses in one spot, and the screen looked the same
/// before each of them and after the last.
class DeadPress {
  Object? _on;
  int _last = 0;
  final _looks = <int>[];

  void press(Object spot, int look, int nowMs) {
    if (spot != _on || nowMs - _last > 1500) {
      _on = spot;
      _looks.clear();
    }
    _last = nowMs;
    _looks.add(look);
  }

  bool dead(int lookNow) => _looks.length >= 4 && _looks.every((x) => x == lookNow);
  int get count => _looks.length;
  void reset() {
    _on = null;
    _looks.clear();
  }
}
