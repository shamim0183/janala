/// Broken subtitle letters (#127): "â™ªThere is meaning…â™ª" instead of "♪…♪", "donâ€™t" instead of "don’t" — a UTF-8
/// file read (or saved) as Windows-1252. Before mpv gets a subtitle we read it ourselves: BOM / valid UTF-8 / else
/// Windows-1252, turn each broken run back into its real letter, and hand over UTF-8 with a BOM. A run that doesn't
/// become one real letter stays as it is, so good text (Bangla, Chinese, "¿Qué?") is never changed.
/// Same rules as Normal Janala (SubFix.java, subFix.ts).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// Windows-1252 0x80–0x9F; the five empty places keep their own code (U+0081 …)
const _hi = '€\u0081‚ƒ„…†‡ˆ‰Š‹Œ\u008DŽ\u008F\u0090‘’“”•–—˜™š›œ\u009DžŸ';
final Map<int, int> _byte = {for (var i = 0; i < _hi.length; i++) _hi.codeUnitAt(i): 0x80 + i};
const _cont = r'[\u0080-\u00BF\u0152\u0153\u0160\u0161\u0178\u017D\u017E\u0192\u02C6\u02DC\u2013\u2014\u2018-\u201E\u2020-\u2022\u2026\u2030\u2039\u203A\u20AC\u2122]';
final _run = RegExp('[\\u00C2-\\u00F4]$_cont{1,3}');

String? _undo(String run) {
  final b = Uint8List(run.length);
  for (var i = 0; i < run.length; i++) {
    final c = run.codeUnitAt(i);
    final v = _byte[c] ?? (c >= 0xA0 && c <= 0xFF ? c : -1);
    if (v < 0) return null;
    b[i] = v;
  }
  try {
    final u = utf8.decode(b);
    return u.runes.length == 1 ? u : null;
  } catch (_) {
    return null;
  }
}

/// fix letters broken this way (twice: some files were broken two times)
String repairSubText(String s) {
  for (var pass = 0; pass < 2; pass++) {
    var any = false;
    final out = s.replaceAllMapped(_run, (m) {
      final r = _undo(m[0]!);
      if (r == null) return m[0]!;
      any = true;
      return r;
    });
    if (!any) break;
    s = out;
  }
  return s;
}

String _cp1252(List<int> b) => String.fromCharCodes(b.map((x) => x >= 0x80 && x <= 0x9F ? _hi.codeUnitAt(x - 0x80) : x));

/// a subtitle file's bytes → text: BOM, valid UTF-8, else Windows-1252; then repaired
String decodeSubBytes(List<int> b) {
  if (b.length >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF) return repairSubText(utf8.decode(b.sublist(3), allowMalformed: true));
  if (b.length >= 2 && ((b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF))) {
    final le = b[0] == 0xFF;
    final u = <int>[for (var i = 2; i + 1 < b.length; i += 2) le ? b[i] | (b[i + 1] << 8) : (b[i] << 8) | b[i + 1]];
    return String.fromCharCodes(u);
  }
  try {
    return repairSubText(utf8.decode(b));
  } catch (_) {
    return repairSubText(_cp1252(b));
  }
}

const _maxBytes = 3 * 1024 * 1024;

/// A subtitle (server address or file on this device) read, repaired and kept as a UTF-8 file for mpv;
/// null → give mpv the original (offline, too big, odd address).
Future<String?> fixedSub(String uri) async {
  try {
    final path = uri.split(RegExp(r'[?#]')).first;
    var ext = path.contains('.') ? path.substring(path.lastIndexOf('.') + 1).toLowerCase() : 'srt';
    if (!RegExp(r'^(srt|ass|ssa|vtt|sub|smi|txt)$').hasMatch(ext)) ext = 'srt';
    final dir = Directory('${Directory.systemTemp.path}/subfix');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final dst = File('${dir.path}/${uri.hashCode.toRadixString(16)}.$ext');
    List<int>? bytes;
    if (uri.startsWith('http://') || uri.startsWith('https://')) {
      if (dst.existsSync() && dst.lengthSync() > 3) return dst.path;
      final c = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      try {
        final rq = await c.getUrl(Uri.parse(uri));
        final rs = await rq.close().timeout(const Duration(seconds: 8));
        if (rs.statusCode ~/ 100 != 2) return null;
        final bb = BytesBuilder(copy: false);
        await for (final ch in rs.timeout(const Duration(seconds: 8))) {
          bb.add(ch);
          if (bb.length > _maxBytes) return null;
        }
        bytes = bb.takeBytes();
      } finally {
        c.close(force: true);
      }
    } else {
      final f = File(uri.startsWith('file://') ? Uri.parse(uri).toFilePath() : uri);
      if (!f.existsSync() || f.lengthSync() > _maxBytes) return null;
      bytes = await f.readAsBytes();
    }
    if (bytes.isEmpty) return null;
    await dst.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(decodeSubBytes(bytes))], flush: true);
    return dst.path;
  } catch (_) {
    return null;
  }
}
