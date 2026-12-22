import { describe, expect, it } from 'vitest';
import { backupCounts, backupName, cleanBackup } from '../../../apps/web/src/lib/backup';

const NOW = 1_800_000_000_000;
const base = { app: 'janala', kind: 'backup', v: 1, at: NOW };

describe('backup file (#148)', () => {
  it('keeps history, lists, hearts and settings', () => {
    const b = cleanBackup(
      {
        ...base,
        prog: { 'movie:dune|2021': { p: 600, d: 7200, u: NOW - 5, l: '1080p' }, 'tv:dark|1x2': { p: 0, d: 3000, u: NOW - 9, w: 1 } },
        continue: [{ k: 'movie:dune', u: NOW - 5 }],
        later: [{ k: 'a', u: 1 }, { k: 'b', u: 2, del: 1 }],
        fav: [{ k: 'c', u: 3 }],
        ep: { 'tv:dark': { v: '1:2', u: NOW - 9 } },
        live: [{ k: 'tsports', u: 7 }],
        set: { lang: 'bn', aud: ['eng'], ssize: 120 },
        more: { speed: 1.5, hideCam: true },
      },
      NOW,
    )!;
    expect(b.prog['tv:dark|1x2']).toEqual({ p: 0, d: 3000, u: NOW - 9, w: 1 });
    expect(b.prog['movie:dune|2021'].l).toBe('1080p');
    expect(b.ep).toEqual({ 'tv:dark': { v: '1:2', u: NOW - 9 } });
    expect(b.set).toEqual({ lang: 'bn', aud: ['eng'], ssize: 120 });
    expect(b.more).toEqual({ speed: 1.5, hideCam: true });
    expect(backupCounts(b)).toEqual({ history: 2, lists: 2, live: 1 });
    // what is saved can be read back unchanged
    expect(cleanBackup(JSON.parse(JSON.stringify(b)), NOW)).toEqual(b);
  });
  it('refuses other files', () => {
    for (const x of [null, [], 'x', {}, { ...base, app: 'x' }, { ...base, v: 2 }, { ...base, kind: 'sync' }]) expect(cleanBackup(x, NOW)).toBeNull();
  });
  it('drops everything it does not know: keys, servers, supporter, theme, links', () => {
    const b = cleanBackup(
      {
        ...base,
        syncKey: 'secret', supporter: true, theme: { v: 'gold', u: NOW }, devs: [{ id: 'x' }], directoryUrl: 'https://evil.example',
        set: { lang: 'fr', directoryUrl: 'https://evil.example', servers: ['x'] },
        more: { speed: 9, hideCam: 'yes', playerEngine: 'mx' },
        prog: JSON.parse('{"__proto__":{"p":1,"d":2,"u":3},"file|x":{"p":1,"d":2,"u":3},"http://u:p@host/a":{"p":1,"d":2,"u":3},"ok":{"p":"1","d":-5,"u":1}}'),
        live: [{ k: 'http://x/y', u: 1 }, { k: 5 }, null],
        later: { length: 3 },
      },
      NOW,
    )!;
    expect(Object.keys(b).sort()).toEqual(['app', 'at', 'continue', 'ep', 'fav', 'kind', 'later', 'live', 'more', 'prog', 'set', 'v']);
    expect(b.set).toEqual({});
    expect(b.more).toEqual({});
    expect(b.prog).toEqual({ ok: { p: 0, d: 0, u: 1 } });
    expect(b.live).toEqual([]);
    expect(b.later).toEqual([]);
  });
  it('a time in the future can not win over later changes', () => {
    const b = cleanBackup({ ...base, prog: { a: { p: 1, d: 2, u: NOW * 2 } }, fav: [{ k: 'x', u: 1e300 }] }, NOW)!;
    expect(b.prog.a.u).toBe(NOW);
    expect(b.fav[0].u).toBe(NOW);
  });
  it('file name has the date', () => expect(backupName(new Date(2026, 11, 2).getTime())).toBe('janala-backup-2026-12-02.json'));
});
