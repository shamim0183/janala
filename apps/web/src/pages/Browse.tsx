import { byCategory, freshness } from '@janala/core';
import { useEffect, useMemo, useState } from 'react';
import { useParams } from 'react-router-dom';
import { TitleCard } from '../components/TitleCard';
import { Chip, Zone } from '../components/ui';
import { useLang } from '../lib/i18n';
import { useStore } from '../lib/store';

const CATS: [string, string, string][] = [
  ['all', 'All', 'সব'],
  ['Bangla', 'Bangla', 'বাংলা'],
  ['Hindi', 'Hindi', 'হিন্দি'],
  ['English', 'English', 'ইংরেজি'],
  ['South Indian', 'South', 'সাউথ'],
  ['Dual Audio', 'Dual Audio', 'ডুয়াল অডিও'],
  ['Korean', 'Korean', 'কোরিয়ান'],
  ['Animation', 'Animation', 'অ্যানিমেশন'],
  ['Anime', 'Anime', 'অ্যানিমে'],
  ['Documentary', 'Documentary', 'ডকুমেন্টারি'],
  ['Foreign', 'World', 'বিশ্ব'],
];

const PAGE = 120;

export function Browse() {
  const lang = useLang();
  const { id = 'movies' } = useParams();
  const catalog = useStore((s) => s.catalog);
  const rows = useStore((s) => s.rows);
  const [cat, setCat] = useState('all');
  const [limit, setLimit] = useState(PAGE);
  const type = id === 'movies' ? 'movie' : id === 'series' ? 'series' : undefined;
  const row = rows.find((r) => r.id === id);
  // a filter chosen on "Movies" must not stick when you open "Series"
  useEffect(() => {
    setCat('all');
    setLimit(PAGE);
    window.scrollTo(0, 0);
  }, [id]);

  const list = useMemo(() => {
    if (type) return byCategory(catalog, cat, type);
    // "See all" for a home row: same filter, whole catalog
    if (!row) return [];
    const keys = new Set(row.items.map((x) => x.key));
    const sample = row.items[0];
    const cats = sample ? sample.categories.filter((c) => row.items.every((x) => x.categories.includes(c))) : [];
    const more = cats.length ? catalog.filter((x) => cats.every((c) => x.categories.includes(c)) && !keys.has(x.key)) : [];
    return [...row.items, ...more.sort((a, b) => freshness(b) - freshness(a))];
  }, [catalog, cat, type, row]);

  const heading = type ? (type === 'movie' ? (lang === 'bn' ? 'মুভি' : 'Movies') : lang === 'bn' ? 'সিরিজ' : 'TV & Web Series') : lang === 'bn' ? row?.titleBn : row?.title;

  return (
    <div className="px-4 pb-10 pt-6 md:px-12 md:pt-10">
      <h1 className="text-3xl font-black md:text-4xl">{heading}</h1>
      <p className="mt-1 text-sm text-white/50">{list.length.toLocaleString()} titles · newest first</p>
      {type && (
        <Zone className="no-scrollbar -mx-4 mt-5 flex gap-2 overflow-x-auto px-4 py-1 md:mx-0 md:px-0">
          {CATS.map(([k, en, bn]) => (
            <Chip key={k} active={cat === k} onPress={() => (setCat(k), setLimit(PAGE))}>
              {lang === 'bn' ? bn : en}
            </Chip>
          ))}
        </Zone>
      )}
      <Zone className="mt-6 grid grid-cols-[repeat(auto-fill,minmax(7.4rem,1fr))] gap-3 sm:grid-cols-[repeat(auto-fill,minmax(9.4rem,1fr))] md:gap-4">
        {list.slice(0, limit).map((tt, i) => (
          <TitleCard key={tt.key} title={tt} index={i} />
        ))}
      </Zone>
      {list.length > limit && (
        <div className="mt-8 flex justify-center">
          <Chip onPress={() => setLimit(limit + PAGE)}>{lang === 'bn' ? 'আরও দেখুন' : 'Load more'}</Chip>
        </div>
      )}
    </div>
  );
}
