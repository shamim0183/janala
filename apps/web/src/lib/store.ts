import { create } from 'zustand';
import type { Channel, Row, ServerEntry, Title } from '@janala/core';

export interface Progress {
  pos: number;
  dur: number;
  at: number;
  label?: string;
}

interface State {
  ready: boolean;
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
