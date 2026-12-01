/** Native extras: voice search, external player, Android back button. All optional. */
import { registerPlugin } from '@capacitor/core';
import { App } from '@capacitor/app';
import { SpeechRecognition } from '@capacitor-community/speech-recognition';
import { isAndroid } from './platform';
import { settings } from './settings';

// ── Voice search (YouTube-style mic; also the TV remote's mic on Android TV) ──
type SR = { lang: string; interimResults: boolean; maxAlternatives: number; onresult: (e: any) => void; onerror: () => void; onend: () => void; start(): void; stop(): void };

export function voiceSupported(): boolean {
  return isAndroid() || !!((window as any).SpeechRecognition || (window as any).webkitSpeechRecognition);
}

/** Listen once; resolves with what was said (Bangla first, English understood too). */
export async function listen(onPartial?: (s: string) => void): Promise<string> {
  const lang = settings.get().lang === 'en' ? 'en-US' : 'bn-BD';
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
export function onBack(handler: () => void) {
  if (isAndroid()) App.addListener('backButton', handler);
  window.addEventListener('keydown', (e) => {
    const target = e.target as HTMLElement;
    const typing = target && (target.tagName === 'INPUT' || target.tagName === 'TEXTAREA');
    // 10009 = Samsung Tizen RETURN, 461 = LG webOS BACK
    if (e.keyCode === 10009 || e.keyCode === 461 || e.key === 'GoBack' || e.key === 'BrowserBack' || (e.key === 'Escape' && !typing) || (e.key === 'Backspace' && !typing)) {
      e.preventDefault();
      handler();
    }
  });
}

export function exitApp() {
  if (isAndroid()) App.exitApp();
  else if ((window as any).tizen) (window as any).tizen.application.getCurrentApplication().exit();
  else if ((window as any).webOS) (window as any).webOS.platformBack?.();
}
