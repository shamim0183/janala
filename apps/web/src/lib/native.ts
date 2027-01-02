/** Native extras: voice search, external player, Android back button. All optional. */
import { registerPlugin } from '@capacitor/core';
import type { HttpRequest, HttpResponse } from '@janala/core';
import { App } from '@capacitor/app';
import { SpeechRecognition } from '@capacitor-community/speech-recognition';
import { isAndroid, platform } from './platform';
import type { LiveFail } from '@janala/core';
import { holdHealth } from './channelHealth';
import { settings } from './settings';
import { fellAsleep, lendSleep, sleepLeftS, sleepNow } from './sleepTimer';
import { nativeTime } from './usage';
import { LIVE_MAX_CHARS, trimLive, type LiveList } from './liveTrim';
export type { LiveList };

// ── Voice search (YouTube-style mic; also the TV remote's mic on Android TV) ──
type SR = { lang: string; interimResults: boolean; maxAlternatives: number; onresult: (e: any) => void; onerror: () => void; onend: () => void; start(): void; stop(): void };

export function voiceSupported(): boolean {
  if (isAndroid()) return true;
  // Samsung / LG TV browsers have the object but no speech engine behind it: the mic button would do nothing
  const p = platform();
  if (p === 'tizen' || p === 'webos') return false;
  return !!((window as any).SpeechRecognition || (window as any).webkitSpeechRecognition);
}

export const VOICE_LANGS = [
  { code: 'bn-BD', label: 'বাংলা' },
  { code: 'en-US', label: 'English' },
  { code: 'hi-IN', label: 'हिन्दी' },
] as const;
export type VoiceLang = (typeof VOICE_LANGS)[number]['code'];

export function voiceLang(): VoiceLang {
  const saved = localStorage.getItem('janala:voice') as VoiceLang | null;
  return saved ?? (settings.get().lang === 'en' ? 'en-US' : 'bn-BD');
}
export function setVoiceLang(l: VoiceLang) {
  localStorage.setItem('janala:voice', l);
}

/** Listen once in the chosen language (Bangla, English or Hindi); resolves with what was said. */
export async function listen(onPartial?: (s: string) => void, lang: VoiceLang = voiceLang()): Promise<string> {
  if (isAndroid()) {
    const perm = await SpeechRecognition.checkPermissions();
    if (perm.speechRecognition !== 'granted') await SpeechRecognition.requestPermissions();
    const r = await SpeechRecognition.start({ language: lang, maxResults: 3, popup: true, partialResults: false });
    return r.matches?.[0] ?? '';
  }
  const Ctor = (window as any).SpeechRecognition || (window as any).webkitSpeechRecognition;
  if (!Ctor) throw new Error('Voice not supported');
  return new Promise((resolve, reject) => {
    const rec: SR = new Ctor();
    rec.lang = lang;
    rec.interimResults = true;
    rec.maxAlternatives = 1;
    let final = '';
    rec.onresult = (e: any) => {
      const txt = Array.from(e.results as ArrayLike<any>).map((r: any) => r[0].transcript).join(' ');
      final = txt;
      onPartial?.(txt);
    };
    rec.onerror = () => reject(new Error('voice error'));
    rec.onend = () => resolve(final);
    rec.start();
  });
}

// ── External player (VLC / MX Player / the TV's own player) ─────────────────
interface ExternalPlayerPlugin {
  open(o: { url: string; title?: string }): Promise<void>;
}
const ExternalPlayer = registerPlugin<ExternalPlayerPlugin>('ExternalPlayer');

interface NativePlayerPlugin {
  play(o: { url: string; speed?: number; brightness?: 'system' | 'max'; key?: string; audioLangs?: string; audioBlock?: string; subLangs?: string; subBlock?: string; title?: string; startSec?: number; engine?: 'vlc' | 'exo' | 'mx' | 'vlcapp' | 'ask'; subs?: { url: string; label: string }[]; hasNext?: boolean; lang?: string; sleepMin?: number; sleepLeftS?: number }): Promise<{ position: number; duration: number; reason: string; sleepMin?: number; sleepLeftS?: number }>; // sleep…: 0.48
  /** live TV: the channel the page found for a "liveTune" event, played in the open player */
  liveOpen(o: { n: number; url: string; liveAlt: boolean }): Promise<void>; // url '' = no copy left (0.40)
  saveText(o: { name: string; text: string }): Promise<void>;
  /** the start of a server's answer (0.41) */
  ask(o: { url: string; method: string; headers: Record<string, string>; timeoutMs: number; maxBytes: number }): Promise<HttpResponse>;
  lastSpot(): Promise<Partial<LastSpot>>; // 0.46
  addListener(event: 'liveFav', fn: (e: { key: string; on: boolean }) => void): Promise<{ remove(): Promise<void> }>; // 0.43
  addListener(event: 'liveTune', fn: (e: { key: string; n: number; why?: LiveFail; playedMs?: number }) => void): Promise<{ remove(): Promise<void> }>;
}
const NativePlayer = registerPlugin<NativePlayerPlugin>('NativePlayer');

let noAsk = false;
/** Android: reads only the start of the answer. null = the installed app is older than 0.41 */
export async function askStart(q: HttpRequest): Promise<HttpResponse | null> {
  if (noAsk) return null;
  try {
    return await NativePlayer.ask({ url: q.url, method: q.method ?? 'GET', headers: q.headers ?? {}, timeoutMs: q.timeoutMs ?? 15000, maxBytes: q.maxBytes ?? 4096 });
  } catch (e) {
    if ((e as { code?: string }).code !== 'UNIMPLEMENTED') throw e;
    noAsk = true;
    return null;
  }
}

interface LastSpot { key: string; title: string; more: boolean; pos: number; dur: number; at: number }
/** Android, from 0.46: where the video was that was open when the app was closed (swiped away, or closed by Android) */
export async function lastSpot(): Promise<LastSpot | null> {
  if (!isAndroid()) return null;
  try {
    const s = await NativePlayer.lastSpot();
    return s.key && s.pos && s.at ? (s as LastSpot) : null;
  } catch {
    return null; // an older app
  }
}

/** Android: play in Janala's built-in ExoPlayer (all codecs, audio & subtitle tracks). null = not available. */
export async function playNative(o: { url: string; force?: boolean; speed?: number; brightness?: 'system' | 'max'; key?: string; audioLangs?: string; audioBlock?: string; subLangs?: string; subBlock?: string; title?: string; startSec?: number; engine?: 'vlc' | 'exo' | 'mx' | 'vlcapp' | 'ask'; subs?: { url: string; label: string }[]; hasNext?: boolean; lang?: string; qualities?: string[]; qualityCur?: number; liveAlt?: boolean; live?: LiveList }) {
  if (!isAndroid() || (!o.force && settings.get().nativePlayer === false)) return null;
  const release = holdHealth(); // background checks wait until the player closes
  const closed = nativeTime();
  const timer = { sleepMin: sleepNow().minutes, sleepLeftS: sleepLeftS() };
  const giveBack = lendSleep();
  let back: Parameters<typeof giveBack>[0];
  try {
    const r = await NativePlayer.play({ ...o, ...timer });
    back = { minutes: r.sleepMin, leftS: r.sleepLeftS };
    if (r.reason === 'sleep') fellAsleep();
    return r;
  } catch (e) {
    // the chosen player app isn't installed → caller falls back to Janala's own player
    if ((e as { code?: string })?.code === 'missing') return { position: 0, duration: 0, reason: 'missing' };
    return null;
  } finally {
    release();
    closed();
    giveBack(back);
  }
}

/** The big player with a channel list. [tune] is asked for a channel's address each time the viewer picks another one there,
 *  and (with [failed], from app 0.40) when the copy that plays there fails; null = no copy left. [watchedMs]: how long the copy
 *  before it showed a picture (from 0.41). [onFav]: a heart was pressed in the list there (from 0.43). */
export async function playNativeLive(
  o: Parameters<typeof playNative>[0] & { live: LiveList },
  tune: (key: string, failed: { why: LiveFail; playedMs: number } | undefined, watchedMs: number) => Promise<{ url: string; liveAlt: boolean } | null>,
  onFav: (key: string, on: boolean) => void,
) {
  if (!isAndroid()) return null;
  const sub = await NativePlayer.addListener('liveTune', ({ key, n, why, playedMs }) => {
    void tune(key, why && { why, playedMs: playedMs ?? 0 }, playedMs ?? 0)
      .then((r) => NativePlayer.liveOpen({ n, ...(r ?? { url: '', liveAlt: false }) }))
      .catch(() => {});
  }).catch(() => null);
  const hearts = await NativePlayer.addListener('liveFav', (e) => onFav(e.key, e.on)).catch(() => null);
  try {
    // 0.38 keeps the list out of what Android saves; older apps closed when it was long
    const { nativeLevel } = await import('./updater');
    const level = await nativeLevel();
    // before 0.43 an empty Favourites had no words to explain itself
    const live = level >= 43 ? o.live : { ...o.live, tabs: o.live.tabs.filter((x) => x.at.length > 0) };
    return await playNative({ ...o, live: level >= 38 ? live : trimLive(live) });
  } finally {
    void sub?.remove();
    void hearts?.remove();
  }
}

/** Saves a small text file where the viewer chooses (Android) or in the browser's downloads. 'old' = this app version can't yet. */
export async function saveTextFile(name: string, text: string): Promise<'saved' | 'cancelled' | 'old' | 'failed'> {
  if (isAndroid()) {
    // the same limit as the channel list (liveTrim.ts): a long file closed apps before 0.38
    const { nativeLevel } = await import('./updater');
    if (text.length > LIVE_MAX_CHARS && (await nativeLevel()) < 38) return 'old';
    try {
      await NativePlayer.saveText({ name, text });
      return 'saved';
    } catch (e) {
      const code = (e as { code?: string })?.code;
      return code === 'cancel' ? 'cancelled' : code === 'UNIMPLEMENTED' ? 'old' : 'failed';
    }
  }
  const url = URL.createObjectURL(new Blob([text], { type: 'application/json' }));
  const a = document.createElement('a');
  a.href = url;
  a.download = name;
  document.body.appendChild(a);
  a.click();
  a.remove();
  window.setTimeout(() => URL.revokeObjectURL(url), 10_000);
  return 'saved';
}

export async function openExternal(url: string, title?: string): Promise<boolean> {
  if (isAndroid()) {
    try {
      await ExternalPlayer.open({ url, title });
      return true;
    } catch {
      /* plugin missing → fall through */
    }
  }
  try {
    await navigator.clipboard?.writeText(url);
  } catch {
    /* ignore */
  }
  window.open(url, '_blank');
  return false;
}

// ── Back button (Android hardware back, TV remotes) ─────────────────────────
/** Registers ONE back handler (Android back, TV remote RETURN/BACK, Esc). Returns an unsubscribe. */
// ── Full screen (Android: hide system bars + rotate) ─────────────────────────
interface ScreenPlugin {
  immersive(o: { on: boolean }): Promise<void>;
  orientation(o: { mode: 'landscape' | 'auto' }): Promise<void>;
}
const Screen = registerPlugin<ScreenPlugin>('Screen');

/** true full screen on Android (older APKs without the plugin: the page still fills the screen) */
export async function immersive(on: boolean, landscape = false) {
  if (!isAndroid()) return;
  try {
    await Screen.immersive({ on });
    await Screen.orientation({ mode: on && landscape ? 'landscape' : 'auto' });
  } catch {
    /* plugin missing (old APK) */
  }
}

const guards: (() => boolean)[] = [];
/**
 * A screen or popup can take the Back press first (e.g. leave full screen); return true = handled.
 * The newest one is asked first. Returns the function that takes it off again, in any order
 * (with one shared slot, closing two popups in the "wrong" order left Back dead).
 */
export function guardBack(fn: () => boolean): () => void {
  guards.push(fn);
  return () => {
    const i = guards.lastIndexOf(fn);
    if (i >= 0) guards.splice(i, 1);
  };
}
export const backTaken = () => guards.slice().reverse().some((g) => g());

export function onBack(handler: () => void): () => void {
  let last = 0;
  const fire = () => {
    // one press = one step back, even if the platform reports it twice
    const now = Date.now();
    if (now - last < 300) return;
    last = now;
    handler();
  };
  const sub = isAndroid() ? App.addListener('backButton', fire) : null;
  const onKey = (e: KeyboardEvent) => {
    const target = e.target as HTMLElement;
    const typing = target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA');
    // 10009 = Samsung Tizen RETURN, 461 = LG webOS BACK
    if (e.keyCode === 10009 || e.keyCode === 461 || e.key === 'GoBack' || e.key === 'BrowserBack' || (e.key === 'Escape' && !typing) || (e.key === 'Backspace' && !typing)) {
      e.preventDefault();
      fire();
    }
  };
  window.addEventListener('keydown', onKey);
  return () => {
    window.removeEventListener('keydown', onKey);
    sub?.then((h) => h.remove());
  };
}

export function exitApp() {
  if (isAndroid()) App.exitApp();
  else if ((window as any).tizen) {
    const app = (window as any).tizen.application?.getCurrentApplication?.();
    try {
      app.exit();
    } catch {
      try {
        app.hide(); // some Samsung models refuse exit() → at least send the app to the background
      } catch {
        /* nothing else to do */
      }
    }
  }
  else if ((window as any).webOS) (window as any).webOS.platformBack?.();
}

/** Open a web page outside the app (Android: system browser; PC/TV: new tab). */
export function openUrl(url: string) {
  // Android app: window.open does nothing inside the app's WebView. Going to an outside address
  // instead makes Capacitor hand the link to Android, which opens the browser (or Telegram, …).
  if (window.Capacitor?.isNativePlatform?.()) {
    location.href = url;
    return;
  }
  try {
    window.open(url, '_blank', 'noopener');
  } catch {
    location.href = url;
  }
}

/** Listen once and return every guess the recogniser made (Google gives a few; a channel name can be in any of them). */
export async function listenAll(onPartial?: (s: string) => void, lang: VoiceLang = voiceLang()): Promise<string[]> {
  if (isAndroid()) {
    const perm = await SpeechRecognition.checkPermissions();
    if (perm.speechRecognition !== 'granted') await SpeechRecognition.requestPermissions();
    const r = await SpeechRecognition.start({ language: lang, maxResults: 5, popup: true, partialResults: false });
    return (r.matches ?? []).filter(Boolean);
  }
  const Ctor = (window as any).SpeechRecognition || (window as any).webkitSpeechRecognition;
  if (!Ctor) throw new Error('Voice not supported');
  return new Promise((resolve, reject) => {
    const rec: SR = new Ctor();
    rec.lang = lang;
    rec.interimResults = true;
    rec.maxAlternatives = 5;
    let alts: string[] = [];
    rec.onresult = (e: any) => {
      const res = Array.from(e.results as ArrayLike<any>);
      const last = res[res.length - 1] as any;
      alts = Array.from({ length: last?.length ?? 0 }, (_, i) => String(last[i].transcript || '').trim()).filter(Boolean);
      onPartial?.(alts[0] ?? '');
    };
    rec.onerror = () => reject(new Error('voice error'));
    rec.onend = () => resolve(alts);
    rec.start();
  });
}

interface MatchNotifyPlugin {
  schedule(o: { id: string; title: string; body: string; atMs: number }): Promise<{ ok: boolean }>;
  cancel(o: { id: string }): Promise<{ ok: boolean }>;
}
const MatchNotify = registerPlugin<MatchNotifyPlugin>('MatchNotify');

export async function scheduleMatchNotify(id: string, title: string, body: string, atMs: number): Promise<boolean> {
  if (!isAndroid()) return false;
  try {
    const r = await MatchNotify.schedule({ id, title, body, atMs });
    return !!r?.ok;
  } catch {
    return false;
  }
}

export async function cancelMatchNotify(id: string): Promise<void> {
  if (!isAndroid()) return;
  try {
    await MatchNotify.cancel({ id });
  } catch {
    /* ignore */
  }
}

interface JanalaQrPlugin {
  scan(): Promise<{ value?: string; denied?: boolean }>;
}
const JanalaQr = registerPlugin<JanalaQrPlugin>('JanalaQr');

export async function scanQrNative(): Promise<{ value: string; denied?: boolean } | null> {
  if (!isAndroid()) return null;
  try {
    const r = await JanalaQr.scan();
    return { value: String(r?.value || ''), denied: !!r?.denied };
  } catch {
    return null;
  }
}
