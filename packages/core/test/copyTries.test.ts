import { describe, expect, it } from 'vitest';
import { CopyTries } from '../src/stall';

describe('CopyTries: the next copy inside the open live player', () => {
  it('many dead copies: each once, four openings in all, then it gives up', () => {
    const t = new CopyTries(20);
    expect(t.more).toBe(true);
    expect([t.next('vlc', 0), t.next('stall', 0), t.next('vlc', 0), t.next('vlc', 0)]).toEqual([1, 2, 3, null]);
    expect(t.more).toBe(false);
  });
  it('a copy that did play gets one fresh link, then the others follow', () => {
    const t = new CopyTries(2);
    expect([t.next('stall', 30_000), t.next('stall', 9_000), t.next('stall', 0)]).toEqual([0, 1, null]);
  });
  it('a channel with one copy: a fresh link after an error, none after a silent start', () => {
    expect(new CopyTries(1).next('stall', 0)).toBe(null);
    const t = new CopyTries(1);
    expect([t.next('vlc', 0), t.next('vlc', 0)]).toEqual([0, null]);
  });
  it('a stuttering copy moves to another server, never to itself', () => {
    expect(new CopyTries(2).next('slow', 60_000)).toBe(1);
    expect(new CopyTries(1).next('slow', 60_000)).toBe(null);
  });
  it('starting from a later copy also tries the first; five good minutes start the count again', () => {
    const t = new CopyTries(2, 1);
    expect(t.next('vlc', 0)).toBe(0);
    expect(t.next('vlc', 0)).toBe(null);
    expect(t.next('ended', 6 * 60_000)).toBe(0);
    expect(t.next('vlc', 0)).toBe(1);
  });
  it('a channel that plays a little and dies each time does not go on for ever', () => {
    const t = new CopyTries(3);
    let n = 0;
    while (t.next('stall', 20_000) !== null) n++;
    expect(n).toBe(3);
  });
});
