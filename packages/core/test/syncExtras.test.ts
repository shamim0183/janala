import { describe, expect, it } from 'vitest';
import { applyLive, exportLive, exportSet, newestProg, planSet, SET_DEFAULTS, syncableLive, touchLive, touchSet } from '../../../apps/web/src/lib/syncExtras';

const NOW = 1_800_000_000_000;
const D = SET_DEFAULTS;

describe('synced settings', () => {
  it('before linking: a choice counts a little, an untouched default not at all', () => {
    const { meta, changed } = touchSet({ ...D, lang: 'bn' }, null, NOW, true);
    expect(changed).toBe(true);
    expect(exportSet(meta)).toEqual({ lang: { v: 'bn', u: 1 } });
  });
  it('linked before this version: the app language stays until somebody changes it', () => {
    const { meta } = touchSet(D, null, NOW, false);
    expect(planSet({ lang: { v: 'bn', u: 1 } }, D, meta, false)).toEqual({});
    expect(planSet({ lang: { v: 'bn', u: NOW } }, D, meta, false)).toEqual({ lang: { v: 'bn', u: NOW } });
  });
  it('a later change is newer, also with a clock that went back, and also back to the default', () => {
    const a = touchSet({ ...D, aud: ['eng'] }, null, NOW, true).meta;
    const b = touchSet({ ...D, aud: ['ben'] }, a, NOW, true).meta;
    expect(b.aud).toEqual({ v: ['ben'], u: NOW });
    expect(touchSet(D, b, 5, true).meta.aud).toEqual({ v: [], u: NOW + 1 });
    expect(touchSet({ ...D, aud: ['ben'] }, b, NOW + 9, true).changed).toBe(false);
  });
  it('layout and subtitle look: once on a new device, never over a choice, never later', () => {
    const meta = touchSet(D, null, NOW, true).meta;
    const remote = { hhide: { v: ['hindi'], u: NOW }, ssize: { v: 125, u: NOW } };
    expect(Object.keys(planSet(remote, D, meta, true))).toEqual(['hhide', 'ssize']);
    expect(planSet(remote, D, meta, false)).toEqual({});
    expect(Object.keys(planSet(remote, { ...D, hhide: ['anime'] }, meta, true))).toEqual(['ssize']);
  });
  it('ignores unknown keys and wrong kinds', () => {
    const meta = touchSet(D, null, NOW, true).meta;
    const bad = { lang: { v: 'xx', u: NOW }, aud: { v: 'eng', u: NOW }, ssize: { v: '9', u: NOW }, hubUrl: { v: 'http://x', u: NOW }, sub: null };
    expect(planSet(bad, D, meta, true)).toEqual({});
    expect(planSet(null, D, meta, true)).toEqual({});
  });
});

describe('synced Live TV favourites', () => {
  it('hearts from before linking join, but never undo a removal', () => {
    const { meta } = touchLive(['somoy', 'jamuna'], null, NOW);
    expect(exportLive(meta)).toEqual([{ k: 'somoy', u: 1000 }, { k: 'jamuna', u: 999 }]);
    const r = applyLive([{ k: 'jamuna', u: NOW, del: 1 }, { k: 'tsports', u: 1000 }], ['somoy', 'jamuna'], meta);
    expect(r?.favs).toEqual(['tsports', 'somoy']);
  });
  it('removing leaves a note for the other devices, adding again clears it', () => {
    const a = touchLive(['somoy'], null, NOW).meta;
    const b = touchLive([], a, NOW).meta;
    expect(b.somoy).toEqual({ u: NOW, del: 1 });
    expect(touchLive(['somoy'], b, NOW).meta.somoy).toEqual({ u: NOW + 1 });
  });
  it('our own push coming back changes nothing; ids of playlists stay here', () => {
    const favs = ['somoy', 'srv1|http://u:p@host/1'];
    const { meta } = touchLive(favs, null, NOW);
    expect(exportLive(meta)).toEqual([{ k: 'somoy', u: 1000 }]);
    expect(applyLive(exportLive(meta), favs, meta)).toBeNull();
    expect(applyLive([{ k: 'a2z', u: 5 }], favs, meta)?.favs).toEqual(['a2z', ...favs]);
    expect(syncableLive('সময়')).toBe(true);
  });
});

it('a long history keeps its newest entries and fits the server limit', () => {
  const prog = Object.fromEntries(Array.from({ length: 400 }, (_, i) => [`title-${i}|1x1`, { p: 1, d: 2, u: i + 1 }]));
  const out = newestProg(prog, 150, 5000);
  expect(JSON.stringify(out).length).toBeLessThanOrEqual(5000);
  expect(out['title-399|1x1']).toBeDefined();
  expect(Object.keys(newestProg(prog, 150, 99999))).toHaveLength(150);
});
