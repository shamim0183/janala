import type { Channel } from '@janala/core';
import { ChevronRight, Heart } from 'lucide-react';
import { useEffect, useRef, useState, type ReactNode } from 'react';

const ROW = 60;
/** nobody touches the list for this long: it goes away by itself (#173) */
const IDLE_MS = 5000;

/** Full-screen Live TV: a see-through channel list at the right edge, folded away until asked for (#173). */
export function LiveSideList(p: {
  tabs: { id: string; label: string; list: Channel[] }[];
  tab: number;
  onTab: (i: number) => void;
  cur: string;
  keyOf: (c: Channel) => string;
  logo: (c: Channel) => ReactNode;
  onPick: (c: Channel) => void;
  onClose: () => void;
  isFav: (c: Channel) => boolean;
  onFav: (c: Channel) => void;
  bn: boolean;
}) {
  const tab = p.tabs[p.tab] ? p.tab : 0;
  const list = p.tabs[tab]?.list ?? [];
  const box = useRef<HTMLDivElement>(null);
  const root = useRef<HTMLDivElement>(null);
  const close = useRef(p.onClose);
  close.current = p.onClose;
  useEffect(() => {
    const el = root.current;
    if (!el) return;
    let t = 0;
    const wake = () => {
      clearTimeout(t);
      t = window.setTimeout(() => close.current(), IDLE_MS);
    };
    const on = ['pointermove', 'pointerdown', 'touchmove', 'wheel', 'keydown'];
    wake();
    on.forEach((e) => el.addEventListener(e, wake, { passive: true }));
    return () => {
      clearTimeout(t);
      on.forEach((e) => el.removeEventListener(e, wake));
    };
  }, []);
  // thousands of channels: only the rows in view are drawn
  const [top, setTop] = useState(0);
  const [height, setHeight] = useState(800);
  useEffect(() => {
    const el = box.current;
    if (!el) return;
    setHeight(el.clientHeight);
    const i = list.findIndex((c) => p.keyOf(c) === p.cur);
    el.scrollTop = Math.max(0, i * ROW - el.clientHeight / 2 + ROW / 2); // opens on the channel that plays
    setTop(el.scrollTop);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tab]);
  const from = Math.max(0, Math.floor(top / ROW) - 4);
  const shown = list.slice(from, from + Math.ceil(height / ROW) + 8);
  return (
    <div
      ref={root}
      className="absolute inset-y-0 right-0 z-10 flex w-[min(20rem,70vw)] flex-col bg-black/70 text-left backdrop-blur-md"
      style={{ paddingRight: 'env(safe-area-inset-right)' }}
      onClick={(e) => e.stopPropagation()}
      onDoubleClick={(e) => e.stopPropagation()}
    >
      <div className="flex items-center border-b border-white/10 p-2">
        <div className="no-scrollbar flex min-w-0 flex-1 overflow-x-auto">
          {p.tabs.map((x, i) => (
            <button
              key={x.id + i}
              type="button"
              onClick={() => p.onTab(i)}
              className={`mr-1.5 shrink-0 rounded-full px-3 py-1.5 text-xs font-bold ${i === tab ? 'bg-white text-black' : 'bg-white/10 text-white/80 hover:bg-white/20'}`}
            >
              {x.label}
            </button>
          ))}
        </div>
        <button type="button" aria-label={p.bn ? 'তালিকা বন্ধ করুন' : 'Close the list'} onClick={p.onClose} className="ml-1 grid h-10 w-10 shrink-0 place-items-center rounded-full hover:bg-white/15">
          <ChevronRight className="h-6 w-6" />
        </button>
      </div>
      <div ref={box} onScroll={(e) => setTop(e.currentTarget.scrollTop)} className="min-h-0 flex-1 overflow-y-auto overscroll-contain">
        {!list.length && (
          <p className="p-6 text-center text-sm text-white/75">{p.bn ? 'এখনো কোনো পছন্দের চ্যানেল নেই। অন্য তালিকায় চ্যানেলের পাশের ♥ চাপুন।' : 'No favourite channels yet. Press the ♥ beside a channel in another list.'}</p>
        )}
        <div className="relative" style={{ height: list.length * ROW }}>
          {shown.map((c, i) => {
            const on = p.keyOf(c) === p.cur;
            const fav = p.isFav(c);
            const label = fav ? (p.bn ? 'পছন্দ থেকে সরান' : 'Remove from Favourites') : p.bn ? 'পছন্দে যোগ করুন' : 'Add to Favourites';
            return (
              <div key={p.keyOf(c)} className={`absolute inset-x-0 flex items-center pr-1 ${on ? 'bg-brand/80' : 'hover:bg-white/10'}`} style={{ top: (from + i) * ROW, height: ROW }}>
                <button
                  type="button"
                  aria-current={on}
                  onClick={() => !on && p.onPick(c)}
                  className="flex h-full min-w-0 flex-1 items-center pl-3 text-left"
                >
                  <span className="flex h-10 w-16 shrink-0 items-center justify-center overflow-hidden rounded-lg bg-white">{p.logo(c)}</span>
                  <span className="ml-3 min-w-0 flex-1 truncate text-sm font-semibold text-white">{c.name}</span>
                </button>
                <button type="button" aria-label={label} title={label} aria-pressed={fav} onClick={() => p.onFav(c)} className="grid h-11 w-11 shrink-0 place-items-center rounded-full hover:bg-white/15">
                  <Heart className={`h-5 w-5 ${fav ? (on ? 'fill-white text-white' : 'fill-rose-500 text-rose-500') : 'text-white/60'}`} />
                </button>
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
}
