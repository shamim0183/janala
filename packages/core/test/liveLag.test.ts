import { describe, expect, it } from 'vitest';
import { isPlaylist, livetv, stableUrl } from '../src/connectors/live';
import { StallGuard } from '../src/stall';
import type { Channel, ServerEntry } from '../src/types';

const server = { id: 's', name: 's', url: 'http://p', kind: 'livetv' } as unknown as ServerEntry;
const ch = (i: number) => ({ id: String(i), serverId: 's', name: 'C' + i, url: 'old' }) as Channel;

describe('live TV lag', () => {
  it('background checks share one channel list; playing always asks for a fresh link', async () => {
    let lists = 0;
    const ctx = {
      http: async (r: { url: string }) => {
        lists++;
        return { status: 200, url: r.url, headers: {}, text: JSON.stringify(Array.from({ length: 50 }, (_, i) => ({ id: i, name: 'C' + i, url: `http://p/${i}.m3u8?session=${lists}` }))) };
      },
    };
    const urls = await Promise.all(Array.from({ length: 50 }, (_, i) => livetv.freshChannelUrl!(ctx, server, ch(i), 60_000)));
    expect(lists).toBe(1);
    expect(urls[7]).toBe('http://p/7.m3u8?session=1');
    expect(await livetv.freshChannelUrl!(ctx, server, ch(7))).toBe('http://p/7.m3u8?session=2');
  });

  it('a new session code is still the same channel; a channel number is not dropped', () => {
    expect(stableUrl('http://h/5/index.m3u8?session=abc')).toBe('http://h/5/index.m3u8');
    expect(stableUrl('http://h/play?id=5&Token=abc')).toBe('http://h/play?id=5');
    expect(stableUrl('http://h/play?id=5')).toBe('http://h/play?id=5');
  });

  it('StallGuard: slow start and rare short stops are fine; no start, a long stop or many stops are not', () => {
    const g = new StallGuard();
    g.opened(0);
    expect(g.bad(11_000)).toBe(false);
    expect(g.bad(12_000)).toBe(true);
    g.opened(0, true); // the same channel is on another server too
    expect(g.bad(7_000)).toBe(false);
    expect(g.bad(8_000)).toBe(true);
    g.opened(20_000);
    g.moved();
    for (const at of [50_000, 90_000, 130_000, 170_000]) {
      g.stopped(at);
      expect(g.bad(at + 2000)).toBe(false);
      g.moved();
    }
    g.stopped(300_000);
    expect(g.bad(309_000)).toBe(false);
    expect(g.bad(310_000)).toBe(true);
    g.moved();
    for (const at of [401_000, 410_000, 420_000, 430_000]) (g.stopped(at), g.moved());
    expect(g.bad(431_000)).toBe(true);
    g.opened(500_000);
    for (let t = 501_000; t < 560_000; t += 1000) g.idle(t);
    expect(g.bad(560_000)).toBe(false);
  });

  it('a channel works only when its playlist really lists video', () => {
    expect(isPlaylist('#EXTM3U\n#EXTINF:6,\na.ts')).toBe(true);
    expect(isPlaylist('\uFEFF#EXTM3U\n#EXT-X-STREAM-INF:BANDWIDTH=1\nlow.m3u8')).toBe(true);
    for (const bad of ['', '#EXTM3U\n#EXT-X-TARGETDURATION:6\n', '{"error":"offline"}', '<html>login</html>', 'Stream not found']) expect(isPlaylist(bad)).toBe(false);
  });
});
