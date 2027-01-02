/**
 * Off-main-thread catalog search using a self-contained Blob Web Worker.
 * Safe on Samsung Tizen (.wgt file://), LG webOS, Android TV, and desktop browsers;
 * automatically falls back to synchronous @janala/core search if Workers are unavailable.
 */
import { banglaToLatin, search, type Title } from '@janala/core';

interface SlimDoc {
  k: string;
  t: string;
  tn: string;
  y: string;
  yn: number;
  a: number;
  sc: number;
  g: string;
  tp: string;
}

const WORKER_CODE = `
let docs = [];
self.onmessage = function(e) {
  const msg = e.data;
  if (msg.type === 'index') {
    docs = msg.docs || [];
    return;
  }
  if (msg.type === 'search') {
    const id = msg.id;
    const raw = (msg.q || '').trim().toLowerCase();
    const norm = (msg.qNorm || '').trim().toLowerCase();
    const limit = msg.limit || 40;
    if (!raw && !norm) {
      self.postMessage({ id, keys: [] });
      return;
    }
    const ym = raw.match(/\\b(19|20)\\d{2}\\b/);
    const qYear = ym ? ym[0] : '';
    let qRaw = qYear ? raw.replace(qYear, '').replace(/\\s+/g, ' ').trim() : raw;
    let qNorm = qYear ? norm.replace(qYear, '').replace(/\\s+/g, ' ').trim() : norm;
    // "Signal season 2" / "Signal S02" -> match "Signal" and prefer series (#220)
    const seasonRe = /\\b(?:season\\s*\\d{1,2}|s0?\\d{1,2})\\b/g;
    const wantSeries = seasonRe.test(qRaw) || seasonRe.test(qNorm);
    if (wantSeries) {
      const sr = qRaw.replace(seasonRe, '').replace(/\\s+/g, ' ').trim();
      const sn = qNorm.replace(seasonRe, '').replace(/\\s+/g, ' ').trim();
      if (sr) qRaw = sr;
      if (sn) qNorm = sn;
    }
    const trail = !wantSeries ? /^(.+?)\\s+(\\d{1,2})$/.exec(qNorm || qRaw) : null;
    const baseQ = trail && trail[1].length >= 2 ? trail[1].trim() : '';
    const tokens = (qNorm || qRaw).split(/\\s+/).filter(Boolean);
    const scored = [];
    for (let i = 0; i < docs.length; i++) {
      const d = docs[i];
      let score = 0;
      if (!qRaw && qYear) {
        if (d.y === qYear) score = 260;
      } else {
        if (d.t === qRaw || (qNorm && d.tn === qNorm)) score = 1000;
        else if (d.t.startsWith(qRaw) || (qNorm && d.tn.startsWith(qNorm))) score = 600;
        else if (d.t.includes(qRaw) || (qNorm && d.tn.includes(qNorm))) score = 350;
        else if (d.g && (d.g.includes(qRaw) || (qNorm && d.g.includes(qNorm)))) score = 200;
        else if (tokens.length > 1) {
          let all = true;
          for (let j = 0; j < tokens.length; j++) {
            const tk = tokens[j];
            if (!d.t.includes(tk) && !d.tn.includes(tk) && !d.g.includes(tk) && d.y !== tk) {
              all = false;
              break;
            }
          }
          if (all) score = 240;
        }
        // "signal 2" matching series "Signal" when "Signal 2" isn't a separate title (#220)
        if (baseQ && d.tp === 'series') {
          let bs = 0;
          if (d.t === baseQ || d.tn === baseQ) bs = 900;
          else if (d.t.startsWith(baseQ) || d.tn.startsWith(baseQ)) bs = 540;
          if (bs > score) score = bs;
        }
        if (score > 0 && wantSeries && d.tp === 'series') score += 80;
        if (score > 0 && qYear && d.y === qYear) score += 150;
      }
      if (score > 0) scored.push([score, d.yn, d.a, d.sc, d.k]);
    }
    scored.sort(function(a, b) {
      return b[0] - a[0] || b[1] - a[1] || b[2] - a[2] || b[3] - a[3];
    });
    const keys = [];
    const max = Math.min(limit, scored.length);
    for (let i = 0; i < max; i++) keys.push(scored[i][4]);
    self.postMessage({ id, keys });
  }
};
`;

/** fewer worker hits than this → also run the typo-tolerant search */
const FUZZY_BELOW = 8;

let worker: Worker | null = null;
let workerDisabled = false;
let indexedCatalog: Title[] | null = null;
let catalogMap = new Map<string, Title>();
let reqId = 0;
const pending = new Map<number, (keys: string[]) => void>();

function ensureWorker(): Worker | null {
  if (workerDisabled || typeof Worker === 'undefined' || typeof Blob === 'undefined' || typeof URL === 'undefined') {
    return null;
  }
  if (worker) return worker;
  try {
    const blob = new Blob([WORKER_CODE], { type: 'application/javascript' });
    const url = URL.createObjectURL(blob);
    worker = new Worker(url);
    worker.onmessage = (e: MessageEvent<{ id: number; keys: string[] }>) => {
      const cb = pending.get(e.data.id);
      if (cb) {
        pending.delete(e.data.id);
        cb(e.data.keys || []);
      }
    };
    worker.onerror = () => {
      workerDisabled = true;
      worker?.terminate();
      worker = null;
      pending.clear();
    };
    return worker;
  } catch {
    workerDisabled = true;
    return null;
  }
}

function syncIndex(catalog: Title[], w: Worker) {
  if (indexedCatalog === catalog) return;
  indexedCatalog = catalog;
  catalogMap = new Map<string, Title>();
  const docs: SlimDoc[] = new Array(catalog.length);
  for (let i = 0; i < catalog.length; i++) {
    const it = catalog[i];
    catalogMap.set(it.key, it);
    const tLow = it.title.toLowerCase();
    const tn = banglaToLatin(it.title).toLowerCase();
    docs[i] = {
      k: it.key,
      t: tLow,
      tn,
      y: it.year ? String(it.year) : '',
      yn: it.year ?? 0,
      a: it.addedAt ?? 0,
      sc: it.sources.length,
      g: it.tags.join(' ').toLowerCase(),
      tp: it.type,
    };
  }
  w.postMessage({ type: 'index', docs });
}

/** Searches the catalog on a background Web Worker when available, falling back cleanly if blocked. */
export function searchCatalogAsync(catalog: Title[], query: string, limit: number): Promise<Title[]> {
  const clean = query.trim();
  if (!clean) return Promise.resolve([]);
  // Small catalogs are already instant synchronously (<2ms)
  if (catalog.length < 2000) return Promise.resolve(search(catalog, clean, limit));
  const w = ensureWorker();
  if (!w) return Promise.resolve(search(catalog, clean, limit));
  syncIndex(catalog, w);
  const id = ++reqId;
  const qNorm = banglaToLatin(clean).toLowerCase();
  return new Promise<Title[]>((resolve) => {
    const timeout = window.setTimeout(() => {
      if (pending.delete(id)) resolve(search(catalog, clean, limit));
    }, 1500);
    pending.set(id, (keys) => {
      clearTimeout(timeout);
      const out: Title[] = [];
      for (const k of keys) {
        const it = catalogMap.get(k);
        if (it) out.push(it);
      }
      // the worker only finds exact spellings. Few hits usually means a typo ("avngers"), a Bangla name
      // or a TMDB name that differs from the file name: add the forgiving core search (same as Janala Next)
      if (out.length < FUZZY_BELOW) {
        const seen = new Set(out.map((x) => x.key));
        for (const it of search(catalog, clean, limit)) {
          if (out.length >= limit) break;
          if (!seen.has(it.key)) out.push(it);
        }
      }
      resolve(out);
    });
    w.postMessage({ type: 'search', id, q: clean, qNorm, limit });
  });
}
