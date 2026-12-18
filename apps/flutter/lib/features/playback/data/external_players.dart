/// PC (Windows / Linux / macOS): play in another player on this computer — VLC, PotPlayer, MPC-HC, MPC-BE,
/// KMPlayer, SMPlayer, mpv, Celluloid, Haruna, IINA, or any program the viewer picks.
///
/// Same player ids, names and arguments as Normal Janala's PC app (apps/hub/src/players.ts).
/// Settings → Player keeps the choice ('pc-player'); 'app' = Janala's own player.
/// The program is started directly (no shell), with the video address as one argument, so nothing in a
/// title or address can run as a command.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../engine/engine.dart';

class ExternalPlayer {
  const ExternalPlayer(this.id, this.name, this.command);
  final String id;
  final String name;

  /// program + leading arguments (e.g. ['flatpak', 'run', 'org.videolan.VLC'])
  final List<String> command;
}

/// Known players: id, name, Windows paths (under Program Files / Program Files (x86) / AppData\Local\Programs),
/// programs looked up on PATH, Linux Flatpak ids, macOS app paths.
class _Known {
  const _Known(this.id, this.name, {this.win = const [], this.path = const [], this.flatpak, this.mac = const []});
  final String id, name;
  final List<String> win, path, mac;
  final String? flatpak;
}

const _known = <_Known>[
  _Known('vlc', 'VLC',
      win: [r'VideoLAN\VLC\vlc.exe'],
      path: ['vlc'],
      flatpak: 'org.videolan.VLC',
      mac: ['/Applications/VLC.app/Contents/MacOS/VLC']),
  _Known('potplayer', 'PotPlayer', win: [
    r'DAUM\PotPlayer\PotPlayerMini64.exe',
    r'DAUM\PotPlayer\PotPlayerMini.exe',
    r'Kakao\PotPlayer\PotPlayerMini64.exe',
    r'PotPlayer\PotPlayerMini64.exe',
  ]),
  _Known('mpc-hc', 'MPC-HC', win: [r'MPC-HC\mpc-hc64.exe', r'MPC-HC\mpc-hc.exe', r'K-Lite Codec Pack\MPC-HC64\mpc-hc64.exe', r'K-Lite Codec Pack\MPC-HC\mpc-hc.exe']),
  _Known('mpc-be', 'MPC-BE', win: [r'MPC-BE x64\mpc-be64.exe', r'MPC-BE\mpc-be.exe']),
  _Known('kmplayer', 'KMPlayer', win: [r'KMPlayer 64X\KMPlayer64.exe', r'KMPlayer\KMPlayer.exe', r'The KMPlayer\KMPlayer.exe']),
  _Known('smplayer', 'SMPlayer', win: [r'SMPlayer\smplayer.exe'], path: ['smplayer']),
  _Known('mpv', 'mpv',
      win: [r'mpv\mpv.exe'], path: ['mpv'], flatpak: 'io.mpv.Mpv', mac: ['/opt/homebrew/bin/mpv', '/usr/local/bin/mpv', '/Applications/mpv.app/Contents/MacOS/mpv']),
  _Known('celluloid', 'Celluloid', path: ['celluloid'], flatpak: 'io.github.celluloid_player.Celluloid'),
  _Known('haruna', 'Haruna', path: ['haruna'], flatpak: 'org.kde.haruna'),
  _Known('iina', 'IINA', mac: ['/Applications/IINA.app/Contents/MacOS/iina-cli']),
];

/// The arguments after the program: the address, plus a start time and a title where the player understands them.
@visibleForTesting
List<String> playerArgs(String id, String url, {int startSec = 0, String title = ''}) {
  final s = startSec > 5 ? startSec : 0;
  final hms = '${s ~/ 3600}:${(s ~/ 60 % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  return switch (id) {
    'vlc' => [if (s > 0) '--start-time=$s', if (title.isNotEmpty) '--meta-title=$title', url],
    'mpv' => [if (s > 0) '--start=$s', if (title.isNotEmpty) '--force-media-title=$title', url],
    'iina' => [url, if (s > 0) '--mpv-start=$s'],
    'potplayer' => [url, if (s > 0) '/seek=$hms'],
    'mpc-hc' || 'mpc-be' => [url, if (s > 0) ...['/start', '${s * 1000}']],
    'smplayer' => [if (s > 0) ...['-start', '$s'], url],
    _ => [url],
  };
}

/// Only web addresses and files on this computer go to another program (an address starting with '-' could be
/// read as an option).
@visibleForTesting
bool safeToHandOver(String url) {
  final u = url.trim();
  if (u.isEmpty || u.startsWith('-')) return false;
  final low = u.toLowerCase();
  if (low.startsWith('http://') || low.startsWith('https://') || low.startsWith('file://')) return true;
  // a plain file path on this computer (My videos)
  return !low.contains('://') && (u.startsWith('/') || RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(u) || u.startsWith(r'\\'));
}

class ExternalPlayers {
  static const prefKey = 'pc-player';
  static const customKey = 'pc-player-custom';

  /// this computer can hand a video to another player
  static bool get supported => !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// 'app' (Janala's own player), a known id, or 'custom'
  static String get choice => supported ? (Engine.prefs.getString(prefKey) ?? 'app') : 'app';
  static set choice(String v) => Engine.prefs.setString(prefKey, v);
  static bool get useExternal => choice != 'app';

  static String? get customPath => Engine.prefs.getString(customKey);
  static set customPath(String? v) => v == null ? Engine.prefs.remove(customKey) : Engine.prefs.setString(customKey, v);

  static List<ExternalPlayer>? _found;

  /// players installed on this computer (looked up once per run; [refresh] looks again)
  static Future<List<ExternalPlayer>> installed({bool refresh = false}) async {
    if (!supported) return const [];
    if (_found != null && !refresh) return _found!;
    final out = <ExternalPlayer>[];
    for (final k in _known) {
      final cmd = await _find(k);
      if (cmd != null) out.add(ExternalPlayer(k.id, k.name, cmd));
    }
    return _found = out;
  }

  static Future<List<String>?> _find(_Known k) async {
    if (Platform.isWindows) {
      final env = Platform.environment;
      final roots = <String?>[
        env['ProgramFiles'],
        env['ProgramFiles(x86)'],
        env['ProgramW6432'],
        if (env['LOCALAPPDATA'] != null) '${env['LOCALAPPDATA']}\\Programs',
      ].whereType<String>().toSet();
      for (final rel in k.win) {
        for (final r in roots) {
          final f = '$r\\$rel';
          if (File(f).existsSync()) return [f];
        }
      }
      for (final p in k.path) {
        final hit = await _which(p);
        if (hit != null) return [hit];
      }
      return null;
    }
    if (Platform.isMacOS) {
      for (final f in k.mac) {
        if (File(f).existsSync()) return [f];
      }
      return null;
    }
    // Linux: on PATH (also Snap), then Flatpak
    for (final p in k.path) {
      final hit = await _which(p) ?? (File('/snap/bin/$p').existsSync() ? '/snap/bin/$p' : null);
      if (hit != null) return [hit];
    }
    final fp = k.flatpak;
    if (fp != null) {
      final home = Platform.environment['HOME'] ?? '';
      final there = Directory('/var/lib/flatpak/app/$fp').existsSync() || (home.isNotEmpty && Directory('$home/.local/share/flatpak/app/$fp').existsSync());
      if (there) return ['flatpak', 'run', fp];
    }
    return null;
  }

  static Future<String?> _which(String name) async {
    try {
      final r = await Process.run(Platform.isWindows ? 'where' : 'which', [name], runInShell: false);
      if (r.exitCode != 0) return null;
      final first = '${r.stdout}'.split(RegExp(r'[\r\n]+')).map((s) => s.trim()).firstWhere((s) => s.isNotEmpty, orElse: () => '');
      return first.isEmpty ? null : first;
    } catch (_) {
      return null;
    }
  }

  /// the player for this choice, if it is still on this computer
  static Future<ExternalPlayer?> resolve([String? id]) async {
    final c = id ?? choice;
    if (c == 'app') return null;
    if (c == 'custom') {
      final p = customPath;
      if (p == null || !File(p).existsSync()) return null;
      final name = p.split(RegExp(r'[\\/]')).last.replaceAll(RegExp(r'\.(exe|app)$', caseSensitive: false), '');
      return ExternalPlayer('custom', name, [p]);
    }
    for (final p in await installed()) {
      if (p.id == c) return p;
    }
    return null;
  }

  /// Start [player] with [url]. false = it could not be started (not installed any more, blocked, …).
  static Future<bool> launch(ExternalPlayer player, String url, {int startSec = 0, String title = ''}) async {
    if (!safeToHandOver(url)) return false;
    final args = [...player.command.skip(1), ...playerArgs(player.id, url, startSec: startSec, title: title)];
    try {
      await Process.start(player.command.first, args, mode: ProcessStartMode.detached);
      return true;
    } catch (_) {
      return false;
    }
  }
}
