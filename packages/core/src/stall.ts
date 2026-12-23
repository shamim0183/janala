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
