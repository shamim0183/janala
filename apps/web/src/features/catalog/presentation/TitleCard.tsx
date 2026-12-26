import type { Title } from '@janala/core';
import { X } from 'lucide-react';
import { memo, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { t } from '../../../lib/i18n';
import { isOldEngine, isTV } from '../../../lib/platform';
import { isWatched, useStore, watchedRatio } from '../../../lib/store';
import { F } from '../../../components/ui';

const LITE = isOldEngine();
/** TVs: the focused card keeps its size (a brand-red ring shows where the remote is). A zoomed card
 *  overlapped its neighbours, and the remote measured the bigger card and jumped over the next one. */
const TV = isTV();

const GRADS = ['from-rose-600 to-orange-500', 'from-violet-600 to-fuchsia-500', 'from-emerald-600 to-teal-500', 'from-sky-600 to-indigo-500', 'from-amber-500 to-red-600'];

/** Poster with a fallback chain: TMDB → server poster → folder guesses → pretty generated card. */
export function Poster({ title, className = '' }: { title: Title; className?: string }) {
  // each https picture gets a plain-http twin right after it: old TVs that can't check a newer
  // https certificate still show the cover
  const list = ([title.meta?.poster, title.poster, ...title.posterCandidates].filter(Boolean) as string[])
    .map((u) => (LITE && u.includes('image.tmdb.org/t/p/') ? u.replace(/\/t\/p\/(w342|w500|w780|original)\//, '/t/p/w185/') : u))
    .flatMap((u) => (u.startsWith('https:') ? [u, 'http:' + u.slice(6)] : [u]));
  const [i, setI] = useState(0);
  const [loaded, setLoaded] = useState(false);
  const src = list[i];
  if (!src)
    return (
      // text pinned to the bottom with absolute positioning (not flex), so the old-TV aspect-ratio
      // fallback in postcss.config.js can't push it around
      <div className={`relative bg-gradient-to-br ${GRADS[title.title.length % GRADS.length]} ${className}`}>
        <div className="absolute inset-x-0 bottom-0 p-3">
          <div className="line-clamp-3 text-base font-bold leading-tight drop-shadow">{title.title}</div>
          {title.year && <div className="text-xs text-white/80">{title.year}</div>}
        </div>
      </div>
    );
  return (
    <div className={`poster-wrap overflow-hidden ${loaded ? 'is-loaded' : ''} ${className}`}>
      <img
        key={src}
        src={src}
        alt={title.title}
        loading="lazy"
        decoding="async"
        onLoad={() => setLoaded(true)}
        onError={() => {
          setLoaded(false);
          setI(i + 1);
        }}
        className={`poster-img h-full w-full object-cover ${loaded ? 'is-loaded' : ''}`}
      />
    </div>
  );
}

const BN_DIGITS = '০১২৩৪৫৬৭৮৯';
/** "2017" → "২০১৭" in Bangla mode */
const digits = (v: number | string) => (t('myList') === 'আমার তালিকা' ? String(v).replace(/\d/g, (d) => BN_DIGITS[+d]) : String(v));

/** CAM only when every copy is a cam rip; otherwise the best copy: 4K / FHD / HD / SD */
export function qualityLabel(title: Title): { text: string; cam: boolean } | null {
  if (title.sources.length && title.sources.every((s) => s.tags?.includes('CAM'))) return { text: 'CAM', cam: true };
  const q = title.quality;
  if (!q) return null;
  return { text: q === '2160p' ? '4K' : q === '1080p' ? 'FHD' : q === '720p' ? 'HD' : 'SD', cam: false };
}

function QualityBadge({ title }: { title: Title }) {
  const l = qualityLabel(title);
  if (!l) return null;
  return (
    <span className={`rounded-md px-1.5 py-0.5 text-[0.625rem] font-bold tracking-wide ${l.cam ? 'bg-red-600 text-white' : l.text === '4K' ? 'bg-amber-400 text-black' : 'bg-black/75 text-white'}`}>
      {l.text}
    </span>
  );
}

export const TitleCard = memo(function TitleCard({ title, wide = false, fill = false, index = 0, focusKey, onRemove, onFocused }: { title: Title; wide?: boolean; fill?: boolean; index?: number; focusKey?: string; onRemove?: () => void; onFocused?: () => void }) {
  const nav = useNavigate();
  const prog = useStore((s) => s.progressByTitle[title.key]);
  const isNew = title.addedAt && Date.now() - title.addedAt < 7 * 864e5;
  const year = title.year ?? title.meta?.year;
  const rating = title.meta?.rating && title.meta.rating > 0 ? title.meta.rating : null;
  return (
    <F
      focusKey={focusKey}
      onFocused={onFocused}
      onPress={() => {
        try {
          sessionStorage.setItem('janala:last-title', title.key);
        } catch {
          /* no storage */
        }
        nav('/title/' + encodeURIComponent(title.key));
      }}
      style={
        fill
          ? { contentVisibility: 'auto', containIntrinsicSize: '150px 225px', ...(LITE || index >= 12 ? {} : { animationDelay: `${index * 25}ms` }) }
          : LITE || index >= 12
            ? undefined
            : { animationDelay: `${index * 25}ms` }
      }
      className={`group relative shrink-0 ${!LITE && index < 12 ? 'animate-cardIn' : ''} overflow-hidden rounded-xl bg-ink-800 shadow-card transition-[transform,box-shadow] duration-300 ease-out ${
        // in a grid the card fills its cell (no gaps beside it); in a row it has its own width
        fill ? 'w-full' : wide ? 'w-[16.25rem] md:w-[18.75rem]' : 'w-[7.4rem] sm:w-[8.75rem] md:w-[10rem] lg:w-[11rem]'
      } ${TV ? 'jl-tvcard [&.is-focused]:z-10' : '[&.is-focused]:z-10 [@media(hover:hover)]:[&.is-focused]:scale-[1.1] [@media(hover:hover)]:[&.is-focused]:shadow-focus [@media(hover:hover)]:hover:scale-[1.04]'}`}
    >
      <Poster title={title} className={`w-full ${wide ? 'aspect-video' : 'aspect-[2/3]'}`} />
      <div className="pointer-events-none absolute inset-x-0 top-0 flex justify-between p-1.5">
        {isNew ? <span className="rounded-md bg-brand px-1.5 py-0.5 text-[0.625rem] font-bold tracking-wide">{t('newBadge')}</span> : <span />}
        {onRemove && !TV ? (
          <span
            role="button"
            tabIndex={-1}
            title={t('myList') === 'আমার তালিকা' ? 'আবার দেখুন থেকে সরান' : 'Remove from Continue watching'}
            aria-label={t('myList') === 'আমার তালিকা' ? 'আবার দেখুন থেকে সরান' : 'Remove from Continue watching'}
            onClick={(e) => {
              e.stopPropagation();
              e.preventDefault();
              onRemove();
            }}
            className="pointer-events-auto grid h-6 w-6 cursor-pointer place-items-center rounded-full bg-black/75 text-white/90 ring-1 ring-white/25 transition hover:bg-red-600 hover:text-white active:scale-90"
          >
            <X className="h-3.5 w-3.5" />
          </span>
        ) : (
          <QualityBadge title={title} />
        )}
      </div>
      {/* always visible: release year in a frosted pill + IMDb rating (same as Janala Next); the hover/focus
          panel below shows the name instead */}
      {(year || rating) && (
        <div className="pointer-events-none absolute inset-x-0 bottom-0 flex items-center bg-gradient-to-t from-black/90 via-black/60 to-transparent px-1.5 pb-1.5 pt-5 transition group-hover:opacity-0 group-[.is-focused]:opacity-0">
          {year ? (
            <span className="rounded-md border border-white/30 bg-white/15 px-1.5 text-[0.6875rem] font-extrabold leading-[1.15rem] tracking-wide">{digits(year)}</span>
          ) : null}
          {rating ? (
            <span className="ml-auto text-[0.6875rem] font-bold leading-[1.15rem]">
              <span className="text-[#F5C518]">★</span> {digits(rating.toFixed(1))}
            </span>
          ) : null}
        </div>
      )}
      <div className="pointer-events-none absolute inset-x-0 bottom-0 bg-gradient-to-t from-black/90 via-black/40 to-transparent p-2 pt-8 text-left opacity-0 transition group-hover:opacity-100 group-[.is-focused]:opacity-100">
        <div className="line-clamp-2 text-sm font-semibold leading-tight">{title.title}</div>
        <div className="mt-0.5 text-[0.6875rem] text-white/70">
          {[title.year, title.meta?.rating ? '★ ' + title.meta.rating : null, title.sources.length > 1 ? `${title.sources.length} servers` : null].filter(Boolean).join(' · ')}
        </div>
      </div>
      {prog && (
        <div className="absolute inset-x-0 bottom-0 h-1 bg-white/20">
          <div className="h-full bg-brand" style={{ width: `${prog.more && isWatched(prog) ? 0 : watchedRatio(prog) * 100}%` }} />
        </div>
      )}
    </F>
  );
});
