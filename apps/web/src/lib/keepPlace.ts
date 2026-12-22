/**
 * Back from a movie / series page lands where you were (#173): same tab, same scroll, same place in each row.
 * Kept in memory per history entry, so a page opened anew always starts at its top.
 */
import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { useLocation, useNavigationType } from 'react-router-dom';
import { isTV } from './platform';

/** `at`: the first row on screen and where it stood (rows above it may have another height next time) */
type Place = { y: number; at?: { id: string; top: number }; rows: Record<string, number>; state: Record<string, unknown> };
const places = new Map<string, Place>();
const placeOf = (key: string) => {
  let p = places.get(key);
  if (!p) {
    places.set(key, (p = { y: 0, rows: {}, state: {} }));
    if (places.size > 60) places.delete(places.keys().next().value as string); // the oldest page
  }
  return p;
};

/** the first page and links from outside the router all have the key 'default', so the page counts too */
const idOf = (l: { key: string; pathname: string }) => l.key + l.pathname;

/** useState that is still there when the viewer comes back to this page */
export function useKept<T>(name: string, initial: T) {
  const key = idOf(useLocation());
  const [v, set] = useState<T>(() => (places.get(key)?.state[name] as T | undefined) ?? initial);
  useEffect(() => {
    placeOf(key).state[name] = v;
  }, [key, name, v]);
  return [v, set] as const;
}

const rowsOf = () => Array.prototype.slice.call(document.querySelectorAll('[data-keep]')) as HTMLElement[];

/** once, in the app's frame. A row that scrolls sideways joins in with data-keep="its id". */
export function useKeepPlace() {
  const loc = useLocation();
  const how = useNavigationType();
  const key = useRef(idOf(loc));
  const path = useRef(loc.pathname);
  const restoring = useRef(false);

  useEffect(() => {
    try {
      window.history.scrollRestoration = 'manual'; // the browser tries before the page is drawn
    } catch {
      /* old TV browser */
    }
    const onScroll = (e: Event) => {
      if (restoring.current || isTV()) return;
      const p = placeOf(key.current);
      const el = e.target as HTMLElement | Document;
      if (el === document) {
        p.y = window.pageYOffset;
        const first = rowsOf().find((x) => x.getBoundingClientRect().bottom > 0);
        p.at = first && { id: first.dataset.keep as string, top: first.getBoundingClientRect().top };
      } else {
        const id = (el as HTMLElement).dataset?.keep;
        if (id) p.rows[id] = (el as HTMLElement).scrollLeft;
      }
    };
    document.addEventListener('scroll', onScroll, true);
    return () => document.removeEventListener('scroll', onScroll, true);
  }, []);

  useLayoutEffect(() => {
    const samePage = path.current === loc.pathname;
    const from = places.get(key.current);
    const id = idOf(loc);
    key.current = id;
    path.current = loc.pathname;
    if (samePage) {
      // a filter on the same page: a new history entry, the same place
      if (from && !places.has(id)) places.set(id, { ...from, rows: { ...from.rows }, state: { ...from.state } });
      return;
    }
    const p = how === 'POP' ? places.get(id) : undefined;
    if (!p) {
      window.scrollTo(0, 0); // (newer Chrome returns a promise here: never return it to React)
      return;
    }
    // a TV remote returns to the card itself, which brings the page along
    if (isTV()) return;
    // the page may still be loading: try until it is long enough, or the viewer starts scrolling
    restoring.current = true;
    const until = Date.now() + 2000;
    let raf = 0;
    const stop = () => {
      cancelAnimationFrame(raf);
      restoring.current = false;
      ['touchstart', 'wheel', 'keydown', 'mousedown'].forEach((n) => window.removeEventListener(n, stop, true));
    };
    let steady = 0;
    const step = () => {
      const left = { ...p.rows };
      for (const el of rowsOf()) {
        const x = left[el.dataset.keep as string];
        if (x === undefined) continue;
        delete left[el.dataset.keep as string];
        const box = el.closest('.row-section') as HTMLElement | null;
        // a row outside the screen isn't laid out (content-visibility), so it couldn't be scrolled
        if (box) box.style.setProperty('content-visibility', 'visible');
        el.style.scrollBehavior = 'auto';
        el.scrollLeft = x;
        el.style.scrollBehavior = '';
        if (box) box.style.removeProperty('content-visibility');
      }
      const at = p.at;
      const row = at && rowsOf().find((x) => x.dataset.keep === at.id);
      const off = at && row ? row.getBoundingClientRect().top - at.top : p.y - window.pageYOffset;
      if (Math.abs(off) > 2) {
        steady = 0;
        window.scrollTo(0, at && row ? window.pageYOffset + off : p.y);
      } else steady++;
      if (steady > 3 || Date.now() > until) raf = requestAnimationFrame(() => (raf = requestAnimationFrame(stop))); // our own scroll events come first
      else raf = requestAnimationFrame(step);
    };
    ['touchstart', 'wheel', 'keydown', 'mousedown'].forEach((n) => window.addEventListener(n, stop, true));
    step();
    return stop;
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [loc.key, loc.pathname, how]);
}
