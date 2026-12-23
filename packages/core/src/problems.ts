/**
 * Automatic problem reports: the part that decides what is kept and what may be sent.
 * No titles, search text, links, addresses, IPs or passwords; the last steps are fixed code words.
 * Janala Next has the same rules in apps/flutter/lib/engine/problem_book.dart: change both.
 */
export type ProblemKind = 'crash' | 'error' | 'start' | 'blank' | 'freeze' | 'video-start' | 'video-stuck' | 'video-black' | 'button' | 'search' | 'load';

export interface Problem {
  kind: ProblemKind;
  /** the screen it happened on: home, title, play, live … */
  place: string;
  detail: string;
  stack: string;
  /** how often on this device since the last report */
  n: number;
  /** this device never reported this problem before */
  first: boolean;
  steps: string[];
  ver: string;
}

/** Takes out everything that could be a title, link, address or name. Only the first line is read: a parser's message goes on with a piece of the page. */
export function cleanProblemText(s: unknown, max = 200): string {
  return String(s ?? '')
    .trimStart()
    .split('\n')[0]
    .slice(0, 4000)
    .replace(/[a-z][a-z0-9+.-]*:\/\/[^\s)]+/gi, '[link]')
    .replace(/[\w.+-]+@[\w-]+\.[\w.-]+/g, '[mail]')
    .replace(/\b\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?\b/g, '[ip]')
    // quoted text can be a title; a name from the code ("reading 'length'") stays
    .replace(/(reading |property |method )?["'`“‘]([^"'`”’\n]{1,300})["'`”’]/g, (_m, pre: string | undefined, q: string) =>
      pre && /^[\w$]{1,40}$/.test(q) ? pre + q : (pre ?? '') + '[text]',
    )
    .replace(/\S*\.(?:mkv|mp4|avi|m3u8?|ts|srt|ass|vtt|jpe?g|png)\b\S*/gi, '[file]')
    .replace(/[^\x20-\x7e]+/g, '?') // titles in Bangla or any other script
    .replace(/\d{6,}/g, '#')
    .replace(/[<>]/g, '')
    .trim()
    .slice(0, max);
}

/** Only code positions stay: "t (index-abc.js:1:2345)". */
export function cleanStack(s: unknown): string {
  return String(s ?? '')
    .split('\n')
    .map((l) => l.trim().replace(/[a-z-]+:\/\/[^\s)]*\/([\w.-]+\.js)/gi, '$1'))
    .filter((l) => /^[\w$.<>#:() \-/[\]*+@,]{3,160}$/.test(l) && !/:\/\/|\d+\.\d+\.\d+\.\d+/.test(l) && /\.(js|java|kt|dart|so)\b|dart:|Native Method/.test(l))
    .slice(0, 12)
    .join('\n');
}

/** Noise that is no fault of the app: cancelled requests, no internet, browser extensions. */
export function isNoise(msg: string, stack = ''): boolean {
  return (
    !msg ||
    /ResizeObserver|AbortError|aborted|Script error|Failed to fetch$|Load failed|NetworkError|network error|NotAllowedError|play\(\) request|The operation was (aborted|canceled)|timed? ?out$/i.test(msg) ||
    /(chrome|moz|safari-web)-extension:/.test(stack)
  );
}

/** May reports go out today? Off when switched off; without a choice, off when statistics are off, and only from the day after this version first ran. */
export const problemsOn = (choice: boolean | undefined, stats: boolean | undefined, from: string, today: string) =>
  choice ?? (stats !== false && !!from && today > from);

interface Saved {
  q: Problem[];
  /** known problems: last day sent, and how often it came back since */
  seen: Record<string, { day: string; n: number }>;
  /** nothing is sent before this time (ms) */
  next: number;
  /** requests used today */
  day: string;
  used: number;
}
const EMPTY = (): Saved => ({ q: [], seen: {}, next: 0, day: '', used: 0 });
const MAX_QUEUE = 8;
const MAX_SEEN = 60;
const MAX_STEPS = 20;
export const PROBLEM_BATCH = 5;
/** at most this many requests a day from one device */
export const PROBLEM_REQUESTS = 2;

/** Everything a device remembers about its problems. The same problem is sent at most once a day, with a count. */
export class ProblemBook {
  private s: Saved;
  steps: string[] = [];
  constructor(
    private read: () => string | null,
    private write: (v: string) => void,
    private ver: string,
    private today: () => string,
    private now: () => number = Date.now,
  ) {
    this.s = EMPTY();
    try {
      const j = JSON.parse(read() || 'null') as Partial<Saved> | null;
      if (j && Array.isArray(j.q) && j.seen && typeof j.seen === 'object') this.s = { ...EMPTY(), ...j } as Saved;
    } catch {
      /* start clean */
    }
  }

  step(word: string) {
    const w = cleanProblemText(word, 50);
    const last = this.steps[this.steps.length - 1] ?? '';
    // "ok play" pressed five times is one step: "ok play x5"
    const m = /^(.*?)(?: x(\d+))?$/.exec(last);
    if (m && m[1] === w) this.steps[this.steps.length - 1] = `${w} x${Number(m[2] ?? 1) + 1}`;
    else this.steps.push(w);
    if (this.steps.length > MAX_STEPS) this.steps.shift();
  }

  add(p: { kind: ProblemKind; place: string; detail: string; stack?: string; steps?: string[]; ver?: string }) {
    const detail = cleanProblemText(p.detail);
    const place = p.place.replace(/[^\w-]/g, '').slice(0, 24) || 'app';
    const key = [p.kind, place, detail.replace(/\d+/g, '#')].join('|');
    const waiting = this.s.q.find((x) => [x.kind, x.place, x.detail.replace(/\d+/g, '#')].join('|') === key);
    const known = this.s.seen[key];
    if (waiting) waiting.n++;
    else if (known && known.day === this.today()) known.n++;
    else if (this.s.q.length < MAX_QUEUE) {
      this.s.q.push({ kind: p.kind, place, detail, stack: cleanStack(p.stack), n: 1 + (known?.n ?? 0), first: !known, steps: [...(p.steps ?? this.steps)].slice(-MAX_STEPS), ver: p.ver ?? this.ver });
    } else return;
    this.save();
  }

  /** what to send now (empty = nothing, or too early) */
  due(): Problem[] {
    if (!this.s.q.length || this.now() < this.s.next) return [];
    if (this.s.day === this.today() && this.s.used >= PROBLEM_REQUESTS) return [];
    return this.s.q.slice(0, PROBLEM_BATCH);
  }

  /** call before sending: a request that kills the app still counts */
  sending() {
    if (this.s.day !== this.today()) this.s.used = 0;
    this.s.day = this.today();
    this.s.used++;
    this.save();
  }

  /** the server took them; nothing more before `waitHours` */
  sent(items: Problem[], waitHours: number) {
    for (const p of items) this.s.seen[[p.kind, p.place, p.detail.replace(/\d+/g, '#')].join('|')] = { day: this.today(), n: 0 };
    this.s.q = this.s.q.filter((x) => !items.includes(x));
    const keys = Object.keys(this.s.seen);
    if (keys.length > MAX_SEEN) {
      keys.sort((a, b) => this.s.seen[a].day.localeCompare(this.s.seen[b].day));
      for (const k of keys.slice(0, keys.length - MAX_SEEN)) delete this.s.seen[k];
    }
    this.later(waitHours);
  }

  later(hours: number) {
    this.s.next = this.now() + Math.min(Math.max(hours, 1), 24 * 14) * 3600_000;
    this.save();
  }

  /** switched off: everything collected goes away */
  clear() {
    this.s = EMPTY();
    this.steps = [];
    this.save();
  }

  private save() {
    try {
      this.write(JSON.stringify(this.s));
    } catch {
      /* storage full */
    }
  }
}

/** "Pressed again and again and nothing happened": 4 presses on one thing within 4 seconds, with no reaction on screen. */
export class DeadPress {
  private at: number[] = [];
  private on: unknown = null;
  reacted = false;
  /** returns how many presses are in the current series */
  press(target: unknown, now: number): number {
    if (target !== this.on || (this.at.length && now - this.at[this.at.length - 1] > 1500)) {
      this.on = target;
      this.at = [];
      this.reacted = false;
    }
    this.at.push(now);
    return this.at.length;
  }
  dead(): boolean {
    return this.at.length >= 4 && !this.reacted;
  }
  reset() {
    this.at = [];
    this.on = null;
  }
}
