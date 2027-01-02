/**
 * The search page: typing, voice, results for movies, series and people. The matching rules are in
 * packages/core/src/search.ts.
 * সার্চ বক্সের নিচের শব্দগুলো: QUICK_QUERIES।
 */
import { banglaToLatin, mergePeople } from '@janala/core';
import { searchCatalogAsync } from '../../../lib/searchWorker';
import { findPeople, NO_PEOPLE, type PeopleHit } from '../../../lib/people';
import { navigateByDirection, setFocus } from '@noriginmedia/norigin-spatial-navigation';
import { Mic, Radio, Search as SearchIcon, X } from 'lucide-react';
import { useEffect, useMemo, useRef, useState } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import { TitleCard } from './TitleCard';
import { Chip, F, FocusWrap, Zone } from '../../../components/ui';
import { t, useLang } from '../../../lib/i18n';
import { useKept } from '../../../lib/keepPlace';
import { listen, setVoiceLang, voiceLang, voiceSupported, VOICE_LANGS, type VoiceLang } from '../../../lib/native';
import { isOldEngine, isTV } from '../../../lib/platform';
import { problem } from '../../../lib/problems';
import { toast, useStore } from '../../../lib/store';

const LITE = isOldEngine();
const SEARCH_POOL = LITE ? 80 : 200;
const PAGE_SIZE = LITE ? 40 : 60;
const QUICK_QUERIES = ['2026', '2025', 'Bangla', 'Hindi', 'South', 'Korean', 'Anime', 'Marvel'];
const SEARCH_SORTS: ['relevance' | 'new' | 'rating' | 'popular', string, string][] = [
  ['relevance', 'Relevance', 'সঠিক মিল'],
  ['new', 'Newest', 'নতুন আগে'],
  ['rating', 'IMDb ★', 'IMDb রেটিং'],
  ['popular', 'Popular', 'জনপ্রিয়'],
];
const SEARCH_CAT_LABELS: Record<string, [string, string]> = {
  Bangla: ['Bangla', 'বাংলা'],
  Hindi: ['Hindi', 'হিন্দি'],
  English: ['English', 'ইংরেজি'],
  'South Indian': ['South', 'সাউথ'],
  Korean: ['Korean', 'কোরিয়ান'],
  Anime: ['Anime', 'অ্যানিমে'],
  Animation: ['Animation', 'অ্যানিমেশন'],
  'Dual Audio': ['Dual Audio', 'ডুয়াল অডিও'],
  Documentary: ['Documentary', 'ডকুমেন্টারি'],
  Foreign: ['World', 'বিশ্ব'],
};
const chanKey = (name: string, serverId: string, id: string) => name.toLowerCase().replace(/[^a-z0-9ঀ-৿]/g, '') || `${serverId}|${id}`;

export function Search() {
  useLang();
  const nav = useNavigate();
  const loc = useLocation();
  const catalog = useStore((s) => s.catalog);
  const channels = useStore((s) => s.channels);
  const busy = useStore((s) => s.scan.active || !!s.discovery?.active || !!s.probing?.active);
  const urlQ = new URLSearchParams(loc.search).get('q');
  const [q, setQ] = useState(() => urlQ ?? sessionStorage.getItem('q') ?? '');
  const [debouncedQ, setDebouncedQ] = useState(q);
  const [listening, setListening] = useState(false);
  const [kind, setKind] = useKept<'all' | 'movie' | 'series' | 'person'>('kind', 'all');
  const [sort, setSort] = useKept<'relevance' | 'new' | 'rating' | 'popular'>('sort', 'relevance');
  const [region, setRegion] = useKept<string>('region', 'all');
  const [visibleLimit, setVisibleLimit] = useState(PAGE_SIZE);
  const [vlang, setVlang] = useState<VoiceLang>(voiceLang());
  const input = useRef<HTMLInputElement>(null);

  // clickable actor / director links arrive as /search?q=Name (#220)
  useEffect(() => {
    if (urlQ && urlQ !== q) {
      setQ(urlQ);
      setDebouncedQ(urlQ);
      setKind('all');
      setRegion('all');
      setVisibleLimit(PAGE_SIZE);
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [urlQ]);

  useEffect(() => {
    try {
      sessionStorage.setItem('q', q);
    } catch {
      /* no storage */
    }
    if (!q.trim()) {
      setDebouncedQ('');
      return;
    }
    const id = window.setTimeout(() => setDebouncedQ(q), LITE ? 150 : 60);
    return () => clearTimeout(id);
  }, [q]);

  const [found, setFound] = useState<typeof catalog>([]);
  // the query the shown results belong to: while it differs from the box, a search is still running,
  // so old results stay on screen and "not found" is never shown too early (same as Janala Next)
  const [doneQ, setDoneQ] = useState('');
  useEffect(() => {
    let alive = true;
    if (!debouncedQ.trim()) {
      setFound([]);
      setDoneQ('');
      return;
    }
    const slow = window.setTimeout(() => problem('search', 'no answer after 12 s'), 12_000);
    searchCatalogAsync(catalog, debouncedQ, SEARCH_POOL)
      .then((r) => {
        if (!alive) return;
        setFound(r);
        setDoneQ(debouncedQ);
      })
      .catch((e: unknown) => {
        problem('search', `failed: ${e instanceof Error ? e.message : ''}`, e instanceof Error ? e.stack : '');
        if (alive) setDoneQ(debouncedQ); // the box must not wait for ever
      })
      .finally(() => clearTimeout(slow));
    return () => {
      alive = false;
      clearTimeout(slow);
    };
  }, [catalog, debouncedQ]);
  // films of an actor / director with this name (#148): what the known details say at once, then the
  // online filmography once typing stops
  const [people, setPeople] = useState<PeopleHit>(NO_PEOPLE);
  const [peopleBusy, setPeopleBusy] = useState(false);
  const peopleFor = useRef('');
  useEffect(() => {
    // a new text starts clean; the same text again (the library grew) keeps what is on screen
    const fresh = peopleFor.current !== debouncedQ;
    peopleFor.current = debouncedQ;
    if (fresh) setPeople(NO_PEOPLE);
    if (!debouncedQ.trim()) return setPeopleBusy(false);
    let alive = true;
    if (fresh) setPeopleBusy(true);
    const id = window.setTimeout(() => {
      void findPeople(catalog, debouncedQ, (h) => alive && setPeople(h)).finally(() => alive && setPeopleBusy(false));
    }, 600);
    return () => {
      alive = false;
      clearTimeout(id);
    };
  }, [catalog, debouncedQ]);
  const results = useMemo(() => mergePeople(debouncedQ, found, people.titles), [debouncedQ, found, people]);
  const chans = useMemo(() => {
    const raw = debouncedQ.trim().toLowerCase();
    const n = banglaToLatin(debouncedQ).toLowerCase().replace(/[^a-z0-9]/g, '');
    if (n.length < 2 && raw.length < 2) return [];
    const seen = new Set<string>();
    return channels
      .filter((c) => {
        const cn = banglaToLatin(c.name).toLowerCase().replace(/[^a-z0-9]/g, '');
        const hit = (n.length >= 2 && cn.includes(n)) || c.name.toLowerCase().includes(raw);
        if (!hit) return false;
        const k = chanKey(c.name, c.serverId, c.id);
        if (seen.has(k)) return false;
        seen.add(k);
        return true;
      })
      .slice(0, 12);
  }, [channels, debouncedQ]);

  const mic = async () => {
    setListening(true);
    try {
      const said = await listen((partial) => setQ(partial), vlang);
      if (said) {
        setQ(said);
        setDebouncedQ(said);
      }
    } catch {
      // say so, instead of a button that seems to do nothing
      toast(t('voiceUnavailable'), 'err');
    } finally {
      setListening(false);
    }
  };
  const micRef = useRef(mic);
  micRef.current = mic;

  // TV remotes with a search / mic key
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      // keyCode 84 is also the letter T on a keyboard: only a TV remote's search key counts
      // (on a PC, typing "t" was turning the microphone on)
      if (e.key === 'BrowserSearch' || e.key === 'Search' || (isTV() && e.keyCode === 84 && e.key.toLowerCase() !== 't')) {
        e.preventDefault();
        if (voiceSupported()) micRef.current();
        else input.current?.focus();
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);

  // TV: open the keyboard straight away only when starting fresh (not when returning to existing results)
  useEffect(() => {
    if (!isTV() || q) return;
    // …but not while the remote is still moving down the side menu (pages open as it passes)
    const id = window.setTimeout(() => {
      if ((document.activeElement as HTMLElement | null)?.closest?.('nav')) return;
      try {
        setFocus('SEARCH_BOX');
      } catch {
        /* not drawn yet */
      }
    }, 300);
    return () => clearTimeout(id);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const jumpToResults = () => {
    setDebouncedQ(q);
    input.current?.blur();
    if (chans.length || results.length) {
      window.setTimeout(() => {
        try {
          setFocus('SEARCH_FIRST');
        } catch {
          /* ignore */
        }
      }, 40);
    }
  };

  const openChannel = (c: (typeof chans)[number]) => {
    try {
      localStorage.setItem('janala:live-cat', 'all');
      localStorage.setItem('janala:live-last', chanKey(c.name, c.serverId, c.id));
    } catch {
      /* no storage */
    }
    nav('/live');
  };

  const totalFound = results.length + chans.length;
  const pending = q.trim() !== '' && (q !== debouncedQ || doneQ !== debouncedQ || peopleBusy);
  const working = pending || busy;
  // All / Movies / Series chips (only when both kinds were found), same as Janala Next
  const nSeries = results.filter((x) => x.type === 'series').length;
  const nMovies = results.length - nSeries;
  const both = nMovies > 0 && nSeries > 0;
  const byPerson = people.titles.length > 0;
  const shownKind = kind === 'person' ? (byPerson ? kind : 'all') : both ? kind : 'all';
  const kindList = shownKind === 'person' ? people.titles : shownKind === 'all' ? results : results.filter((x) => (x.type === 'series') === (shownKind === 'series'));
  // Language / region filter chips derived only from categories present in these search results (#220)
  const regionCounts = useMemo(() => {
    const m = new Map<string, number>();
    for (const item of kindList) {
      for (const c of item.categories) {
        if (SEARCH_CAT_LABELS[c]) m.set(c, (m.get(c) ?? 0) + 1);
      }
    }
    return [...m.entries()].sort((a, b) => b[1] - a[1]);
  }, [kindList]);
  const activeRegion = region !== 'all' && regionCounts.some(([c]) => c === region) ? region : 'all';
  const shown = useMemo(() => {
    const base = activeRegion === 'all' ? kindList : kindList.filter((x) => x.categories.includes(activeRegion));
    if (sort === 'relevance') return base;
    const copy = [...base];
    if (sort === 'new') copy.sort((a, b) => (b.year ?? 0) - (a.year ?? 0) || (b.addedAt ?? 0) - (a.addedAt ?? 0) || b.sources.length - a.sources.length);
    else if (sort === 'rating') copy.sort((a, b) => (b.meta?.rating ?? -1) - (a.meta?.rating ?? -1) || (b.year ?? 0) - (a.year ?? 0));
    else if (sort === 'popular') copy.sort((a, b) => (b.hits ?? 0) - (a.hits ?? 0) || b.sources.length - a.sources.length || (b.meta?.rating ?? -1) - (a.meta?.rating ?? -1));
    return copy;
  }, [kindList, activeRegion, sort]);
  const hasFilters = shownKind !== 'all' || activeRegion !== 'all' || sort !== 'relevance';
  useEffect(() => {
    setVisibleLimit(PAGE_SIZE);
  }, [debouncedQ, shownKind, activeRegion, sort]);
  const visibleShown = shown.slice(0, visibleLimit);
  const bnUi = t('myList') === 'আমার তালিকা';
  const L = (en: string, bn: string) => (bnUi ? bn : en);

  return (
    <div className="px-4 pb-10 pt-6 md:px-12 md:pt-10">
      {isTV() && !q && (
        <div className="mb-5 flex items-center gap-4 rounded-2xl bg-white/10 px-6 py-4 text-xl font-bold md:text-2xl">
          <Mic className="h-7 w-7 shrink-0 text-brand" />
          {t('tvVoiceHint')}
        </div>
      )}
      <Zone className="flex items-center gap-3">
        <FocusWrap focusKey="SEARCH_BOX" className="relative flex-1 rounded-2xl">
          <SearchIcon className="pointer-events-none absolute left-4 top-1/2 h-5 w-5 -translate-y-1/2 text-white/40" />
          <input
            ref={input}
            value={q}
            onChange={(e) => setQ(e.target.value)}
            onKeyDown={(e) => {
              // TV remote: ↑, ← at the start, → at the end leave the box (it never traps the remote)
              const el = e.currentTarget;
              const atStart = (el.selectionStart ?? 0) === 0 && (el.selectionEnd ?? 0) === 0;
              const atEnd = (el.selectionStart ?? 0) >= el.value.length;
              const out = e.key === 'ArrowUp' ? 'up' : e.key === 'ArrowLeft' && atStart ? 'left' : e.key === 'ArrowRight' && atEnd ? 'right' : e.key === 'ArrowDown' && !(q.trim() && (results.length || chans.length)) ? 'down' : null;
              if (isTV() && out) {
                e.preventDefault();
                el.blur();
                window.setTimeout(() => navigateByDirection(out, {}), 0);
                return;
              }
              if (e.key === 'Enter' || e.key === 'ArrowDown') {
                if (q.trim() && (results.length || chans.length)) {
                  e.preventDefault();
                  jumpToResults();
                } else if (e.key === 'Enter') {
                  setDebouncedQ(q);
                  input.current?.blur();
                }
              }
            }}
            placeholder={listening ? t('listening') : isTV() ? t('searchPhTv') : t('searchPh')}
            autoFocus={!isTV()}
            enterKeyHint="search"
            className="w-full rounded-2xl border border-white/10 bg-white/5 py-4 pl-12 pr-4 text-lg outline-none placeholder:text-white/35 focus:border-white/40 focus:bg-white/10 md:text-xl"
          />
        </FocusWrap>
        {q && (
          <F
            onPress={() => {
              setQ('');
              setDebouncedQ('');
              setKind('all');
              setRegion('all');
              setSort('relevance');
              setVisibleLimit(PAGE_SIZE);
              input.current?.focus();
            }}
            title={t('close')}
            className="grid h-14 w-14 shrink-0 place-items-center rounded-2xl bg-white/10 text-white/70 hover:bg-white/20 [&.is-focused]:bg-white [&.is-focused]:text-black"
          >
            <X className="h-5 w-5" />
          </F>
        )}
        {voiceSupported() && (
          <F
            onPress={mic}
            title={t('speak')}
            className={`grid h-14 w-14 shrink-0 place-items-center rounded-2xl ${listening ? 'animate-pulseRing bg-brand' : 'bg-white/10 hover:bg-white/20'} [&.is-focused]:bg-white [&.is-focused]:text-black`}
          >
            <Mic className="h-6 w-6" />
          </F>
        )}
      </Zone>

      {voiceSupported() && (
        <Zone className="mt-3 flex items-center gap-2 text-sm text-white/50">
          <Mic className="h-4 w-4" />
          {VOICE_LANGS.map((l) => (
            <F
              key={l.code}
              onPress={() => (setVlang(l.code), setVoiceLang(l.code))}
              className={`rounded-full px-3 py-1 max-md:px-4 max-md:py-2.5 ${vlang === l.code ? 'bg-white text-black' : 'bg-white/10 text-white/70 hover:bg-white/20'} [&.is-focused]:ring-2 [&.is-focused]:ring-white`}
            >
              {l.label}
            </F>
          ))}
        </Zone>
      )}

      {!q && (
        <Zone className="mt-5 flex flex-wrap gap-2">
          {QUICK_QUERIES.map((tag) => (
            <F
              key={tag}
              onPress={() => {
                setQ(tag);
                setDebouncedQ(tag);
              }}
              className="rounded-full bg-white/10 px-4 py-2 text-sm font-semibold text-white/80 max-md:py-[0.7rem] hover:bg-white/20 [&.is-focused]:bg-white [&.is-focused]:text-black"
            >
              {tag}
            </F>
          ))}
        </Zone>
      )}

      {debouncedQ.trim() && totalFound > 0 && (
        <div className="mt-4 space-y-2 text-xs font-medium text-white/50">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="flex flex-wrap items-center gap-2">
              <span>
                {activeRegion !== 'all' || shownKind !== 'all'
                  ? `${shown.length + chans.length} / ${totalFound} ${t('items')}`
                  : `${shown.length + chans.length} ${t('items')}`}
              </span>
              {(both || byPerson) &&
                (
                  [
                    ['all', L('All', 'সব'), results.length],
                    ['person', `👤 ${people.name}`, people.titles.length],
                    ['movie', L('Movies', 'মুভি'), nMovies],
                    ['series', L('Series', 'সিরিজ'), nSeries],
                  ] as const
                ).filter(([id]) => (id === 'person' ? byPerson : id === 'all' || both)).map(([id, label, c]) => (
                  <F
                    key={id}
                    onPress={() => setKind(id)}
                    className={`rounded-full px-3 py-1 text-xs font-semibold max-md:px-4 max-md:py-2 [&.is-focused]:ring-2 [&.is-focused]:ring-white ${shownKind === id ? 'bg-brand text-white' : 'bg-white/10 text-white/80 hover:bg-white/20'}`}
                  >
                    {label} {c}
                  </F>
                ))}
              {hasFilters && (
                <F
                  onPress={() => {
                    setKind('all');
                    setRegion('all');
                    setSort('relevance');
                  }}
                  className="rounded-full bg-white/10 px-3 py-1 text-xs font-semibold text-white/75 max-md:px-3.5 max-md:py-2 hover:bg-white/20 [&.is-focused]:ring-2 [&.is-focused]:ring-white"
                >
                  ↺ {L('Reset', 'রিসেট')}
                </F>
              )}
            </span>
            {busy && (
              <span className="flex items-center gap-1.5 text-emerald-400">
                <span className="ip-signal-dot h-2 w-2 rounded-full bg-emerald-400" />
                {t('checkingIps')}
              </span>
            )}
          </div>
          {results.length > 1 && (
            <Zone className="no-scrollbar -mx-4 flex items-center gap-1.5 overflow-x-auto px-4 py-0.5 md:mx-0 md:px-0">
              <span className="mr-1 shrink-0 text-[11px] text-white/40">{L('Sort:', 'সাজান:')}</span>
              {SEARCH_SORTS.map(([id, en, bn]) => (
                <F
                  key={id}
                  onPress={() => setSort(id)}
                  className={`shrink-0 rounded-full px-3 py-1 text-xs font-semibold max-md:px-3.5 max-md:py-2 [&.is-focused]:ring-2 [&.is-focused]:ring-white ${sort === id ? 'bg-white text-black' : 'bg-white/10 text-white/75 hover:bg-white/20'}`}
                >
                  {L(en, bn)}
                </F>
              ))}
              {regionCounts.length > 1 && (
                <>
                  <span className="mx-1 shrink-0 text-white/20">|</span>
                  <F
                    onPress={() => setRegion('all')}
                    className={`shrink-0 rounded-full px-3 py-1 text-xs font-semibold max-md:px-3.5 max-md:py-2 [&.is-focused]:ring-2 [&.is-focused]:ring-white ${activeRegion === 'all' ? 'bg-emerald-500 text-black' : 'bg-white/10 text-white/75 hover:bg-white/20'}`}
                  >
                    {L('All languages', 'সব ভাষা')}
                  </F>
                  {regionCounts.map(([cat, count]) => {
                    const [en, bn] = SEARCH_CAT_LABELS[cat] ?? [cat, cat];
                    return (
                      <F
                        key={cat}
                        onPress={() => setRegion(activeRegion === cat ? 'all' : cat)}
                        className={`shrink-0 rounded-full px-3 py-1 text-xs font-semibold max-md:px-3.5 max-md:py-2 [&.is-focused]:ring-2 [&.is-focused]:ring-white ${activeRegion === cat ? 'bg-emerald-500 text-black' : 'bg-white/10 text-white/75 hover:bg-white/20'}`}
                      >
                        {L(en, bn)} {count}
                      </F>
                    );
                  })}
                </>
              )}
            </Zone>
          )}
        </div>
      )}

      {chans.length > 0 && (
        <Zone className="no-scrollbar mt-4 flex gap-2 overflow-x-auto">
          {chans.map((c, idx) => (
            <F
              key={c.serverId + c.id}
              focusKey={idx === 0 ? 'SEARCH_FIRST' : undefined}
              onPress={() => openChannel(c)}
              className="flex shrink-0 items-center gap-2 rounded-full bg-white/10 py-1.5 pl-1.5 pr-4 [&.is-focused]:bg-white [&.is-focused]:text-black"
            >
              <span className="grid h-8 w-8 place-items-center overflow-hidden rounded-full bg-white">{c.logo ? <img src={c.logo} alt="" className="h-6 w-6 object-contain" /> : <Radio className="h-4 w-4 text-black" />}</span>
              <span className="text-sm font-semibold">{c.name}</span>
            </F>
          ))}
        </Zone>
      )}

      {debouncedQ.trim() && !totalFound && (
        <div className="mx-auto mt-16 max-w-md text-center text-white/50">
          {/* say why, instead of a bare "Nothing found" (same as Janala Next) */}
          <p className="text-base font-bold text-white">
            {working ? L(`Still looking for “${debouncedQ.trim()}”…`, `“${debouncedQ.trim()}” খোঁজা চলছে…`) : L(`“${debouncedQ.trim()}” isn’t on your servers yet`, `“${debouncedQ.trim()}” আপনার সার্ভারে এখনো নেই`)}
          </p>
          <p className="mt-2 text-sm leading-relaxed">
            {working
              ? L('Servers are still being checked. Results show up here by themselves.', 'সার্ভার যাচাই হচ্ছে। পাওয়া গেলে এখানেই চলে আসবে।')
              : L('Janala only shows what the servers on your internet have. Try the English name, a shorter word, the year, or an actor / director.', 'আপনার ইন্টারনেটের সার্ভারে যা আছে জানালা শুধু তা-ই দেখায়। ইংরেজি নাম, ছোট শব্দ, সাল বা অভিনেতা/পরিচালকের নাম দিয়ে চেষ্টা করুন।')}
          </p>
          {busy && (
            <p className="mt-3 inline-flex items-center gap-2 text-sm text-emerald-400">
              <span className="ip-signal-dot h-2 w-2 rounded-full bg-emerald-400" />
              {t('checkingIps')}
            </p>
          )}
        </div>
      )}
      <Zone className="mt-5 grid grid-cols-3 gap-2.5 sm:grid-cols-[repeat(auto-fill,minmax(9.4rem,1fr))] sm:gap-3 md:gap-4">
        {visibleShown.map((tt, i) => (
          <TitleCard key={tt.key} title={tt} index={i} focusKey={i === 0 && !chans.length ? 'SEARCH_FIRST' : undefined} fill />
        ))}
      </Zone>
      {shown.length > visibleLimit && (
        <div className="mt-8 flex justify-center">
          <Chip onPress={() => setVisibleLimit((n) => n + PAGE_SIZE)}>
            {L(`Show more (${visibleShown.length} / ${shown.length})`, `আরও দেখুন (${visibleShown.length} / ${shown.length})`)}
          </Chip>
        </div>
      )}
    </div>
  );
}
