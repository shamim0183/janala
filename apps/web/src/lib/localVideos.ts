/**
 * "My videos": movies the viewer has on this phone / PC (downloaded anywhere, e.g. abroad, no BDIX
 * needed), played in Janala with their own subtitles. Same feature as Janala Next.
 *
 *  • Android: the system picker hands back a content:// address (no copy, a lasting read grant);
 *    Janala's VLC player reads it directly, so a 2 GB movie opens at once.
 *  • PC / web: the browser gives the file for this visit only (blob:), so a Recent entry asks for the
 *    file once more; the place you stopped and your subtitle are kept.
 *  • Samsung / LG TV: no file picker → the feature is hidden there.
 *  • Progress key "file|local:<id>": never synced, never in "Continue watching" (other devices lack the file).
 */
import type { MediaFile } from '@janala/core';
import { registerPlugin } from '@capacitor/core';
import { useSyncExternalStore } from 'react';
import { db } from './db';
import { isAndroid, isTV } from './platform';

export interface LocalVideo {
  id: string;
  /** Android content:// address (PC / web: none, the file is asked for again) */
  uri?: string;
  name: string;
  size?: number;
  at: number;
  /** Android: the subtitle copied into the app (file://); web: kept in the local db under sub:<id> */
  subUri?: string;
  subName?: string;
}

export const VIDEO_EXT = ['mp4', 'mkv', 'avi', 'mov', 'm4v', 'webm', 'wmv', 'flv', 'ts', 'm2ts', 'mts', 'mpg', 'mpeg', '3gp', 'ogv', 'vob'];
export const SUB_EXT = ['srt', 'vtt', 'ass', 'ssa', 'sub'];
const ext = (n: string) => (n.includes('.') ? n.slice(n.lastIndexOf('.') + 1).toLowerCase() : '');
export const looksLikeVideo = (n: string) => VIDEO_EXT.includes(ext(n));
export const looksLikeSubtitle = (n: string) => SUB_EXT.includes(ext(n));

/** stable id from what we know of the file (two 32-bit rolling hashes) */
export function idOf(s: string): string {
  let a = 7,
    b = 5381;
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    a = (Math.imul(a, 31) + c) >>> 0;
    b = (Math.imul(b, 131) + c) >>> 0;
  }
  return a.toString(16).padStart(8, '0') + b.toString(16).padStart(8, '0');
}
export const progressKeyOf = (id: string) => 'file|local:' + id;

/** "The.Movie.2017.1080p.mkv" → "The Movie 2017 1080p" */
export function niceName(file: string): string {
  let s = file;
  if (looksLikeVideo(s)) s = s.slice(0, s.lastIndexOf('.'));
  return s.replace(/[._]+/g, ' ').replace(/\s+/g, ' ').trim();
}

export function sizeLabel(b?: number): string {
  if (!b || b <= 0) return '';
  if (b >= 1073741824) return (b / 1073741824).toFixed(1) + ' GB';
  return b >= 1048576 ? Math.round(b / 1048576) + ' MB' : Math.max(1, Math.round(b / 1024)) + ' KB';
}

/** where this device can pick files: Android app, PC hub, browsers — not the Samsung / LG TV apps */
export const canPickFiles = () => isAndroid() || !isTV();

// ── the recent list ───────────────────────────────────────────────────────
const KEY = 'janala:local-videos';
const MAX = 30;
let cache: LocalVideo[] | null = null;
const subs = new Set<() => void>();

function read(): LocalVideo[] {
  if (cache) return cache;
  try {
    const l = JSON.parse(localStorage.getItem(KEY) || '[]') as LocalVideo[];
    cache = Array.isArray(l) ? l.filter((x) => x && typeof x.id === 'string' && typeof x.name === 'string') : [];
  } catch {
    cache = [];
  }
  return cache;
}
function write(l: LocalVideo[]) {
  cache = l.slice(0, MAX);
  try {
    localStorage.setItem(KEY, JSON.stringify(cache));
  } catch {
    /* private mode / full */
  }
  subs.forEach((f) => f());
}
export const localVideos = () => read();
export const useLocalVideos = () =>
  useSyncExternalStore(
    (f) => {
      subs.add(f);
      return () => subs.delete(f);
    },
    read,
  );

export function remember(v: Omit<LocalVideo, 'at'> & { at?: number }): LocalVideo {
  const old = read().find((x) => x.id === v.id);
  const merged: LocalVideo = { ...old, ...v, subUri: v.subUri ?? old?.subUri, subName: v.subName ?? old?.subName, at: Date.now() };
  write([merged, ...read().filter((x) => x.id !== v.id)]);
  return merged;
}
export function forget(id: string) {
  write(read().filter((x) => x.id !== id));
  void db.set('sub:' + id, null);
}

// ── picking ───────────────────────────────────────────────────────────────
interface LocalFilesPlugin {
  pendingVideo(): Promise<{ uri?: string; name?: string; size?: number }>;
  pickVideo(): Promise<{ uri: string; name: string; size?: number }>;
  pickSubtitle(): Promise<{ uri: string; name: string }>;
}
const LocalFiles = registerPlugin<LocalFilesPlugin>('NativePlayer');

export type Picked = { video: LocalVideo; file?: File } | 'cancel' | 'unsupported' | 'notVideo';

/** a browser file dialog (PC / web); resolves null when the viewer closes it */
function browse(accept: string): Promise<File | null> {
  return new Promise((ok) => {
    const inp = document.createElement('input');
    inp.type = 'file';
    inp.accept = accept;
    inp.style.display = 'none';
    let done = false;
    const finish = (f: File | null) => {
      if (done) return;
      done = true;
      inp.remove();
      ok(f);
    };
    inp.onchange = () => finish(inp.files?.[0] ?? null);
    (inp as HTMLInputElement & { oncancel: (() => void) | null }).oncancel = () => finish(null);
    // closing the dialog: no change event; the window gets focus back instead
    window.addEventListener('focus', () => setTimeout(() => finish(inp.files?.[0] ?? null), 600), { once: true });
    document.body.appendChild(inp);
    inp.click();
  });
}

export async function pickVideo(): Promise<Picked> {
  if (isAndroid()) {
    try {
      const r = await LocalFiles.pickVideo();
      if (!r?.uri) return 'cancel';
      return { video: remember({ id: idOf(r.uri), uri: r.uri, name: r.name || 'Video', size: r.size }) };
    } catch (e) {
      const code = (e as { code?: string; message?: string })?.code ?? (e as Error)?.message;
      return code === 'cancel' || code === 'cancelled' ? 'cancel' : 'unsupported';
    }
  }
  if (!canPickFiles()) return 'unsupported';
  const f = await browse('video/*,' + VIDEO_EXT.map((x) => '.' + x).join(','));
  if (!f) return 'cancel';
  if (!looksLikeVideo(f.name) && !f.type.startsWith('video/')) return 'notVideo';
  return { video: remember({ id: idOf(f.name + '|' + f.size), name: f.name, size: f.size }), file: f };
}

/** PC / web: the same file again (Recent): it must have the same name and size */
export async function pickSameFile(v: LocalVideo): Promise<File | 'cancel' | 'other'> {
  const f = await browse('video/*,' + VIDEO_EXT.map((x) => '.' + x).join(','));
  if (!f) return 'cancel';
  return idOf(f.name + '|' + f.size) === v.id ? f : 'other';
}

/** the viewer's own subtitle for [v]; returns its name, or the reason it didn't work */
export async function pickSubtitle(v: LocalVideo): Promise<{ ok: string } | 'cancel' | 'unsupported' | 'notSub'> {
  if (isAndroid()) {
    try {
      const r = await LocalFiles.pickSubtitle();
      if (!r?.uri) return 'cancel';
      if (!looksLikeSubtitle(r.name)) return 'notSub';
      remember({ ...v, subUri: r.uri, subName: r.name });
      return { ok: r.name };
    } catch (e) {
      const code = (e as { code?: string })?.code;
      return code === 'cancel' ? 'cancel' : 'unsupported';
    }
  }
  const f = await browse(SUB_EXT.map((x) => '.' + x).join(','));
  if (!f) return 'cancel';
  if (!looksLikeSubtitle(f.name)) return 'notSub';
  const text = await f.text();
  await db.set('sub:' + v.id, { name: f.name, text });
  remember({ ...v, subName: f.name });
  return { ok: f.name };
}

export function removeSubtitle(v: LocalVideo) {
  void db.set('sub:' + v.id, null);
  write(read().map((x) => (x.id === v.id ? { ...x, subUri: undefined, subName: undefined } : x)));
}

/** the MediaFile the player opens (web subtitles come back from the db as a blob: address) */
export async function mediaFileOf(v: LocalVideo, file?: File): Promise<MediaFile> {
  const url = v.uri ?? (file ? URL.createObjectURL(file) : '');
  const out: MediaFile = { url, name: v.name, size: v.size, format: 'file', subs: [] };
  if (v.subUri) out.subs = [{ url: v.subUri, label: v.subName || 'Subtitle' }];
  else if (v.subName) {
    const s = await db.get<{ name: string; text: string } | null>('sub:' + v.id);
    if (s?.text) out.subs = [{ url: URL.createObjectURL(new Blob([s.text], { type: 'text/plain' })), label: s.name }];
  }
  return out;
}

/** Android "Open with Janala" from a file manager / WhatsApp / a gallery: the video waiting to play, or null */
export async function takeIncomingVideo(): Promise<LocalVideo | null> {
  if (!isAndroid()) return null;
  try {
    const r = await LocalFiles.pendingVideo();
    if (!r?.uri) return null;
    return remember({ id: idOf(r.uri), uri: r.uri, name: r.name || 'Video', size: r.size });
  } catch {
    return null; // an older app without this method
  }
}
