/**
 * My List: Watch later and Favourites (kept on this device). On TVs it's in the side menu, so the
 * lists are one press away; on phones they are rows on Home.
 */
import type { Title } from '@janala/core';
import { Bookmark, Heart } from 'lucide-react';
import { useMemo, useState } from 'react';
import { TitleCard } from '../components/TitleCard';
import { Chip, Zone } from '../components/ui';
import { useLang } from '../lib/i18n';
import { useList, type ListName } from '../lib/mylist';
import { useStore } from '../lib/store';

export function MyList() {
  const bn = useLang() === 'bn';
  const [which, setWhich] = useState<ListName>('later');
  const keys = useList(which);
  const catalog = useStore((s) => s.catalog);
  const items = useMemo(() => {
    const byKey = new Map(catalog.map((x) => [x.key, x]));
    return keys.map((k) => byKey.get(k)).filter((x): x is Title => !!x);
  }, [keys, catalog]);
  const later = useList('later').length;
  const fav = useList('fav').length;
  return (
    <div className="px-4 pb-10 pt-6 md:px-12 md:pt-10">
      <h1 className="text-3xl font-black md:text-4xl">{bn ? 'আমার তালিকা' : 'My List'}</h1>
      <p className="mt-1 text-sm text-white/50">{bn ? 'এই ডিভাইসে সেভ করা' : 'Saved on this device'}</p>
      <Zone className="no-scrollbar mt-5 flex overflow-x-auto py-1">
        <Chip active={which === 'later'} onPress={() => setWhich('later')} onFocused={() => setWhich('later')} className="mr-2">
          {bn ? `পরে দেখব (${later})` : `Watch later (${later})`}
        </Chip>
        <Chip active={which === 'fav'} onPress={() => setWhich('fav')} onFocused={() => setWhich('fav')} className="mr-2">
          {bn ? `পছন্দের (${fav})` : `Favourites (${fav})`}
        </Chip>
      </Zone>
      {items.length ? (
        <Zone className="mt-6 grid grid-cols-[repeat(auto-fill,minmax(7.4rem,1fr))] gap-3 sm:grid-cols-[repeat(auto-fill,minmax(9.4rem,1fr))] md:gap-4">
          {items.map((tt, i) => (
            <TitleCard key={tt.key} title={tt} index={i} focusKey={'L:' + tt.key} />
          ))}
        </Zone>
      ) : (
        <div className="mt-16 flex flex-col items-center text-center text-white/60">
          {which === 'later' ? <Bookmark className="mb-4 h-12 w-12 opacity-50" /> : <Heart className="mb-4 h-12 w-12 opacity-50" />}
          <p className="max-w-md text-lg">
            {bn
              ? `এখনো কিছু নেই। মুভি বা সিরিজের পেজে "${which === 'later' ? 'Watch later' : 'Favourite'}" চাপলে এখানে চলে আসবে।`
              : `Nothing here yet. Press "${which === 'later' ? 'Watch later' : 'Favourite'}" on a movie or series page to add it.`}
          </p>
        </div>
      )}
    </div>
  );
}
