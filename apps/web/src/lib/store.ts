import { create } from 'zustand';
import type { Channel, Row, ServerEntry, Title } from '@janala/core';

export interface Progress {
  pos: number;
  dur: number;
  at: number;
  label?: string;
  /** another episode comes after this one: a watched one keeps its series in "Continue watching" */
  more?: boolean;
}

/** 0..1 — how much of a video was watched (0 while its length is unknown) */
export const watchedRatio = (p?: Progress): number => (p && p.dur > 0 ? Math.min(1, Math.max(0, p.pos / p.dur)) : 0);
/** watched: 92 % or the last 3 minutes (the credits), even after skipping through it (#127) */
export const isWatched = (p?: Progress): boolean => !!p && p.dur > 0 && p.pos > 0 && (watchedRatio(p) >= 0.92 || p.dur - p.pos <= 180);
/** where to start playing: from the beginning again once it was watched to the end */
export const resumeAt = (p?: Progress): number => (p && !isWatched(p) ? p.pos : 0);

interface State {
  ready: boolean;
  /** the first look for servers since the app opened is still running: too early to say "nothing found" */
  starting: boolean;
  servers: ServerEntry[];
  catalog: Title[];
  rows: Row[];
  channels: Channel[];
  scan: { active: boolean; server?: string; items: number; quiet?: boolean };
  /** a scan run just finished (shows the "scan complete" card) */
  scanDone?: { at: number; servers: number; titles: number };
  probing?: { active: boolean; done: number; total: number };
  isp?: string;
  /** shown when user switches to a new ISP whose previous servers do not answer */
  ispChangePrompt?: { isp: string; asn: number };
  /** 2-letter country code when connecting from outside Bangladesh (shows one-time notice) */
  outsideBdCountry?: string;
  discovery?: { active: boolean; done: number; total: number; found: number };
  nativeUpdate?: { url: string; kind: 'android' | 'pc'; to?: string };
  uiUpdateReady?: boolean;
  /** Settings → 'Check for updates' was pressed: an update card hidden with 'Later' shows again */
  updateAsked?: number;
  progress: Record<string, Progress>;
  /** O(1) lookup by title key (avoids scanning Object.entries in every TitleCard) */
  progressByTitle: Record<string, Progress>;
  toast?: { text: string; kind?: 'ok' | 'err'; id: number };
}

export function indexProgress(progress: Record<string, Progress>): Record<string, Progress> {
  const byTitle: Record<string, Progress> = {};
  for (const [k, v] of Object.entries(progress)) {
    const tk = k.split('|')[0];
    if (!byTitle[tk] || v.at > byTitle[tk].at) byTitle[tk] = v;
  }
  return byTitle;
}

export const useStore = create<State>(() => ({
  ready: false,
  starting: true,
  servers: [],
  catalog: [],
  rows: [],
  channels: [],
  scan: { active: false, items: 0 },
  progress: {},
  progressByTitle: {},
}));

export function toast(text: string, kind: 'ok' | 'err' = 'ok') {
  const id = Date.now();
  useStore.setState({ toast: { text, kind, id } });
  setTimeout(() => {
    if (useStore.getState().toast?.id === id) useStore.setState({ toast: undefined });
  }, Math.min(9000, Math.max(4000, 2500 + text.length * 60))); // long enough to read: ~6–7 s for a two-line message
}
