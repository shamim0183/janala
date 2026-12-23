/**
 * Live TV: decides when a picture is "bad" — it never starts, stops for long, or stops again and again — so the
 * same channel from the next server can take over. Same numbers as Janala Next (lib/engine/live_switch.dart).
 * Times are ms, given by the caller.
 */
export const STALL = { startMs: 12_000, startMoreMs: 8_000, stopMs: 10_000, windowMs: 60_000, maxStops: 4 };

export class StallGuard {
  shown = false;
  private startMs = STALL.startMs;
  private since: number | null = null;
  private stops: number[] = [];

  /** more = another server has the same channel: the wait for a first picture is shorter */
  opened(now: number, more = false) {
    this.startMs = more ? STALL.startMoreMs : STALL.startMs;
    this.shown = false;
    this.since = now;
    this.stops = [];
  }
  /** the picture stands still */
  stopped(now: number) {
    if (this.since !== null) return;
    this.since = now;
    if (this.shown) this.stops.push(now);
  }
  /** the picture moves */
  moved() {
    this.shown = true;
    this.since = null;
  }
  /** paused / hidden: that time doesn't count */
  idle(now: number) {
    if (this.since !== null) this.since = now;
  }
  bad(now: number): boolean {
    if (this.since !== null && now - this.since >= (this.shown ? STALL.stopMs : this.startMs)) return true;
    this.stops = this.stops.filter((t) => now - t <= STALL.windowMs);
    return this.stops.length >= STALL.maxStops;
  }
}

/** why the copy in the open player failed: it stutters · it stands still or never came · it ended · it can't be opened */
export type LiveFail = 'slow' | 'stall' | 'ended' | 'vlc';

/**
 * Which copy of a channel the open full-screen player plays after one failed. A copy that did play gets a fresh link once
 * (its session may have run out), then the other servers' copies follow, each once and at most [max] openings in all, so a
 * channel that is off ends with a message instead of loading for ever. After five good minutes the count starts again.
 */
export class CopyTries {
  private opened = 1;
  private again = false;
  private used: Set<number>;
  constructor(private copies: number, public at = 0, private max = 4) {
    this.used = new Set([at]);
  }
  /** another copy is left: the player moves on sooner from this one */
  get more(): boolean {
    return this.opened < this.max && this.used.size < this.copies;
  }
  /** the copy to open now, null = none left */
  next(why: LiveFail, playedMs: number): number | null {
    if (playedMs >= 5 * 60_000) {
      this.opened = 1;
      this.again = false;
      this.used = new Set([this.at]);
    }
    if (this.opened >= this.max) return null;
    const fresh = !this.again && why !== 'slow' && (playedMs > 0 || (this.copies === 1 && why !== 'stall'));
    if (fresh) this.again = true;
    else {
      let i = 0;
      while (this.used.has(i)) i++;
      if (i >= this.copies) return null;
      this.used.add(i);
      this.at = i;
      this.again = false;
    }
    this.opened++;
    return this.at;
  }
}
