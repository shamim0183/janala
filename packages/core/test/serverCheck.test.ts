import { describe, expect, it } from 'vitest';
import { checkServers, within } from '../../../apps/web/src/lib/serverCheck';

const wait = (ms: number) => new Promise<void>((ok) => setTimeout(ok, ms));
const never = () => new Promise<void>(() => {});

describe('the check of the built-in servers', () => {
  const urls = Array.from({ length: 300 }, (_, i) => `http://s${i}/`);
  const askAll = async (list: string[], onEach: (u: string, ok: boolean, ms: number) => void) => {
    for (const u of list) onEach(u, Number(/\d+/.exec(u)![0]) % 10 === 0, 5);
  };

  it('a server that never finishes does not stop the others, and the check still ends', async () => {
    const looked: string[] = [];
    let last = [0, 0];
    let beforeEnd = 0;
    await checkServers({
      urls,
      ask: askAll,
      inspectors: 3,
      inspectMs: 80,
      inspect: async (u) => {
        if (u === urls[100]) return never();
        await wait(1);
        looked.push(u);
        beforeEnd = last[0];
      },
      onDone: (done, upTo) => (last = [done, upTo]),
    });
    expect(looked.length).toBe(29);
    expect(beforeEnd).toBeGreaterThan(290); // everything else was ready while that one still hung
    expect(last).toEqual([300, 300]);
  });

  it('carries on only from where everything before is finished', async () => {
    const seen: [number, number][] = [];
    await checkServers({
      urls: urls.slice(0, 20),
      ask: askAll,
      inspectors: 2,
      inspectMs: 500,
      inspect: (u) => wait(u === urls[0] ? 30 : 1),
      onDone: (done, upTo) => seen.push([done, upTo]),
    });
    expect(seen.at(-2)).toEqual([19, 0]);
    expect(seen.at(-1)).toEqual([20, 20]);
  });

  it('an address reported twice counts once, a failing look does not stop anything', async () => {
    let n = 0;
    let looks = 0;
    await checkServers({
      urls: ['a', 'b'],
      ask: async (_, each) => (each('a', true, 1), each('a', true, 1), each('b', false, 1)),
      inspectors: 1,
      inspectMs: 100,
      inspect: async () => {
        looks++;
        throw new Error('not a media server');
      },
      onDone: (d) => (n = d),
    });
    expect([n, looks]).toEqual([2, 1]);
  });

  it('within gives up in time', async () => {
    await expect(within(never(), 10)).rejects.toThrow('Timeout');
    await expect(within(Promise.resolve(4), 10)).resolves.toBe(4);
  });
});
