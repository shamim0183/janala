/** Small synchronous settings store (localStorage, safe on every TV). */
import { cleanOrder } from '@janala/core';

export interface Settings {
  lang: 'bn' | 'en';
  shareServers: boolean;
  /** anonymous statistics (device model, app opens, minutes used) for totals-only reports; undefined = no choice made: on */
  shareStats?: boolean;
  /** automatic problem reports (lib/problems.ts); undefined = no choice made: on, unless statistics are off */
  shareProblems?: boolean;
  hubUrl: string;
  externalPlayer: boolean;
  onboarded: boolean;
  directoryUrl: string;
  introSound: boolean;
  /** Android: use the built-in ExoPlayer instead of the web player */
  nativePlayer: boolean;
  /** Android player engine: VLC plays almost everything; ExoPlayer is the lighter fallback */
  /** vlc / exo = Janala's own player; mx / vlcapp = that app; ask = Android's "Open with" every time */
  playerEngine: 'vlc' | 'exo' | 'mx' | 'vlcapp' | 'ask';
  /** Home rows kept on top, in this order (e.g. ['animation', 'anime']) */
  pinRows: string[];
  /** subtitles: 'auto' (Bangla, else English), 'off', or a language code */
  subLang: string;
  /** play trailers / clips behind the hero and title pages */
  bgTrailer: boolean;
  /** Smart TV library size cap per server: fast (800), more (2500), full (unlimited) */
  tvLimit: 'fast' | 'more' | 'full';
  /** play soft background theme music while browsing */
  bgMusic: boolean;
  /** background theme music volume level: low / med / high */
  bgMusicVol: 'low' | 'med' | 'high';
  /** PC app: 'app' = Janala's own player, or a player on this computer (vlc, potplayer, mpc-hc, …, custom) */
  pcPlayer: string;
  /** #16 audio language order (codes from core LANGS, e.g. ['eng', 'ben']); empty = Janala's default (Bangla, Hindi) */
  audioLangs: string[];
  /** #16 audio languages never chosen by themselves */
  audioBlock: string[];
  /** #16 subtitle language order; empty = the single `subLang` choice above, as before */
  subLangs: string[];
  /** #16 subtitle languages never switched on by themselves */
  subBlock: string[];
  /** #16 favourite servers (server ids): their files are offered and played first */
  favServers: string[];
  /** #148 every movie / episode starts at this speed (0.5 … 2) */
  defaultSpeed: number;
  /** #148 leave out copies filmed in a cinema (CAM) */
  hideCam: boolean;
}

export const SPEEDS = [0.5, 0.75, 1, 1.25, 1.5, 1.75, 2];

const DEFAULTS: Settings = {
  lang: 'en',
  shareServers: true,
  hubUrl: '',
  externalPlayer: false,
  onboarded: false,
  introSound: true,
  nativePlayer: true,
  playerEngine: 'vlc',
  pinRows: [],
  subLang: 'auto',
  bgTrailer: true,
  tvLimit: 'fast',
  bgMusic: true,
  bgMusicVol: 'med',
  pcPlayer: 'app',
  audioLangs: [],
  audioBlock: [],
  subLangs: [],
  subBlock: [],
  favServers: [],
  defaultSpeed: 1,
  hideCam: false,
  directoryUrl: (import.meta.env.VITE_DIRECTORY_URL as string) || 'https://janala-directory.janala-bd.workers.dev',
};

let cache: Settings | null = null;
const listeners = new Set<() => void>();

function load(): Settings {
  try {
    const saved = JSON.parse(localStorage.getItem('janala:settings') || '{}') as Partial<Settings>;
    // the old placeholder address never existed — move everyone to the live directory
    if (saved.directoryUrl === 'https://janala-directory.workers.dev') delete saved.directoryUrl;
    // the old "external player" switch is now the "Ask every time" player choice
    if (saved.externalPlayer) Object.assign(saved, { externalPlayer: false, nativePlayer: true, playerEngine: 'ask' });
    // one Janala player now (the Janala Next look, on VLC with ExoPlayer as a backup): the old
    // "ExoPlayer" choice and the "Janala player" switch are gone
    if (saved.playerEngine === 'exo') saved.playerEngine = 'vlc';
    saved.nativePlayer = true;
    // language lists (#16): only known codes, no repeats, a blocked language is never also wanted
    const ab = cleanOrder(saved.audioBlock);
    const sb = cleanOrder(saved.subBlock);
    Object.assign(saved, { audioBlock: ab, subBlock: sb, audioLangs: cleanOrder(saved.audioLangs, ab), subLangs: cleanOrder(saved.subLangs, sb) });
    if (!Array.isArray(saved.favServers)) saved.favServers = [];
    if (SPEEDS.indexOf(saved.defaultSpeed as number) < 0) saved.defaultSpeed = 1;
    return { ...DEFAULTS, ...saved };
  } catch {
    return { ...DEFAULTS };
  }
}

export const settings = {
  get(): Settings {
    return (cache ??= load());
  },
  set(patch: Partial<Settings>) {
    cache = { ...settings.get(), ...patch };
    try {
      localStorage.setItem('janala:settings', JSON.stringify(cache));
    } catch {
      /* private mode */
    }
    listeners.forEach((l) => l());
  },
  subscribe(l: () => void) {
    listeners.add(l);
    return () => listeners.delete(l);
  },
};

/** 1 when this server is one of the viewer's favourites (#16), else 0 (handy in sort comparisons) */
export function isFavServer(id?: string): number {
  return id && settings.get().favServers.indexOf(id) >= 0 ? 1 : 0;
}

/** star / un-star a server (#16) */
export function toggleFavServer(id: string): void {
  const f = settings.get().favServers;
  settings.set({ favServers: f.indexOf(id) >= 0 ? f.filter((x) => x !== id) : [...f, id] });
}
