/**
 * PC app (the Hub on Windows / Linux / macOS): play in another player on this computer — VLC, PotPlayer,
 * MPC-HC, MPC-BE, KMPlayer, SMPlayer, mpv, Celluloid, Haruna, IINA, or a program picked in the PC's own dialog.
 * The Hub finds and starts them (apps/hub/src/players.ts); same ids and names as Janala Next.
 *
 * Only for the browser on the Hub's own computer: a phone or TV that opened the Hub's address must not start a
 * player on the PC.
 */
import { platform } from './platform';
import { settings } from './settings';

export interface PcPlayer {
  id: string;
  name: string;
}
export interface PcPlayers {
  players: PcPlayer[];
  /** the program picked in the PC's dialog, if any */
  custom: string | null;
}

/** this page runs in the Janala PC app on the same computer as the Hub */
export function pcPlayersSupported(): boolean {
  if (platform() !== 'hub') return false;
  const h = location.hostname;
  return h === 'localhost' || h === '127.0.0.1' || h === '[::1]';
}

/** a player other than Janala's own is chosen (and can be used here) */
export function pcPlayerChosen(): boolean {
  return pcPlayersSupported() && (settings.get().pcPlayer || 'app') !== 'app';
}

const HEAD = { 'X-Janala': '1' };

export async function listPcPlayers(again = false): Promise<PcPlayers> {
  const r = await fetch(again ? '/players/again' : '/players', { headers: HEAD });
  if (!r.ok) throw new Error(String(r.status));
  return (await r.json()) as PcPlayers;
}

/** opens the PC's own "choose a program" dialog (on the PC screen) */
export async function pickPcPlayer(): Promise<PcPlayers & { picked: boolean }> {
  const r = await fetch('/players/pick', { method: 'POST', headers: HEAD });
  if (!r.ok) throw new Error(String(r.status));
  return (await r.json()) as PcPlayers & { picked: boolean };
}

/** names for the "Continue in …" button: the chosen player, else the first one found */
let cache: PcPlayers | null = null;
export async function pcPlayerForButton(): Promise<PcPlayer | null> {
  if (!pcPlayersSupported()) return null;
  try {
    cache ??= await listPcPlayers();
  } catch {
    return null;
  }
  const c = settings.get().pcPlayer || 'app';
  if (c === 'custom' && cache.custom) return { id: 'custom', name: cache.custom };
  return cache.players.find((p) => p.id === c) ?? cache.players[0] ?? null;
}

/**
 * Hand a video to a PC player (the chosen one unless [player] is given).
 * Returns the player's name when it started; null = not on this PC / didn't start / not possible here.
 */
export async function playInPcPlayer(o: { url: string; title?: string; startSec?: number; player?: string }): Promise<{ ok: boolean; name?: string; reason?: string }> {
  if (!pcPlayersSupported()) return { ok: false, reason: 'unsupported' };
  const player = o.player ?? settings.get().pcPlayer ?? 'app';
  if (player === 'app') return { ok: false, reason: 'app' };
  try {
    const r = await fetch('/players/play', {
      method: 'POST',
      headers: { ...HEAD, 'Content-Type': 'application/json' },
      body: JSON.stringify({ player, url: o.url, title: o.title ?? '', start: Math.max(0, Math.floor(o.startSec ?? 0)) }),
    });
    if (!r.ok) return { ok: false, reason: 'failed' };
    return (await r.json()) as { ok: boolean; name?: string; reason?: string };
  } catch {
    return { ok: false, reason: 'failed' };
  }
}
