/**
 * My List: Watch later and Favourites (kept on this device). On TVs it's in the side menu, so the
 * lists are one press away; on phones they are rows on Home.
 */
import type { Title } from '@janala/core';
import { Bookmark, Heart, X } from 'lucide-react';
import { useEffect, useMemo } from 'react';
import { TitleCard } from './TitleCard';
import { Chip, Zone } from '../../../components/ui';
import { useKept } from '../../../lib/keepPlace';
import { useLang } from '../../../lib/i18n';
import { toggleList, useList, type ListName } from '../../../lib/mylist';
import { getSyncKey, pullSync } from '../../../lib/sync';
import { useStore } from '../../../lib/store';

function labelFromKey(key: string): { title: string; meta: string } {
  const parts = key.split(':');
  const kind = parts[0] === 'series' ? 'Series' : 'Movie';
  const slug = (parts[1] || key).replace(/[-_]+/g, ' ').trim();
  const title = slug ? slug.charAt(0).toUpperCase() + slug.slice(1) : key;
  const year = parts[2] || '';
  return { title, meta: year ? `${kind} · ${year}` : kind };
}

export function MyList() {
  const bn = useLang() === 'bn';
  const [which, setWhich] = useKept<ListName>('list', 'later');
  const keys = useList(which);
  const catalog = useStore((s) => s.catalog);

  useEffect(() => {
    if (getSyncKey()) pullSync();
  }, []);

  const { items, unmatched } = useMemo(() => {
    const byKey = new Map(catalog.map((x) => [x.key, x]));
    const found: Title[] = [];
    const missing: string[] = [];
    for (const k of keys) {
      const tt = byKey.get(k);
      if (tt) found.push(tt);
      else missing.push(k);
    }
    return { items: found, unmatched: missing };
  }, [keys, catalog]);

  const later = useList('later').length;
  const fav = useList('fav').length;
  return (
    <div className="px-4 pb-10 pt-6 md:px-12 md:pt-10">
      <h1 className="text-3xl font-black md:text-4xl">{bn ? 'আমার তালিকা' : 'My List'}</h1>
      <p className="mt-1 text-sm text-white/50">{bn ? 'এই ডিভাইস ও লিংক করা ডিভাইসে সেভ করা' : 'Saved across your linked devices'}</p>
      <Zone className="no-scrollbar mt-5 flex overflow-x-auto py-1">
        <Chip active={which === 'later'} onPress={() => setWhich('later')} onFocused={() => setWhich('later')} className="mr-2">
          {bn ? `পরে দেখব (${later})` : `Watch later (${later})`}
        </Chip>
        <Chip active={which === 'fav'} onPress={() => setWhich('fav')} onFocused={() => setWhich('fav')} className="mr-2">
          {bn ? `পছন্দের (${fav})` : `Favourites (${fav})`}
        </Chip>
      </Zone>
      {items.length ? (
        <Zone className="mt-6 grid grid-cols-3 gap-2.5 sm:grid-cols-[repeat(auto-fill,minmax(9.4rem,1fr))] sm:gap-3 md:gap-4">
          {items.map((tt, i) => (
            <TitleCard key={tt.key} title={tt} index={i} focusKey={'L:' + tt.key} fill />
          ))}
        </Zone>
      ) : null}
      {unmatched.length ? (
        <div className="mt-6 space-y-2.5">
          <p className="text-xs font-bold uppercase tracking-wider text-amber-400">
            {bn ? 'অন্য ডিভাইস থেকে সিংক করা (এই নেটওয়ার্কের সার্ভারে খোঁজা হচ্ছে)' : 'Synced from another device (matching on your current BDIX servers)'}
          </p>
          <div className="grid gap-2.5 sm:grid-cols-2 lg:grid-cols-3">
            {unmatched.map((k) => {
              const info = labelFromKey(k);
              return (
                <div key={k} className="flex items-center justify-between gap-3 rounded-2xl bg-ink-900 px-4 py-3 ring-1 ring-white/10">
                  <div className="min-w-0">
                    <p className="truncate font-bold text-white">{info.title}</p>
                    <p className="text-xs text-white/50">{info.meta}</p>
                  </div>
                  <button
                    type="button"
                    aria-label="Remove"
                    onClick={() => toggleList(which, k)}
                    className="rounded-full bg-white/10 p-1.5 text-white/70 hover:bg-white/20 hover:text-white"
                  >
                    <X className="h-4 w-4" />
                  </button>
                </div>
              );
            })}
          </div>
        </div>
      ) : null}
      {!items.length && !unmatched.length ? (
        <div className="mt-16 flex flex-col items-center text-center text-white/60">
          {which === 'later' ? <Bookmark className="mb-4 h-12 w-12 opacity-50" /> : <Heart className="mb-4 h-12 w-12 opacity-50" />}
          <p className="max-w-md text-lg">
            {bn
              ? `এখনো কিছু নেই। মুভি বা সিরিজের পেজে "${which === 'later' ? 'Watch later' : 'Favourite'}" চাপলে এখানে চলে আসবে।`
              : `Nothing here yet. Press "${which === 'later' ? 'Watch later' : 'Favourite'}" on a movie or series page to add it.`}
          </p>
        </div>
      ) : null}
    </div>
  );
}
