import { describe, expect, it } from 'vitest';
import { LIVE_MAX_CHARS, trimLive, type LiveList } from '../../../apps/web/src/lib/liveTrim';

const make = (n: number, cur: number): LiveList => ({
  channels: Array.from({ length: n }, (_, i) => ({ key: `channel${i}`, name: `চ্যানেল Channel ${i} HD`, logo: `https://example.com/logos/some/long/path/channel-${i}.png` })),
  tabs: [
    { label: 'Sports', at: Array.from({ length: Math.floor(n / 2) }, (_, i) => i * 2) },
    { label: 'Favourites', at: [1, 3, 5, n - 1] },
    { label: 'All', at: Array.from({ length: n }, (_, i) => i) },
  ],
  cur: `channel${cur}`,
});

describe('the channel list given to the Android player', () => {
  it('a small list goes as it is', () => {
    const l = make(50, 4);
    expect(trimLive(l)).toBe(l);
  });
  it('thousands of channels stay well under what Android can save (1 MB)', () => {
    const l = make(8000, 4000);
    expect(JSON.stringify(l).length * 4).toBeGreaterThan(1024 * 1024); // this closed the app
    const t = trimLive(l);
    expect(JSON.stringify(t).length).toBeLessThanOrEqual(LIVE_MAX_CHARS);
    expect(JSON.stringify(t).length * 4).toBeLessThan(400 * 1024);
    expect(t.channels.length).toBeGreaterThan(500);
  });
  it('keeps the playing channel, its neighbours in the tab and every favourite', () => {
    const l = make(8000, 4000);
    const t = trimLive(l);
    const names = (i: number) => t.tabs[i].at.map((p) => t.channels[p].key);
    const at = names(0).indexOf('channel4000');
    expect(names(0).slice(at - 2, at + 3)).toEqual(['channel3996', 'channel3998', 'channel4000', 'channel4002', 'channel4004']);
    expect(names(1)).toEqual(['channel1', 'channel3', 'channel5', 'channel7999']);
    expect(names(2)).toContain('channel4001');
  });
  it('a playing channel that is in no tab does not break it', () => {
    const t = trimLive({ ...make(8000, 0), cur: 'gone' });
    expect(t.tabs[0].at[0]).toBe(0);
    for (const x of t.tabs) for (const p of x.at) expect(t.channels[p]).toBeTruthy();
  });
});
