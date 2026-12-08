/// Janala Next on Windows: putting a downloaded update in place.
/// A running program can't replace its own files, so a small PowerShell step does it after the app
/// closes: waits for it to exit, unzips the new version, merges it over the app folder (robocopy:
/// folders that already exist are merged, not nested) and opens the app again. Everything it does is
/// written to %TEMP%\janala-next-update.log. If anything fails, the old app opens again (and the ZIP in
/// the browser, to unzip by hand).
library;

import 'dart:io';

String _q(String s) => "'${s.replaceAll("'", "''")}'";

String winUpdateScript({required String zip, required String dir, required String exe, required int waitPid, required String log, String onFail = ''}) {
  return r'''
$ErrorActionPreference = 'Stop'
$log = {LOG}
function L($m) { try { Add-Content -LiteralPath $log -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + ' ' + $m) } catch {} }
L 'update: waiting for the app to close'
$t = 0
while ((Get-Process -Id {PID} -ErrorAction SilentlyContinue) -and $t -lt 60) { Start-Sleep -Milliseconds 500; $t++ }
$tmp = Join-Path $env:TEMP 'janala-next-update'
try {
  if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
  L 'unzipping'
  Expand-Archive -LiteralPath {ZIP} -DestinationPath $tmp -Force
  $src = Join-Path $tmp 'Janala Next'
  if (-not (Test-Path -LiteralPath $src)) { $src = $tmp }
  L ('copying into ' + {DIR})
  $null = & robocopy $src {DIR} /E /R:5 /W:1 /NFL /NDL /NJH /NJS /NP
  $rc = $LASTEXITCODE
  L ('robocopy exit ' + $rc)
  if ($rc -ge 8) { throw ('robocopy failed (' + $rc + ')') }
  L 'done: starting the app'
  Start-Process -FilePath {EXE} -WorkingDirectory {DIR}
} catch {
  L ('failed: ' + $_.Exception.Message)
  try { Start-Process -FilePath {EXE} -WorkingDirectory {DIR} } catch {}
  if ({FAIL} -ne '') { try { Start-Process {FAIL} } catch {} }
}
'''
      .replaceAll('{LOG}', _q(log))
      .replaceAll('{PID}', '$waitPid')
      .replaceAll('{ZIP}', _q(zip))
      .replaceAll('{DIR}', _q(dir))
      .replaceAll('{EXE}', _q(exe))
      .replaceAll('{FAIL}', _q(onFail));
}

/// Starts the script on its own (through `start`), so it keeps running after the app exits.
Future<void> winUpdateLaunch(String ps1) async {
  final cmd = File('${ps1.substring(0, ps1.length - 4)}.cmd');
  await cmd.writeAsString('@echo off\r\nstart "" /min powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "$ps1"\r\n');
  await Process.start('cmd.exe', ['/c', cmd.path], mode: ProcessStartMode.detached);
}
