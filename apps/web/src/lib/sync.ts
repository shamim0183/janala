/**
 * Zero-login QR cross-device sync & voluntary Supporter perks for Normal Janala
 * (Web, Android OTA, LG webOS 3.9+, Samsung Tizen, PC Hub).
 * Shares the exact `/v1/sync` format with Janala Next (Flutter).
 */
import { useSyncExternalStore } from 'react';
import { cleanOrder } from '@janala/core';
import { cleanBackup, reviveBackup, type Backup } from './backup';
import { db } from './db';
import { exportListForSync, applyRemoteList, onListChange } from './mylist';
import { platform } from './platform';
import { settings, SPEEDS } from './settings';
import { continueTitles, stillInRow } from './continueRow';
import { indexProgress, isWatched, toast, useStore, type Progress } from './store';
import { deviceModel } from './usage';
import { loadLift, saveLift } from '../features/playback/presentation/subLift';
import { loadSubStyle, saveSubStyle, SUB_COLORS, SUB_SIZES } from '../features/playback/presentation/subStyle';
import { copyLayout, homeHidden, homeOrder, liveHidden } from './viewPrefs';
import {
  applyLive, COPY_WINDOW_MS, exportLive, exportSet, newestProg, planSet, touchLive, touchSet,
  type LiveMeta, type SetMeta, type SetVals,
} from './syncExtras';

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
  hasBankQr?: boolean;
  popupEnabled?: boolean;
  popupVersion?: number;
  popupTitleEn?: string;
  popupTitleBn?: string;
  popupBodyEn?: string;
  popupBodyBn?: string;
  supporters: { name: string; since: number }[];
}

export interface SupportDecision {
  id: number;
  status: 'approved' | 'rejected';
  at: number;
  amount?: number;
  name?: string;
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

export interface FeedbackReplyInfo {
  id: number;
  userName?: string;
  originalMessage: string;
  reply: string;
  repliedAt: number;
}

export interface SyncSnapshot {
  paired: boolean;
  syncing: boolean;
  supporter: boolean;
  supporterUntil: number;
  pendingRequest: boolean;
  supporterName: string;
  theme: string;
  previewLeft: number;
  devices: SyncDeviceInfo[];
  lastSyncAt: number;
  pairPin: string;
  pairPinExpiresAt: number;
  supportInfo: SupportPublicInfo | null;
  supportDecision: SupportDecision | null;
  deviceBanned: string | null;
  feedbackReply: FeedbackReplyInfo | null;
}

const KEY_SYNC = 'janala:sync:key';
const KEY_AT = 'janala:sync:at';
const KEY_DEVS = 'janala:sync:devs';
const KEY_SUP = 'janala:sync:sup';
const KEY_SUP_UNTIL = 'janala:sync:supuntil';
const KEY_PEND = 'janala:sync:pend';
const KEY_SUP_NAME = 'janala:sync:supname';
const KEY_THEME = 'janala:theme:id';
const KEY_THEME_AT = 'janala:theme:at';
const KEY_FIRST = 'janala:first-open-at';
const KEY_POPUP_VER = 'janala:sup:popup-ver';
const KEY_DEC_SEEN = 'janala:sup:dec-seen';
const KEY_POPUP_AT = 'janala:sup-popup-at';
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

function isActiveSupporter(flag: boolean, until: number): boolean {
  return flag && (until === 0 || until > Date.now());
}

const initSupFlag = lsGet(KEY_SUP) === '1';
const initSupUntil = Number(lsGet(KEY_SUP_UNTIL) || '0') || 0;
const initActive = isActiveSupporter(initSupFlag, initSupUntil);

let snapshot: SyncSnapshot = {
  paired: !!lsGet(KEY_SYNC),
  syncing: false,
  supporter: initActive,
  supporterUntil: initActive ? initSupUntil : 0,
  pendingRequest: lsGet(KEY_PEND) === '1',
  supporterName: lsGet(KEY_SUP_NAME),
  theme: lsGet(KEY_THEME) || 'red',
  previewLeft: 0,
  devices: (() => {
    try {
      const a = JSON.parse(lsGet(KEY_DEVS) || '[]');
      return Array.isArray(a) ? a : [];
    } catch {
      return [];
    }
  })(),
  lastSyncAt: Number(lsGet(KEY_AT) || '0') || 0,
  pairPin: '',
  pairPinExpiresAt: 0,
  supportInfo: null,
  supportDecision: null,
  deviceBanned: lsGet('janala:dev-banned') || null,
  feedbackReply: null,
};

let savedBeforePreview: string | null = null;
let previewTimer: ReturnType<typeof setInterval> | null = null;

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

export function supporterDaysLeft(): number | null {
  if (!isActiveSupporter(snapshot.supporter, snapshot.supporterUntil)) return 0;
  if (snapshot.supporterUntil === 0) return null; // Lifetime
  return Math.max(1, Math.ceil((snapshot.supporterUntil - Date.now()) / 86400_000));
}

export function applyThemeDom(id: string, allowLocked = false) {
  const valid = JANALA_THEMES.find((x) => x.id === id);
  const supActive = isActiveSupporter(snapshot.supporter, snapshot.supporterUntil);
  const active = valid && (allowLocked || valid.free || supActive) ? valid.id : 'red';
  const el = document.documentElement;
  for (let i = 0; i < JANALA_THEMES.length; i++) el.classList.remove('theme-' + JANALA_THEMES[i].id);
  el.classList.add('theme-' + active);
  el.setAttribute('data-theme', active);
}

export function stopThemePreview() {
  if (previewTimer) {
    clearInterval(previewTimer);
    previewTimer = null;
  }
  const restore = savedBeforePreview;
  savedBeforePreview = null;
  if (restore) {
    const valid = JANALA_THEMES.find((x) => x.id === restore);
    const supActive = isActiveSupporter(snapshot.supporter, snapshot.supporterUntil);
    const target = valid && (valid.free || supActive) ? valid.id : 'red';
    emit({ theme: target, previewLeft: 0 });
    applyThemeDom(target);
  } else if (snapshot.previewLeft > 0) {
    emit({ previewLeft: 0 });
  }
}

export function startThemePreview(id: string, seconds = 15) {
  const valid = JANALA_THEMES.find((x) => x.id === id);
  if (!valid) return;
  if (savedBeforePreview === null) savedBeforePreview = snapshot.theme;
  if (previewTimer) clearInterval(previewTimer);
  emit({ theme: valid.id, previewLeft: seconds });
  applyThemeDom(valid.id, true);
  previewTimer = setInterval(() => {
    if (snapshot.previewLeft <= 1) {
      stopThemePreview();
    } else {
      emit({ previewLeft: snapshot.previewLeft - 1 });
    }
  }, 1000);
}

export function setAppTheme(id: string, atMs?: number, notify = true) {
  const valid = JANALA_THEMES.find((x) => x.id === id);
  if (!valid) return false;
  if (!valid.free && !isActiveSupporter(snapshot.supporter, snapshot.supporterUntil)) return false;
  if (previewTimer) {
    clearInterval(previewTimer);
    previewTimer = null;
  }
  savedBeforePreview = null;
  lsSet(KEY_THEME, valid.id);
  lsSet(KEY_THEME_AT, String(atMs ?? Date.now()));
  emit({ theme: valid.id, previewLeft: 0 });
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
    // the same kind of id as directory.ts devId(): the daily count and the owner's device code take only 0-9 a-f
    id = [...crypto.getRandomValues(new Uint8Array(12))].map((b) => b.toString(16).padStart(2, '0')).join('');
    lsSet('janala:dev-id', id);
  }
  return id.slice(0, 16);
}

export function getDeviceId(): string {
  return devId();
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
  }, 2000);
}

const KEY_CONT_DEL = 'janala:cont-del';
function readContDel(): Record<string, number> {
  try {
    const raw = JSON.parse(lsGet(KEY_CONT_DEL) || '{}');
    return raw && typeof raw === 'object' ? raw : {};
  } catch {
    return {};
  }
}
function writeContDel(m: Record<string, number>) {
  lsSet(KEY_CONT_DEL, JSON.stringify(m));
}

// ── settings + Live TV favourites (rules in syncExtras.ts) ──
const KEY_SET = 'janala:sync:set';
const KEY_LIVE_META = 'janala:sync:live';
/** when this device was linked; gone once the one-time copy (Home layout, subtitle look) is done */
const KEY_COPY = 'janala:sync:copy';
const KEY_LIVE_FAVS = 'janala:live-favs';
let liveFavsCb: ((favs: string[]) => void) | null = null;
export function onLiveFavs(cb: (favs: string[]) => void): () => void {
  liveFavsCb = cb;
  return () => {
    if (liveFavsCb === cb) liveFavsCb = null;
  };
}

function readObj<T>(k: string): T | null {
  try {
    const v = JSON.parse(lsGet(k) || 'null');
    return v && typeof v === 'object' ? (v as T) : null;
  } catch {
    return null;
  }
}
const copyOpen = () => {
  const at = Number(lsGet(KEY_COPY) || '0') || 0;
  return at > 0 && Date.now() - at < COPY_WINDOW_MS;
};
const liveFavs = () => {
  const v = readObj<unknown[]>(KEY_LIVE_FAVS);
  return Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string') : [];
};
/** servers / playlists the viewer added by hand: their star stays on this device */
const ownServer = (id: string) => useStore.getState().servers.some((x) => x.id === id && x.source === 'user');

function currentSet(): SetVals {
  const s = settings.get();
  const st = loadSubStyle();
  return {
    lang: s.lang, aud: s.audioLangs, audx: s.audioBlock, sub: s.subLangs, subx: s.subBlock, subl: s.subLang || 'auto',
    // until the server list is loaded, nobody knows which ones are the viewer's own
    ...(useStore.getState().servers.length ? { fsrv: s.favServers.filter((id) => !ownServer(id)) } : {}),
    hhide: [...homeHidden()], horder: homeOrder(), hpin: s.pinRows || [], lhide: [...liveHidden()],
    ssize: Math.round(SUB_SIZES[st.size] * 100), scol: st.color, slift: Math.round(loadLift() * 100),
  };
}

/** something here changed and has not been sent yet */
let unsent = false;
/** note what changed here since the last sync */
function touchExtras(): { set: SetMeta; live: LiveMeta } {
  const a = touchSet(currentSet(), readObj<SetMeta>(KEY_SET), Date.now(), copyOpen());
  const b = touchLive(liveFavs(), readObj<LiveMeta>(KEY_LIVE_META), Date.now());
  const json = JSON.stringify(a.meta);
  lsSet(KEY_SET, json);
  lsSet(KEY_LIVE_META, JSON.stringify(b.meta));
  // full / private storage can't remember: then don't send again and again
  if ((a.changed || b.changed) && lsGet(KEY_SET) === json) unsent = true;
  return { set: a.meta, live: b.meta };
}

function applyExtras(data: Record<string, unknown>) {
  const mine = touchExtras();
  applySetPlan(planSet(data.set, currentSet(), mine.set, copyOpen()), mine.set);
  applyLiveItems(data.live, mine.live);
  // the other device has been here and the server knows settings: the one-time copy is over
  if (lsGet(KEY_COPY) && data.set && Array.isArray(data.devs) && data.devs.length > 1) lsDel(KEY_COPY);
}

function applySetPlan(plan: SetMeta, meta: SetMeta) {
  const keys = Object.keys(plan);
  if (keys.length) {
    const g = <T,>(k: string) => plan[k]?.v as T | undefined;
    const cur = settings.get();
    const fsrv = g<string[]>('fsrv');
    settings.set({
      lang: g<'bn' | 'en'>('lang') ?? cur.lang,
      audioLangs: plan.aud ? cleanOrder(g('aud')) : cur.audioLangs,
      audioBlock: plan.audx ? cleanOrder(g('audx')) : cur.audioBlock,
      subLangs: plan.sub ? cleanOrder(g('sub')) : cur.subLangs,
      subBlock: plan.subx ? cleanOrder(g('subx')) : cur.subBlock,
      subLang: g<string>('subl') ?? cur.subLang,
      pinRows: g<string[]>('hpin') ?? cur.pinRows,
      favServers: fsrv ? [...fsrv, ...cur.favServers.filter((id) => ownServer(id) && fsrv.indexOf(id) < 0)] : cur.favServers,
    });
    copyLayout({ home: g<string[]>('hhide'), live: g<string[]>('lhide'), order: g<string[]>('horder') });
    const size = g<number>('ssize');
    const color = g<number>('scol');
    if (size !== undefined || color !== undefined) {
      const st = loadSubStyle();
      const near = (v: number) => SUB_SIZES.reduce((b, x, i) => (Math.abs(x * 100 - v) < Math.abs(SUB_SIZES[b] * 100 - v) ? i : b), 0);
      saveSubStyle({ size: size === undefined ? st.size : near(size), color: color !== undefined && SUB_COLORS[color] ? color : st.color });
    }
    const lift = g<number>('slift');
    if (lift !== undefined) saveLift(lift / 100);
    // remember what is really set now, so taking a change over never looks like a change made here
    const now = currentSet();
    for (const k of keys) meta[k] = { v: now[k], u: plan[k].u };
    lsSet(KEY_SET, JSON.stringify(meta));
  }
}

function applyLiveItems(items: unknown, meta: LiveMeta) {
  const live = applyLive(items, liveFavs(), meta);
  if (live) {
    lsSet(KEY_LIVE_FAVS, JSON.stringify(live.favs));
    lsSet(KEY_LIVE_META, JSON.stringify(live.meta));
    liveFavsCb?.(live.favs);
  }
}

/** history and lists in the shape devices exchange */
function historyPayload() {
  const progStore = useStore.getState().progress;
  const delMap = readContDel();
  const prog: Record<string, { p: number; d: number; u: number; l?: string; w?: 1 }> = {};
  const ep: Record<string, { v: string; u: number }> = {};

  for (const [k, v] of Object.entries(progStore)) {
    if (!k || k.startsWith('file|') || !v || v.dur <= 0) continue;
    const u = v.at || Date.now();
    const done = v.pos > v.dur - 120 || v.pos > v.dur * 0.95;
    const savedPos = done ? 0 : Math.floor(v.pos);
    prog[k] = v.label ? { p: savedPos, d: Math.floor(v.dur), u, l: v.label.slice(0, 32) } : { p: savedPos, d: Math.floor(v.dur), u };
    if (isWatched(v)) prog[k].w = 1; // p goes back to 0 at the end, so "watched" travels on its own (same as Next)
    const parts = k.split('|');
    const tk = parts[0];
    if (parts[1] && /^\d+x\d+$/.test(parts[1])) {
      const se = parts[1].replace('x', ':');
      if (!ep[tk] || u > ep[tk].u) ep[tk] = { v: se, u };
    }
  }
  const contMap: Record<string, number> = {};
  for (const [k, u] of continueTitles(progStore)) if (k !== 'file' && (!delMap[k] || u > delMap[k])) contMap[k] = u;
  const cont: { k: string; u: number; del?: 1 }[] = Object.entries(contMap).map(([k, u]) => ({ k, u }));
  for (const [k, u] of Object.entries(delMap)) {
    if (!u || (contMap[k] && contMap[k] > u)) continue;
    cont.push({ k, u, del: 1 });
  }

  return { prog, continue: cont, later: exportListForSync('later'), fav: exportListForSync('fav'), ep };
}

function buildPayload() {
  const { prog, ...history } = historyPayload();
  const extras = touchExtras();
  unsent = false;
  const rest = {
    v: 1,
    theme: { v: savedBeforePreview || snapshot.theme, u: Number(lsGet(KEY_THEME_AT) || '0') || 0 },
    ...history,
    set: exportSet(extras.set),
    live: exportLive(extras.live),
    devs: [{ id: devId(), name: deviceModel() || 'Janala App', plat: platTag(), at: Date.now() }],
  };
  // the server takes at most 32 KB and 150 entries: the newest ones go
  return { ...rest, prog: newestProg(prog, 150, 31_000 - JSON.stringify(rest).length) };
}

/** everything the backup file holds (#148); see backup.ts for what is left out on purpose */
export function makeBackup(): Backup {
  const s = settings.get();
  const now = Date.now();
  const raw = {
    app: 'janala', kind: 'backup', v: 1, at: now,
    ...historyPayload(),
    live: exportLive(touchExtras().live),
    set: currentSet(),
    more: { speed: s.defaultSpeed, hideCam: s.hideCam },
  };
  return cleanBackup(raw, now)!; // the same filter on the way out: nothing unlisted can slip in
}

/**
 * Lists and ♥ channels in the file come back and are added to what is here; of the history the newer entry wins;
 * settings are taken from the file.
 */
export function restoreBackup(file: Backup) {
  const b = reviveBackup(file, makeBackup(), Date.now());
  applyHistory({ prog: b.prog, continue: b.continue, later: b.later, fav: b.fav });
  const mine = touchExtras();
  const now = Date.now();
  const cur = currentSet();
  const plan: SetMeta = {};
  for (const k of Object.keys(b.set)) if (k in cur && JSON.stringify(cur[k]) !== JSON.stringify(b.set[k])) plan[k] = { v: b.set[k], u: now };
  applySetPlan(plan, mine.set);
  applyLiveItems(b.live, mine.live);
  const { speed, hideCam } = b.more;
  settings.set({ ...(speed && SPEEDS.indexOf(speed) >= 0 ? { defaultSpeed: speed } : {}), ...(hideCam === undefined ? {} : { hideCam }) });
  onRebuildRows?.();
  pushSyncSoon();
}

function applySupporterMeta(sup: boolean, until: number, pend: boolean, supName: string) {
  const active = isActiveSupporter(sup, until);
  const nextUntil = active ? until : 0;
  if (
    active !== snapshot.supporter ||
    nextUntil !== snapshot.supporterUntil ||
    pend !== snapshot.pendingRequest ||
    (supName && supName !== snapshot.supporterName)
  ) {
    lsSet(KEY_SUP, active ? '1' : '0');
    lsSet(KEY_SUP_UNTIL, String(nextUntil));
    lsSet(KEY_PEND, pend ? '1' : '0');
    if (supName) lsSet(KEY_SUP_NAME, supName);
    emit({
      supporter: active,
      supporterUntil: nextUntil,
      pendingRequest: pend,
      supporterName: supName || snapshot.supporterName,
    });
    if (snapshot.previewLeft === 0) applyThemeDom(snapshot.theme);
  }
}

function applyRemote(data: Record<string, unknown>, sup: boolean, until: number, pend: boolean, supName: string) {
  applySupporterMeta(sup, until, pend, supName);

  const th = data.theme as { v?: string; u?: number } | undefined;
  const localThemeAt = Number(lsGet(KEY_THEME_AT) || '0') || 0;
  if (th?.v && (th.u || 0) > localThemeAt) {
    setAppTheme(th.v, th.u, false);
  }

  applyHistory(data);
  applyExtras(data);

  if (Array.isArray(data.devs)) {
    const devs = data.devs as SyncDeviceInfo[];
    lsSet(KEY_DEVS, JSON.stringify(devs));
    emit({ devices: devs });
  }
}

function applyHistory(data: Record<string, unknown>) {
  const delMap = readContDel();
  let delChanged = false;
  if (Array.isArray(data.continue)) {
    for (const item of data.continue as { k?: string; u?: number; del?: number }[]) {
      if (!item || typeof item !== 'object' || !item.k) continue;
      const k = String(item.k);
      const ru = Number(item.u || 0);
      const curDel = delMap[k] || 0;
      if (item.del === 1) {
        if (ru > curDel) {
          delMap[k] = ru;
          delChanged = true;
        }
      } else if (curDel && ru > curDel) {
        delete delMap[k];
        delChanged = true;
      }
    }
    if (delChanged) writeContDel(delMap);
  }

  const remoteProg = data.prog as Record<string, { p: number; d: number; u: number; l?: string; w?: number }> | undefined;
  {
    const cur = { ...useStore.getState().progress };
    let changed = false;
    if (remoteProg && typeof remoteProg === 'object') {
      for (const [k, rv] of Object.entries(remoteProg)) {
        if (!rv || typeof rv !== 'object') continue;
        const tk = k.split('|')[0];
        const dAt = delMap[tk] || 0;
        if (dAt && (rv.u || 0) <= dAt && rv.w !== 1) continue;
        const lv: Progress | undefined = cur[k];
        // only a NEWER entry wins: the same time is our own push coming back (with p = 0 once watched),
        // and taking it undid "watched" right after it was marked (#127)
        if (!lv || (rv.u || 0) > (lv.at || 0)) {
          const d = rv.w === 1 ? Math.max(rv.d || 0, 1) : rv.d || 0;
          cur[k] = { pos: rv.w === 1 ? d : rv.p || 0, dur: d, at: rv.u || Date.now(), ...(rv.l ? { label: rv.l } : {}) };
          changed = true;
        } else if (rv.w === 1 && rv.u === lv.at && !isWatched(lv)) {
          // the same play, but it reached this device before the server passed "watched" on
          const d = Math.max(rv.d || 0, lv.dur, 1);
          cur[k] = { ...lv, pos: d, dur: d };
          changed = true;
        }
      }
    }
    for (const [k, v] of Object.entries(cur)) {
      const dAt = delMap[k.split('|')[0]] || 0;
      // off "Continue watching" (Next also does this when an episode ends): watched marks stay
      if (dAt && (v.at || 0) <= dAt && !isWatched(v)) {
        delete cur[k];
        changed = true;
      } else if (dAt && (v.at || 0) <= dAt && v.more) {
        cur[k] = { ...v, more: false };
        changed = true;
      }
    }
    if (Array.isArray(data.continue) && stillInRow(cur, data.continue)) changed = true;
    if (changed) {
      useStore.setState({ progress: cur, progressByTitle: indexProgress(cur) });
      db.set('progress', cur);
      onRebuildRows?.();
    }
  }

  applyRemoteList('later', data.later);
  applyRemoteList('fav', data.fav);
}

function applySupportDecision(dec?: { id?: number; status?: string; at?: number; amount?: number; name?: string } | null) {
  if (!dec || !dec.id || (dec.status !== 'approved' && dec.status !== 'rejected')) return;
  const seen = Number(lsGet(KEY_DEC_SEEN) || '0') || 0;
  if (dec.id <= seen) return;
  emit({
    supportDecision: {
      id: dec.id,
      status: dec.status,
      at: Number(dec.at || 0),
      amount: Number(dec.amount || 0),
      name: String(dec.name || '').trim(),
    },
  });
}

export function dismissSupportDecision() {
  const cur = snapshot.supportDecision;
  if (cur?.id) lsSet(KEY_DEC_SEEN, String(cur.id));
  emit({ supportDecision: null });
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
    const j = (await r.json()) as {
      exists?: boolean;
      unchanged?: boolean;
      supporter?: boolean;
      supporterUntil?: number;
      pendingRequest?: boolean;
      lastDecision?: { id?: number; status?: string; at?: number } | null;
      supporterName?: string;
      updatedAt?: number;
      data?: Record<string, unknown>;
    };
    if (j.exists === false) {
      inFlight = false;
      return await pushSyncNow();
    }
    applySupportDecision(j.lastDecision);
    if (j.unchanged) {
      applySupporterMeta(!!j.supporter, Number(j.supporterUntil || 0), !!j.pendingRequest, j.supporterName || '');
      return true;
    }
    if (j.data) applyRemote(j.data, !!j.supporter, Number(j.supporterUntil || 0), !!j.pendingRequest, j.supporterName || '');
    const at = j.updatedAt || Date.now();
    lsSet(KEY_AT, String(at));
    emit({ lastSyncAt: at });
    return true;
  } catch {
    return false;
  } finally {
    inFlight = false;
    emit({ syncing: false });
    if (unsent) pushSyncSoon();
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
    const j = (await r.json()) as {
      supporter?: boolean;
      supporterUntil?: number;
      pendingRequest?: boolean;
      lastDecision?: { id?: number; status?: string; at?: number } | null;
      supporterName?: string;
      updatedAt?: number;
      data?: Record<string, unknown>;
    };
    applySupportDecision(j.lastDecision);
    if (j.data) applyRemote(j.data, !!j.supporter, Number(j.supporterUntil || 0), !!j.pendingRequest, j.supporterName || '');
    const at = j.updatedAt || Date.now();
    lsSet(KEY_AT, String(at));
    emit({ lastSyncAt: at });
    return true;
  } catch {
    return false;
  } finally {
    inFlight = false;
    emit({ syncing: false });
    if (unsent) pushSyncSoon();
  }
}

export async function ensureSyncRoom(): Promise<string> {
  let k = getSyncKey();
  if (!k) {
    k = generateKey();
    lsSet(KEY_SYNC, k);
    emit({ paired: true });
    await pushSyncNow();
  }
  return k;
}

export async function createPairPin(refresh = false): Promise<string | null> {
  // about to link a second device: this one may take its layout once
  if (snapshot.devices.length <= 1) lsSet(KEY_COPY, String(Date.now()));
  const k = await ensureSyncRoom();
  try {
    const path = refresh ? '/v1/sync/pin?new=1' : '/v1/sync/pin';
    const r = await fetch(`${dirBase()}${path}`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${k}`, ...appKeyHeaders() },
    });
    if (r.ok) {
      const j = (await r.json()) as { ok?: boolean; pin?: string; expiresAt?: number };
      const pin = String(j.pin || '');
      if (/^\d{4}$/.test(pin)) {
        emit({ pairPin: pin, pairPinExpiresAt: Number(j.expiresAt || 0) });
        return pin;
      }
    }
  } catch {
    /* offline */
  }
  return null;
}

export async function pairWithInputResult(raw: string): Promise<{ ok: boolean; msg: string }> {
  const bn = settings.get().lang === 'bn';
  const trimmed = (raw || '').trim();
  if (!trimmed) {
    return { ok: false, msg: bn ? '৪ ডিজিটের পেয়ার কোড দিন বা QR স্ক্যান করুন' : 'Enter the 4-digit Pair Code or scan a QR code' };
  }

  let k: string | null = null;
  const digits = trimmed.replace(/\s+/g, '');
  if (/^\d{4}$/.test(digits)) {
    try {
      const r = await fetch(`${dirBase()}/v1/sync/pin/claim`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', ...appKeyHeaders() },
        body: JSON.stringify({ pin: digits }),
      });
      const j = (await r.json()) as { ok?: boolean; key?: string; error?: string };
      if (r.ok && j.ok && j.key) {
        k = String(j.key);
      } else {
        return { ok: false, msg: j.error || (bn ? '৪ ডিজিটের কোডটি ভুল বা মেয়াদ শেষ' : '4-digit code is invalid or expired') };
      }
    } catch {
      return { ok: false, msg: bn ? 'সিংক সার্ভারে সংযোগ হয়নি — ইন্টারনেট চেক করুন' : 'Could not reach sync server — check internet' };
    }
  } else {
    k = parsePairInput(trimmed);
  }

  if (!k) {
    return { ok: false, msg: bn ? 'সঠিক ৪ ডিজিটের কোড বা QR নয়' : 'Invalid 4-digit code or QR payload' };
  }

  const prevKey = getSyncKey();
  const prevAt = lsGet(KEY_AT);
  const prevExtras = [KEY_SET, KEY_LIVE_META, KEY_COPY].map((x) => [x, lsGet(x)] as const);
  if (k !== prevKey) {
    // another group of devices: what was chosen before joining must not beat the group's own changes
    lsDel(KEY_SET);
    lsDel(KEY_LIVE_META);
    lsSet(KEY_COPY, String(Date.now()));
  }
  lsSet(KEY_SYNC, k);
  lsSet(KEY_AT, '0');
  emit({ paired: true });

  const ok = await pushSyncNow();
  if (!ok) {
    for (const [x, v] of prevExtras) v ? lsSet(x, v) : lsDel(x);
    if (prevKey) {
      lsSet(KEY_SYNC, prevKey);
      if (prevAt) lsSet(KEY_AT, prevAt);
      emit({ paired: true });
    } else {
      lsDel(KEY_SYNC);
      lsDel(KEY_AT);
      emit({ paired: false });
    }
    return { ok: false, msg: bn ? 'সিংক হয়নি — ইন্টারনেট বা সার্ভার চেক করুন' : 'Sync failed — check internet or server status' };
  }

  emit({ pairPin: '', pairPinExpiresAt: 0 });
  const devs = snapshot.devices.length;
  const msg =
    devs > 1
      ? bn
        ? `ডিভাইস লিংক ও সিংক সম্পন্ন! (${devs}টি ডিভাইস · Watchlist আপডেট হয়েছে) ✓`
        : `Devices linked & synced! (${devs} devices · Watchlist updated) ✓`
      : bn
        ? 'ক্লাউডের সাথে লিংক ও সিংক সম্পন্ন! Watchlist ও Continue Watching সেভ হয়েছে ✓'
        : 'Linked & synced with cloud! Watchlist & Continue Watching saved ✓';
  return { ok: true, msg };
}

export async function pairWithInput(raw: string): Promise<boolean> {
  return (await pairWithInputResult(raw)).ok;
}

export function unlinkSync() {
  if (pushTimer) clearTimeout(pushTimer);
  lsDel(KEY_SYNC);
  lsDel(KEY_AT);
  lsDel(KEY_DEVS);
  lsDel(KEY_SET);
  lsDel(KEY_LIVE_META);
  lsDel(KEY_COPY);
  emit({ paired: false, devices: [], pairPin: '', pairPinExpiresAt: 0, lastSyncAt: 0 });
}

export function supportQrUrl(): string {
  return `${dirBase()}/v1/supporters/qr`;
}

export function supportBankQrUrl(): string {
  return `${dirBase()}/v1/supporters/bank-qr`;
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
        hasBankQr: !!c.hasBankQr,
        popupEnabled: !!c.popupEnabled,
        popupVersion: Number(c.popupVersion || 1),
        popupTitleEn: c.popupTitleEn || '',
        popupTitleBn: c.popupTitleBn || '',
        popupBodyEn: c.popupBodyEn || '',
        popupBodyBn: c.popupBodyBn || '',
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

function deviceModelLabel(): string {
  const ua = typeof navigator !== 'undefined' ? navigator.userAgent || '' : '';
  const p = platform();
  if (p === 'tizen') return 'Samsung Smart TV (Tizen)';
  if (p === 'webos') return 'LG Smart TV (webOS)';
  const and = /Android\s+([\d.]+);\s*([^;)]+?)(?:\s+Build\/|[;)])/i.exec(ua);
  if (and) {
    const model = and[2].trim();
    if (model && model !== 'K' && model.toLowerCase() !== 'wv') return `${model} (Android ${and[1]})`;
    return `Android ${and[1]}`;
  }
  if (/iPhone/i.test(ua)) return 'iPhone';
  if (/iPad/i.test(ua)) return 'iPad';
  if (/Windows/i.test(ua)) return p === 'hub' ? 'Windows PC (Hub)' : 'Windows PC';
  if (/Macintosh|Mac OS/i.test(ua)) return 'Mac';
  if (/Linux/i.test(ua)) return 'Linux PC';
  return p || 'Device';
}

export function getSavedUserName(): string {
  return (lsGet('janala:user-name') || snapshot.supporterName || '').trim();
}

export async function submitUserFeedback(opts: {
  mood: 'love' | 'good' | 'idea';
  name: string;
  message: string;
}): Promise<{ ok: boolean; msg: string }> {
  const bn = settings.get().lang === 'bn';
  const name = (opts.name || '').trim();
  const message = (opts.message || '').trim();
  if (name.length < 2) {
    return { ok: false, msg: bn ? 'অনুগ্রহ করে আপনার নাম লিখুন' : 'Please enter your name first' };
  }
  if (message.length < 2) {
    return { ok: false, msg: bn ? 'আপনার মতামত বা আইডিয়া একটু লিখে দিন' : 'Please write a short message first' };
  }
  lsSet('janala:user-name', name);
  try {
    const r = await fetch(`${dirBase()}/v1/feedback`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', ...appKeyHeaders() },
      body: JSON.stringify({ mood: opts.mood, name, message, platform: platform(), dev: devId(), deviceModel: deviceModelLabel() }),
    });
    const j = (await r.json().catch(() => ({}))) as { ok?: boolean; error?: string };
    if (r.ok && j.ok) {
      return { ok: true, msg: bn ? 'আপনার মতামত পৌঁছে গেছে, অসংখ্য ধন্যবাদ! ❤️' : 'Feedback sent, thank you so much! ❤️' };
    }
    return { ok: false, msg: j.error || (bn ? 'পাঠানো যায়নি, পরে আবার চেষ্টা করুন' : 'Could not send feedback') };
  } catch {
    return { ok: false, msg: bn ? 'সার্ভারে সংযোগ হয়নি' : 'Could not reach server' };
  }
}

export function isValidBkashTrxId(raw: string): boolean {
  const s = (raw || '').trim().toUpperCase().replace(/\s+/g, '');
  return /^[A-Z0-9]{10}$/.test(s) && /[A-Z]/.test(s) && /[0-9]/.test(s);
}

export async function submitSupportRequest(opts: {
  method: 'bkash' | 'bank_qr' | 'nagad' | 'bmac';
  trxId: string;
  amount?: string;
  wallName?: string;
  proofImg?: string;
}): Promise<{ ok: boolean; msg: string }> {
  const bn = settings.get().lang === 'bn';
  const trxId = (opts.trxId || '').trim().toUpperCase().replace(/\s+/g, '');
  const proofImg = (opts.proofImg || '').trim();
  if (trxId) {
    if (opts.method === 'bank_qr') {
      if (!/^[A-Z0-9_-]{6,32}$/.test(trxId)) {
        return {
          ok: false,
          msg: bn
            ? 'সঠিক ব্যাংক রেফারেন্স / TrxID দিন (৬–৩২ অক্ষর) অথবা পেমেন্টের স্ক্রিনশট দিন'
            : 'Enter a valid Bank Ref / TrxID (6–32 chars) or attach a screenshot',
        };
      }
    } else if (!isValidBkashTrxId(trxId)) {
      return {
        ok: false,
        msg: bn
          ? 'সঠিক ১০ অক্ষরের bKash TrxID দিন (যেমন: DLA0MAK256) অথবা পেমেন্টের স্ক্রিনশট দিন'
          : 'Enter a valid 10-character bKash TrxID (e.g. DLA0MAK256) or attach a screenshot',
      };
    }
  } else if (!proofImg) {
    return {
      ok: false,
      msg: bn
        ? 'সঠিক TrxID / ব্যাংক রেফারেন্স দিন অথবা পেমেন্টের স্ক্রিনশট আপলোড করুন'
        : 'Enter your TrxID / Bank Ref or upload a payment screenshot',
    };
  }
  const key = await ensureSyncRoom();
  try {
    const r = await fetch(`${dirBase()}/v1/supporter/request`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', ...appKeyHeaders() },
      body: JSON.stringify({
        method: opts.method,
        trxId,
        amount: (opts.amount || '').trim(),
        name: (opts.wallName || '').trim(),
        dev: devId(),
        deviceModel: deviceModelLabel(),
        ...(proofImg ? { proofImg } : {}),
      }),
    });
    const j = (await r.json()) as { ok?: boolean; error?: string };
    if (r.ok && j.ok) {
      lsSet(KEY_PEND, '1');
      emit({ pendingRequest: true });
      return {
        ok: true,
        msg: bn
          ? 'সাবমিট হয়েছে! অ্যাডমিন অ্যাপ্রুভ করলেই এই পুরো মাসে পপআপ বন্ধ হবে ও ৫টি থিম অটো আনলক হবে।'
          : 'Submitted! Once verified, this popup hides for 30 days & all 5 themes unlock automatically.',
      };
    }
    return { ok: false, msg: j.error || (bn ? 'রিকোয়েস্ট পাঠানো যায়নি' : 'Could not submit request') };
  } catch {
    return { ok: false, msg: bn ? 'সার্ভারে সংযোগ হয়নি' : 'Could not reach server' };
  }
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
    const j = (await r.json()) as { ok?: boolean; supporterUntil?: number; error?: string };
    if (r.ok && j.ok) {
      const until = Number(j.supporterUntil || 0);
      lsSet(KEY_SUP, '1');
      lsSet(KEY_SUP_UNTIL, String(until));
      lsSet(KEY_PEND, '0');
      if (wallName.trim()) lsSet(KEY_SUP_NAME, wallName.trim());
      emit({ supporter: true, supporterUntil: until, pendingRequest: false, supporterName: wallName.trim() || snapshot.supporterName });
      applyThemeDom(snapshot.theme);
      fetchSupportInfo(true);
      return { ok: true, msg: bn ? 'সাপোর্টার আনলক হয়েছে! ব্যাজ ও ৫টি এক্সট্রা থিম চালু ✨' : 'Supporter unlocked! Badge & 5 extra themes active ✨' };
    }
    return { ok: false, msg: j.error || (bn ? 'কোড অ্যাক্টিভ করা যায়নি' : 'Could not redeem code') };
  } catch {
    return { ok: false, msg: bn ? 'সার্ভারে সংযোগ হয়নি' : 'Could not reach server' };
  }
}

/** Admin-controlled Support & Feedback popup: ONLY auto-shows when Admin turns popupEnabled ON (once per campaign version). */
export function shouldShowSupportPopup(info?: SupportPublicInfo | null): boolean {
  const cfg = info ?? snapshot.supportInfo;
  if (!cfg?.popupEnabled) return false;
  const ver = Number(cfg.popupVersion || 1);
  const seen = Number(lsGet(KEY_POPUP_VER) || '0') || 0;
  return ver > seen;
}

export function markSupportPopupShown(version?: number) {
  const ver = version ?? Number(snapshot.supportInfo?.popupVersion || Date.now());
  lsSet(KEY_POPUP_VER, String(ver));
  lsSet(KEY_POPUP_AT, String(Date.now()));
}

async function handleIncomingPairUrl(url?: string | null) {
  if (!url || !/(?:^janala:\/\/pair|[?&#](?:k|key)=)/i.test(url)) return;
  const res = await pairWithInputResult(url);
  toast(res.msg, res.ok ? 'ok' : 'err');
}

export async function checkDeviceBan(): Promise<boolean> {
  try {
    const r = await fetch(`${dirBase()}/v1/device-status?dev=${encodeURIComponent(devId())}`, {
      headers: appKeyHeaders(),
    });
    if (!r.ok) return !!snapshot.deviceBanned;
    const j = (await r.json()) as {
      banned?: boolean;
      reason?: string;
      feedbackReply?: FeedbackReplyInfo | null;
    };
    const fr = j.feedbackReply && j.feedbackReply.reply ? j.feedbackReply : null;
    const seenKey = fr ? `${fr.id}:${fr.repliedAt || 0}` : '';
    const nextReply = fr && lsGet('janala:fb-reply-seen') !== seenKey ? fr : null;
    if (j.banned) {
      const reason = j.reason || 'banned';
      lsSet('janala:dev-banned', reason);
      emit({ deviceBanned: reason, feedbackReply: nextReply });
      return true;
    }
    lsDel('janala:dev-banned');
    if (snapshot.deviceBanned !== null || nextReply !== snapshot.feedbackReply) {
      emit({ deviceBanned: null, feedbackReply: nextReply });
    }
    return false;
  } catch {
    return !!snapshot.deviceBanned;
  }
}

export function dismissFeedbackReply(reply: FeedbackReplyInfo) {
  lsSet('janala:fb-reply-seen', `${reply.id}:${reply.repliedAt || 0}`);
  emit({ feedbackReply: null });
  fetch(`${dirBase()}/v1/feedback/reply-seen`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...appKeyHeaders() },
    body: JSON.stringify({ id: reply.id, dev: devId() }),
  }).catch(() => {});
}

export function initSync() {
  if (!lsGet(KEY_FIRST)) lsSet(KEY_FIRST, String(Date.now()));
  applyThemeDom(snapshot.theme);
  onListChange(pushSyncSoon);
  settings.subscribe(() => {
    if (!getSyncKey() || inFlight) return;
    touchExtras();
    if (unsent) pushSyncSoon();
  });
  if (getSyncKey()) pullSync();
  void checkDeviceBan();
  handleIncomingPairUrl(window.location.href);
  import('@capacitor/app')
    .then(({ App }) => {
      App.getLaunchUrl()
        .then((u) => handleIncomingPairUrl(u?.url))
        .catch(() => {});
      App.addListener('appUrlOpen', (ev) => {
        handleIncomingPairUrl(ev?.url);
      });
    })
    .catch(() => {});
  document.addEventListener('visibilitychange', () => {
    if (!getSyncKey()) return;
    if (document.hidden) pushSyncNow();
    else pullSync();
  });
  window.addEventListener('pagehide', () => {
    if (getSyncKey()) pushSyncNow();
  });
  setInterval(() => {
    if (!document.hidden && getSyncKey()) pullSync();
  }, 60_000);
}
