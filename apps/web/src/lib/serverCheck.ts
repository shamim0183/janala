/** The check of the ~1000 built-in servers: which answer, and is there something to watch on them? */

/** [p], but never later than [ms]: an answer that never ends must not hold up everything behind it */
export function within<T>(p: Promise<T>, ms: number): Promise<T> {
  return new Promise((ok, fail) => {
    const timer = setTimeout(() => fail(new Error('Timeout')), ms);
    p.then(ok, fail).finally(() => clearTimeout(timer));
  });
}

/**
 * Asks every address with [ask] and looks inside the ones that answer with [inspect], both at the same time: a slow
 * server takes one of the [inspectors], the others go on. [onDone] after each finished address: how many are finished,
 * and up to where all of them are (a check cut short carries on from there).
 */
export async function checkServers(o: {
  urls: string[];
  ask: (urls: string[], onEach: (url: string, ok: boolean, ms: number) => void) => Promise<void>;
  inspect: (url: string, ms: number) => Promise<void>;
  inspectors: number;
  /** longest time for one server */
  inspectMs: number;
  onDone: (done: number, upTo: number) => void;
}): Promise<void> {
  const at = new Map(o.urls.map((u, i) => [u, i]));
  const ready = new Array<boolean>(o.urls.length).fill(false);
  let done = 0;
  let upTo = 0;
  const finished = (url: string) => {
    const i = at.get(url);
    if (i === undefined || ready[i]) return; // a hub that gave up half-way: the same address asked again
    ready[i] = true;
    done++;
    while (ready[upTo]) upTo++;
    o.onDone(done, upTo);
  };
  const waiting: { url: string; ms: number }[] = [];
  const seen = new Set<string>();
  const busy = new Set<Promise<void>>();
  const next = () => {
    while (busy.size < o.inspectors && waiting.length) {
      const h = waiting.shift()!;
      const job: Promise<void> = within(o.inspect(h.url, h.ms), o.inspectMs)
        .catch(() => {}) // answers, but not a media server we understand
        .then(() => {
          busy.delete(job);
          finished(h.url);
          next();
        });
      busy.add(job);
    }
  };
  await o.ask(o.urls, (url, ok, ms) => {
    if (seen.has(url)) return;
    seen.add(url);
    if (!ok) return finished(url);
    waiting.push({ url, ms });
    next();
  });
  while (busy.size) await Promise.race(busy);
}
