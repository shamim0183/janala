/**
 * Zero-login QR cross-device sync & voluntary Supporter perks for Normal Janala
 * (Web, Android OTA, LG webOS 3.9+, Samsung Tizen, PC Hub).
 * Shares the exact `/v1/sync` format with Janala Next (Flutter).
 */
import { useSyncExternalStore } from 'react';
import { db } from './db';
import { exportListForSync, applyRemoteList, onListChange } from './mylist';
import { platform } from './platform';
import { settings } from './settings';
import { indexProgress, useStore, type Progress } from './store';
import { deviceModel } from './usage';

export interface SyncDeviceInfo {
  id: string;
  name: string;
  plat: string;
  at: number;
}

export interface SupportPublicInfo {
  bkash: string;
  nagad: string;
  bmac: string;
  telegram: string;
  noteEn: string;
  noteBn: string;
  hasQr?: boolean;
  supporters: { name: string; since: number }[];
}

export interface JanalaThemeDef {
  id: string;
  en: string;
  bn: string;
  accent: string;
  bg: string;
  free?: boolean;
}

export const JANALA_THEMES: JanalaThemeDef[] = [
  { id: 'red', en: 'Janala Red', bn: 'জানালা রেড', accent: '#e50914', bg: '#07070a', free: true },
  { id: 'oled', en: 'OLED Black', bn: 'OLED ব্ল্যাক', accent: '#e50914', bg: '#000000' },
  { id: 'emerald', en: 'BD Emerald', bn: 'এমেরাল্ড গ্রিন', accent: '#10b981', bg: '#050908' },
  { id: 'gold', en: 'Royal Gold', bn: 'রয়্যাল গোল্ড', accent: '#f59e0b', bg: '#090805' },
  { id: 'blue', en: 'Midnight Blue', bn: 'মিডনাইট ব্লু', accent: '#3b82f6', bg: '#050810' },
  { id: 'violet', en: 'AMOLED Violet', bn: 'ভায়োলেট', accent: '#a855f7', bg: '#040308' },
];

export interface SyncSnapshot {
  paired: boolean;
  syncing: boolean;
  supporter: boolean;
  supporterName: string;
  theme: string;
  devices: SyncDeviceInfo[];
  lastSyncAt: number;
  supportInfo: SupportPublicInfo | null;
}

const KEY_SYNC = 'janala:sync:key';
const KEY_AT = 'janala:sync:at';
const KEY_DEVS = 'janala:sync:devs';
const KEY_SUP = 'janala:sync:sup';
const KEY_SUP_NAME = 'janala:sync:supname';
const KEY_THEME = 'janala:theme:id';
const KEY_THEME_AT = 'janala:theme:at';
const ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';

function lsGet(k: string): string {
  try {
    return localStorage.getItem(k) || '';
  } catch {
    return '';
  }
}
function lsSet(k: string, v: string) {
  try {
    localStorage.setItem(k, v);
  } catch {
    /* private mode */
  }
}
function lsDel(k: string) {
  try {
    localStorage.removeItem(k);
  } catch {
    /* ignore */
  }
}

let snapshot: SyncSnapshot = {
  paired: !!lsGet(KEY_SYNC),
  syncing: false,
  supporter: lsGet(KEY_SUP) === '1',
  supporterName: lsGet(KEY_SUP_NAME),
  theme: lsGet(KEY_THEME) || 'red',
  devices: (() => {
    try {
      const a = JSON.parse(lsGet(KEY_DEVS) || '[]');
      return Array.isArray(a) ? a : [];
    } catch {
      return [];
    }
  })(),
  lastSyncAt: Number(lsGet(KEY_AT) || '0') || 0,
  supportInfo: null,
};

const listeners = new Set<() => void>();
function emit(patch: Partial<SyncSnapshot>) {
  snapshot = { ...snapshot, ...patch };
  listeners.forEach((f) => f());
}

export const useSyncState = () =>
  useSyncExternalStore(
    (f) => {
      listeners.add(f);
      return () => listeners.delete(f);
    },
    () => snapshot,
  );

export function applyThemeDom(id: string) {
  const valid = JANALA_THEMES.find((x) => x.id === id);
  const active = valid && (valid.free || snapshot.supporter) ? valid.id : 'red';
  const el = document.documentElement;
  for (let i = 0; i < JANALA_THEMES.length; i++) el.classList.remove('theme-' + JANALA_THEMES[i].id);
  el.classList.add('theme-' + active);
  el.setAttribute('data-theme', active);
}

export function setAppTheme(id: string, atMs?: number, notify = true) {
  const valid = JANALA_THEMES.find((x) => x.id === id);
  if (!valid) return false;
  if (!valid.free && !snapshot.supporter) return false;
  lsSet(KEY_THEME, valid.id);
  lsSet(KEY_THEME_AT, String(atMs ?? Date.now()));
  emit({ theme: valid.id });
  applyThemeDom(valid.id);
  if (notify) pushSyncSoon();
  return true;
}

export function getSyncKey(): string {
  return lsGet(KEY_SYNC);
}

export function qrPayloadFor(key: string): string {
  return 'janala://pair?k=' + key;
}

export function formatPairCode(key: string): string {
  const clean = key.replace(/[^A-Za-z0-9_-]/g, '');
  const parts: string[] = [];
  for (let i = 0; i < clean.length; i += 4) parts.push(clean.slice(i, i + 4));
  return 'JNL-' + parts.join('-');
}

export function parsePairInput(raw: string): string | null {
  let s = (raw || '').trim();
  if (!s) return null;
  if (s.indexOf('://') >= 0) {
    const m = /[?&#](?:k|key)=([A-Za-z0-9_-]{12,128})/.exec(s) || /#([A-Za-z0-9_-]{12,128})$/.exec(s);
    if (m) s = m[1];
  }
  s = s.replace(/^JNL-/i, '').replace(/[\s-]+/g, '');
  if (s.length < 12 || s.length > 128 || !/^[A-Za-z0-9_-]+$/.test(s)) return null;
  return s;
}

function generateKey(): string {
  const bytes = new Uint8Array(24);
  if (typeof crypto !== 'undefined' && crypto.getRandomValues) crypto.getRandomValues(bytes);
  else for (let i = 0; i < 24; i++) bytes[i] = Math.floor(Math.random() * 256);
  let out = '';
  for (let i = 0; i < 24; i++) out += ALPHABET[bytes[i] % ALPHABET.length];
  return out;
}

function dirBase(): string {
  return (settings.get().directoryUrl || 'https://janala-directory.janala-bd.workers.dev').replace(/\/+$/, '');
}

function appKeyHeaders(): Record<string, string> {
  const k = (import.meta.env.VITE_APP_KEY as string) || '';
  return k ? { 'X-Janala-Key': k } : {};
}

function devId(): string {
  let id = lsGet('janala:dev-id');
  if (!id) {
    id = generateKey().slice(0, 16);
    lsSet('janala:dev-id', id);
  }
  return id.slice(0, 16);
}

function platTag(): string {
  const p = platform();
  if (p === 'webos') return 'lg';
  if (p === 'tizen') return 'samsung';
  if (p === 'hub') return 'pc';
  return p;
}

let pushTimer: ReturnType<typeof setTimeout> | null = null;
let inFlight = false;
let onRebuildRows: (() => void) | null = null;

export function registerSyncRebuild(fn: () => void) {
  onRebuildRows = fn;
}

export function pushSyncSoon() {
  if (!getSyncKey()) return;
  if (pushTimer) clearTimeout(pushTimer);
  pushTimer = setTimeout(() => {
    pushTimer = null;
    pushSyncNow();
  }, 8000);
}

function buildPayload() {
  const progStore = useStore.getState().progress;
  const prog: Record<string, { p: number; d: number; u: number; l?: string }> = {};
  const contMap: Record<string, number> = {};
  const ep: Record<string, { v: string; u: number }> = {};

  for (const [k, v] of Object.entries(progStore)) {
    if (!k || k.startsWith('file|') || !v || v.dur <= 0) continue;
    const u = v.at || Date.now();
    const done = v.pos > v.dur - 120 || v.pos > v.dur * 0.95;
    const savedPos = done ? 0 : Math.floor(v.pos);
    prog[k] = v.label ? { p: savedPos, d: Math.floor(v.dur), u, l: v.label.slice(0, 32) } : { p: savedPos, d: Math.floor(v.dur), u };
    const parts = k.split('|');
    const tk = parts[0];
    if (!done && v.pos >= 60 && (!contMap[tk] || u > contMap[tk])) contMap[tk] = u;
    if (parts[1] && /^\d+x\d+$/.test(parts[1])) {
      const se = parts[1].replace('x', ':');
      if (!ep[tk] || u > ep[tk].u) ep[tk] = { v: se, u };
    }
  }
  const cont = Object.entries(contMap).map(([k, u]) => ({ k, u }));

  return {
    v: 1,
    theme: { v: snapshot.theme, u: Number(lsGet(KEY_THEME_AT) || '0') || 0 },
    continue: cont,
    later: exportListForSync('later'),
    fav: exportListForSync('fav'),
    prog,
    ep,
    devs: [{ id: devId(), name: deviceModel() || 'Janala App', plat: platTag(), at: Date.now() }],
  };
}

function applyRemote(data: Record<string, unknown>, sup: boolean, supName: string) {
  if (sup !== snapshot.supporter || (supName && supName !== snapshot.supporterName)) {
    lsSet(KEY_SUP, sup ? '1' : '0');
    if (supName) lsSet(KEY_SUP_NAME, supName);
    emit({ supporter: sup, supporterName: supName || snapshot.supporterName });
    applyThemeDom(snapshot.theme);
  }

  const th = data.theme as { v?: string; u?: number } | undefined;
  const localThemeAt = Number(lsGet(KEY_THEME_AT) || '0') || 0;
  if (th?.v && (th.u || 0) > localThemeAt) {
    setAppTheme(th.v, th.u, false);
  }

  const remoteProg = data.prog as Record<string, { p: number; d: number; u: number; l?: string }> | undefined;
  if (remoteProg && typeof remoteProg === 'object') {
    const cur = { ...useStore.getState().progress };
    let changed = false;
    for (const [k, rv] of Object.entries(remoteProg)) {
      if (!rv || typeof rv !== 'object') continue;
      const lv: Progress | undefined = cur[k];
      if (!lv || (rv.u || 0) >= (lv.at || 0)) {
        cur[k] = { pos: rv.p || 0, dur: rv.d || 0, at: rv.u || Date.now(), ...(rv.l ? { label: rv.l } : {}) };
        changed = true;
      }
    }
    if (changed) {
      useStore.setState({ progress: cur, progressByTitle: indexProgress(cur) });
      db.set('progress', cur);
      onRebuildRows?.();
    }
  }

  applyRemoteList('later', data.later);
  applyRemoteList('fav', data.fav);

  if (Array.isArray(data.devs)) {
    const devs = data.devs as SyncDeviceInfo[];
    lsSet(KEY_DEVS, JSON.stringify(devs));
    emit({ devices: devs });
  }
}

export async function pullSync(force = false): Promise<boolean> {
  const key = getSyncKey();
  if (!key || inFlight) return false;
  inFlight = true;
  emit({ syncing: true });
  try {
    const since = force ? 0 : Number(lsGet(KEY_AT) || '0') || 0;
    const r = await fetch(`${dirBase()}/v1/sync?since=${since}`, {
      headers: { Authorization: `Bearer ${key}`, ...appKeyHeaders() },
    });
    if (!r.ok) return false;
    const j = (await r.json()) as { exists?: boolean; unchanged?: boolean; supporter?: boolean; supporterName?: string; updatedAt?: number; data?: Record<string, unknown> };
    if (j.exists === false) {
      inFlight = false;
      return await pushSyncNow();
    }
    if (j.unchanged) {
      if (!!j.supporter !== snapshot.supporter) {
        lsSet(KEY_SUP, j.supporter ? '1' : '0');
        emit({ supporter: !!j.supporter, supporterName: j.supporterName || snapshot.supporterName });
        applyThemeDom(snapshot.theme);
      }
      return true;
    }
    if (j.data) applyRemote(j.data, !!j.supporter, j.supporterName || '');
    const at = j.updatedAt || Date.now();
    lsSet(KEY_AT, String(at));
    emit({ lastSyncAt: at });
    return true;
  } catch {
    return false;
  } finally {
    inFlight = false;
    emit({ syncing: false });
  }
}

export async function pushSyncNow(): Promise<boolean> {
  if (pushTimer) {
    clearTimeout(pushTimer);
    pushTimer = null;
  }
  const key = getSyncKey();
  if (!key || inFlight) return false;
  inFlight = true;
  emit({ syncing: true });
  try {
    const r = await fetch(`${dirBase()}/v1/sync`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', ...appKeyHeaders() },
      body: JSON.stringify(buildPayload()),
    });
    if (!r.ok) return false;
    const j = (await r.json()) as { supporter?: boolean; supporterName?: string; updatedAt?: number; data?: Record<string, unknown> };
    if (j.data) applyRemote(j.data, !!j.supporter, j.supporterName || '');
    const at = j.updatedAt || Date.now();
    lsSet(KEY_AT, String(at));
    emit({ lastSyncAt: at });
    return true;
  } catch {
    return false;
  } finally {
    inFlight = false;
    emit({ syncing: false });
  }
}

export async function ensureSyncRoom(): Promise<string> {
  let k = getSyncKey();
  if (!k) {
    k = generateKey();
    lsSet(KEY_SYNC, k);
    emit({ paired: true });
    pushSyncNow();
  }
  return k;
}

export async function pairWithInput(raw: string): Promise<boolean> {
  const k = parsePairInput(raw);
  if (!k) return false;
  lsSet(KEY_SYNC, k);
  lsSet(KEY_AT, '0');
  emit({ paired: true });
  return await pushSyncNow();
}

export function unlinkSync() {
  if (pushTimer) clearTimeout(pushTimer);
  lsDel(KEY_SYNC);
  lsDel(KEY_AT);
  lsDel(KEY_DEVS);
  emit({ paired: false, devices: [], lastSyncAt: 0 });
}

export function supportQrUrl(): string {
  return `${dirBase()}/v1/supporters/qr`;
}

export async function fetchSupportInfo(force = false): Promise<SupportPublicInfo> {
  if (!force && snapshot.supportInfo) return snapshot.supportInfo;
  try {
    const r = await fetch(`${dirBase()}/v1/supporters`, { headers: appKeyHeaders() });
    if (r.ok) {
      const j = (await r.json()) as { config?: Partial<SupportPublicInfo>; supporters?: { name: string; since: number }[] };
      const c = j.config || {};
      const info: SupportPublicInfo = {
        bkash: c.bkash || '',
        nagad: c.nagad || '',
        bmac: c.bmac || '',
        telegram: c.telegram || '',
        noteEn: c.noteEn || '',
        noteBn: c.noteBn || '',
        hasQr: !!c.hasQr,
        supporters: Array.isArray(j.supporters) ? j.supporters : [],
      };
      emit({ supportInfo: info });
      return info;
    }
  } catch {
    /* offline */
  }
  return snapshot.supportInfo || { bkash: '', nagad: '', bmac: '', telegram: '', noteEn: '', noteBn: '', supporters: [] };
}

export async function redeemSupporterCode(rawCode: string, wallName = ''): Promise<{ ok: boolean; msg: string }> {
  const code = (rawCode || '').trim().toUpperCase().replace(/\s+/g, '');
  const bn = settings.get().lang === 'bn';
  if (!/^SUP-[A-Z0-9]{4}-[A-Z0-9]{4}$/.test(code)) {
    return { ok: false, msg: bn ? 'সঠিক কোড দিন (যেমন SUP-XXXX-XXXX)' : 'Enter a valid code like SUP-XXXX-XXXX' };
  }
  const key = await ensureSyncRoom();
  try {
    const r = await fetch(`${dirBase()}/v1/supporter/redeem`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', ...appKeyHeaders() },
      body: JSON.stringify({ code, name: wallName.trim() }),
    });
    const j = (await r.json()) as { ok?: boolean; error?: string };
    if (r.ok && j.ok) {
      lsSet(KEY_SUP, '1');
      if (wallName.trim()) lsSet(KEY_SUP_NAME, wallName.trim());
      emit({ supporter: true, supporterName: wallName.trim() || snapshot.supporterName });
      applyThemeDom(snapshot.theme);
      fetchSupportInfo(true);
      return { ok: true, msg: bn ? 'সাপোর্টার আনলক হয়েছে! ব্যাজ ও ৫টি এক্সট্রা থিম চালু ✨' : 'Supporter unlocked! Badge & 5 extra themes active ✨' };
    }
    return { ok: false, msg: j.error || (bn ? 'কোড অ্যাক্টিভ করা যায়নি' : 'Could not redeem code') };
  } catch {
    return { ok: false, msg: bn ? 'সার্ভারে সংযোগ হয়নি' : 'Could not reach server' };
  }
}

export function initSync() {
  applyThemeDom(snapshot.theme);
  onListChange(pushSyncSoon);
  if (getSyncKey()) pullSync();
  document.addEventListener('visibilitychange', () => {
    if (!document.hidden && getSyncKey()) pullSync();
  });
}
