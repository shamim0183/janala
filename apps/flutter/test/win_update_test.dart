// Windows update: runs the real PowerShell step on a fake app folder (Windows CI only).
@TestOn('windows')
library;

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/engine/win_update.dart';

void main() {
  test('unzips the new version over the app folder and opens it again', () async {
    final root = await Directory.systemTemp.createTemp('jn upd ');
    final app = Directory('${root.path}\\Janala Next app');
    await Directory('${app.path}\\data\\flutter_assets').create(recursive: true);
    await File('${app.path}\\data\\flutter_assets\\old.txt').writeAsString('old');
    await File('${app.path}\\JanalaNext.exe').writeAsString('v1');
    final pkg = Directory('${root.path}\\pkg\\Janala Next');
    await Directory('${pkg.path}\\data\\flutter_assets').create(recursive: true);
    await File('${pkg.path}\\data\\flutter_assets\\new.txt').writeAsString('new');
    await File('${pkg.path}\\JanalaNext.exe').writeAsString('v2');
    final zip = '${root.path}\\update.zip';
    final z = await Process.run('powershell', ['-NoProfile', '-Command', "Compress-Archive -Path '${pkg.path}' -DestinationPath '$zip' -Force"]);
    expect(z.exitCode, 0, reason: '${z.stdout}${z.stderr}');

    final log = File('${root.path}\\update.log');
    final ps1 = File('${root.path}\\update.ps1');
    // the app to "open again": a harmless Windows program
    await ps1.writeAsString(winUpdateScript(zip: zip, dir: app.path, exe: r'C:\Windows\System32\whoami.exe', waitPid: 999999, log: log.path));
    await winUpdateLaunch(ps1.path);
    String text = '(no log)';
    for (var i = 0; i < 120; i++) {
      try {
        if (log.existsSync()) {
          text = log.readAsStringSync();
          if (text.contains('starting the app')) break;
        }
      } on FileSystemException {
        // Windows locks the log briefly while PowerShell appends to it — retry on next tick
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    expect(text, contains('done: starting the app'), reason: text);
    expect(File('${app.path}\\JanalaNext.exe').readAsStringSync(), 'v2');
    expect(File('${app.path}\\data\\flutter_assets\\new.txt').existsSync(), isTrue);
    expect(File('${app.path}\\data\\flutter_assets\\old.txt').existsSync(), isTrue, reason: 'merged, not replaced');
    expect(Directory('${app.path}\\data\\data').existsSync(), isFalse, reason: 'not nested');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
