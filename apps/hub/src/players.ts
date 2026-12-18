/**
 * PC (Windows / Linux / macOS): play in another player on this computer — VLC, PotPlayer, MPC-HC, MPC-BE,
 * KMPlayer, SMPlayer, mpv, Celluloid, Haruna, IINA, or a program the viewer picks.
 * Same ids, names and arguments as Janala Next (apps/flutter/lib/features/playback/data/external_players.dart).
 *
 * Security (this starts programs, so it is stricter than the rest of the Hub):
 *  • only the browser on THIS computer may use it (loopback), and only Janala's own page (Origin check),
 *    so a web site open in the same browser can't start anything;
 *  • the request names a player by id; the program path is never taken from a request — a picked program
 *    is chosen in this computer's own file dialog and kept in a file here;
 *  • the program is started directly (no shell) with the address as one argument; only http(s) / file
 *    addresses go, never one that starts with '-'.
 */
import { execFile, spawn } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { basename, dirname, join } from 'node:path';

export interface Player {
  id: string;
  name: string;
  /** program + leading arguments (e.g. ['flatpak', 'run', 'org.videolan.VLC']) */
  command: string[];
}

interface Known {
  id: string;
  name: string;
  win?: string[];
  path?: string[];
  flatpak?: string;
  mac?: string[];
}

const KNOWN: Known[] = [
  { id: 'vlc', name: 'VLC', win: ['VideoLAN\\VLC\\vlc.exe'], path: ['vlc'], flatpak: 'org.videolan.VLC', mac: ['/Applications/VLC.app/Contents/MacOS/VLC'] },
  {
    id: 'potplayer',
    name: 'PotPlayer',
    win: ['DAUM\\PotPlayer\\PotPlayerMini64.exe', 'DAUM\\PotPlayer\\PotPlayerMini.exe', 'Kakao\\PotPlayer\\PotPlayerMini64.exe', 'PotPlayer\\PotPlayerMini64.exe'],
  },
  { id: 'mpc-hc', name: 'MPC-HC', win: ['MPC-HC\\mpc-hc64.exe', 'MPC-HC\\mpc-hc.exe', 'K-Lite Codec Pack\\MPC-HC64\\mpc-hc64.exe', 'K-Lite Codec Pack\\MPC-HC\\mpc-hc.exe'] },
  { id: 'mpc-be', name: 'MPC-BE', win: ['MPC-BE x64\\mpc-be64.exe', 'MPC-BE\\mpc-be.exe'] },
  { id: 'kmplayer', name: 'KMPlayer', win: ['KMPlayer 64X\\KMPlayer64.exe', 'KMPlayer\\KMPlayer.exe', 'The KMPlayer\\KMPlayer.exe'] },
  { id: 'smplayer', name: 'SMPlayer', win: ['SMPlayer\\smplayer.exe'], path: ['smplayer'] },
  { id: 'mpv', name: 'mpv', win: ['mpv\\mpv.exe'], path: ['mpv'], flatpak: 'io.mpv.Mpv', mac: ['/opt/homebrew/bin/mpv', '/usr/local/bin/mpv', '/Applications/mpv.app/Contents/MacOS/mpv'] },
  { id: 'celluloid', name: 'Celluloid', path: ['celluloid'], flatpak: 'io.github.celluloid_player.Celluloid' },
  { id: 'haruna', name: 'Haruna', path: ['haruna'], flatpak: 'org.kde.haruna' },
  { id: 'iina', name: 'IINA', mac: ['/Applications/IINA.app/Contents/MacOS/iina-cli'] },
];

/** the arguments after the program: the address, plus a start time and a title where the player understands them */
export function playerArgs(id: string, url: string, startSec = 0, title = ''): string[] {
  const s = startSec > 5 ? Math.floor(startSec) : 0;
  const hms = `${Math.floor(s / 3600)}:${String(Math.floor(s / 60) % 60).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`;
  switch (id) {
    case 'vlc':
      return [...(s ? [`--start-time=${s}`] : []), ...(title ? [`--meta-title=${title}`] : []), url];
    case 'mpv':
      return [...(s ? [`--start=${s}`] : []), ...(title ? [`--force-media-title=${title}`] : []), url];
    case 'iina':
      return [url, ...(s ? [`--mpv-start=${s}`] : [])];
    case 'potplayer':
      return [url, ...(s ? [`/seek=${hms}`] : [])];
    case 'mpc-hc':
    case 'mpc-be':
      return [url, ...(s ? ['/start', String(s * 1000)] : [])];
    case 'smplayer':
      return [...(s ? ['-start', String(s)] : []), url];
    default:
      return [url];
  }
}

/** only web addresses and files on this computer go to another program */
export function safeToHandOver(url: string): boolean {
  const u = (url || '').trim();
  if (!u || u.startsWith('-')) return false;
  const low = u.toLowerCase();
  if (low.startsWith('http://') || low.startsWith('https://') || low.startsWith('file://')) return true;
  return !low.includes('://') && (u.startsWith('/') || /^[a-zA-Z]:[\\/]/.test(u) || u.startsWith('\\\\'));
}

function which(name: string): Promise<string | null> {
  return new Promise((ok) => {
    execFile(process.platform === 'win32' ? 'where' : 'which', [name], { windowsHide: true, timeout: 4000 }, (err, out) => {
      if (err) return ok(null);
      const first = String(out)
        .split(/[\r\n]+/)
        .map((s) => s.trim())
        .find(Boolean);
      ok(first || null);
    });
  });
}

async function find(k: Known): Promise<string[] | null> {
  if (process.platform === 'win32') {
    const env = process.env;
    const roots = [...new Set([env.ProgramFiles, env['ProgramFiles(x86)'], env.ProgramW6432, env.LOCALAPPDATA && join(env.LOCALAPPDATA, 'Programs')].filter(Boolean) as string[])];
    for (const rel of k.win ?? []) for (const r of roots) if (existsSync(join(r, rel))) return [join(r, rel)];
    for (const p of k.path ?? []) {
      const hit = await which(p);
      if (hit) return [hit];
    }
    return null;
  }
  if (process.platform === 'darwin') {
    const f = (k.mac ?? []).find((x) => existsSync(x));
    return f ? [f] : null;
  }
  for (const p of k.path ?? []) {
    const hit = (await which(p)) ?? (existsSync(`/snap/bin/${p}`) ? `/snap/bin/${p}` : null);
    if (hit) return [hit];
  }
  if (k.flatpak && (existsSync(`/var/lib/flatpak/app/${k.flatpak}`) || existsSync(join(homedir(), '.local/share/flatpak/app', k.flatpak)))) return ['flatpak', 'run', k.flatpak];
  return null;
}

let found: Player[] | null = null;

export async function installedPlayers(refresh = false): Promise<Player[]> {
  if (found && !refresh) return found;
  const out: Player[] = [];
  for (const k of KNOWN) {
    const cmd = await find(k);
    if (cmd) out.push({ id: k.id, name: k.name, command: cmd });
  }
  return (found = out);
}

/** the program picked in this computer's own file dialog (kept next to the Hub's library) */
export function createCustomStore(dir: string) {
  const file = join(dir, 'external-player.json');
  return {
    get(): string | null {
      try {
        const p = (JSON.parse(readFileSync(file, 'utf8')) as { path?: string }).path;
        return p && existsSync(p) ? p : null;
      } catch {
        return null;
      }
    },
    set(p: string) {
      mkdirSync(dirname(file), { recursive: true });
      writeFileSync(file, JSON.stringify({ path: p }));
    },
  };
}

export function customPlayer(path: string | null): Player | null {
  return path ? { id: 'custom', name: basename(path).replace(/\.(exe|app)$/i, ''), command: [path] } : null;
}

/** this computer's own "choose a program" dialog; null = cancelled / no dialog on this system */
export function pickProgram(title: string): Promise<string | null> {
  return new Promise((ok) => {
    const done = (err: Error | null, out: string | Buffer) => {
      const p = err ? '' : String(out).trim();
      ok(p && existsSync(p) ? p : null);
    };
    if (process.platform === 'win32') {
      // title goes in as an environment variable, never into the script text
      const ps =
        "Add-Type -AssemblyName System.Windows.Forms; $d = New-Object System.Windows.Forms.OpenFileDialog; $d.Title = $env:JANALA_PICK_TITLE; $d.Filter = 'Programs (*.exe)|*.exe'; $d.InitialDirectory = [Environment]::GetFolderPath('ProgramFiles'); $f = New-Object System.Windows.Forms.Form; $f.TopMost = $true; if ($d.ShowDialog($f) -eq 'OK') { [Console]::Out.Write($d.FileName) }";
      execFile('powershell.exe', ['-NoProfile', '-STA', '-Command', ps], { windowsHide: true, timeout: 5 * 60_000, env: { ...process.env, JANALA_PICK_TITLE: title } }, done);
    } else if (process.platform === 'darwin') {
      execFile('osascript', ['-e', 'POSIX path of (choose file of type {"app", "public.unix-executable"})'], { timeout: 5 * 60_000 }, done);
    } else {
      execFile('zenity', ['--file-selection', `--title=${title}`], { timeout: 5 * 60_000 }, (err, out) => {
        if (!err) return done(null, out);
        execFile('kdialog', ['--getopenfilename', homedir()], { timeout: 5 * 60_000 }, done);
      });
    }
  });
}

/** start [p] with [url]; false = it could not be started */
export function launch(p: Player, url: string, startSec = 0, title = ''): Promise<boolean> {
  if (!safeToHandOver(url)) return Promise.resolve(false);
  // a picked macOS app bundle opens through `open -a`, with the address passed after --args
  const cmd = p.id === 'custom' && process.platform === 'darwin' && /\.app\/?$/i.test(p.command[0]) ? ['open', '-a', p.command[0], url] : null;
  const [prog, ...args] = cmd ?? [...p.command, ...playerArgs(p.id, url, startSec, title)];
  return new Promise((ok) => {
    try {
      const child = spawn(prog, args, { detached: true, stdio: 'ignore', windowsHide: false });
      let settled = false;
      child.once('error', () => !settled && ((settled = true), ok(false)));
      child.once('spawn', () => !settled && ((settled = true), ok(true)));
      child.unref();
    } catch {
      ok(false);
    }
  });
}
