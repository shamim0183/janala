/**
 * What a Live TV category button shows (same look as Janala Next): a small picture, the name, and the number of
 * channels in a round badge on the corner, like the unread count in Messenger. The button itself needs `relative`.
 */
import { Baby, Clapperboard, Compass, Film, Globe, Heart, LayoutGrid, Moon, Music, Newspaper, PartyPopper, Trophy, Tv, type LucideIcon } from 'lucide-react';

const ICONS: Record<string, LucideIcon> = {
  all: Tv,
  __fav__: Heart,
  'Bangla News': Newspaper,
  Sports: Trophy,
  Kids: Baby,
  Movies: Film,
  'Hindi / India': Clapperboard,
  Music: Music,
  Islamic: Moon,
  News: Globe,
  Documentary: Compass,
  Entertainment: PartyPopper,
};
const LETTERS: Record<string, string> = { 'India Bangla': 'অ', English: 'A' };

function CatIcon({ id }: { id: string }) {
  if (id === 'Bangladesh')
    return (
      <svg viewBox="0 0 20 14" className="mr-2 inline-block h-[0.85em] w-[1.25em] align-[-0.08em]" aria-hidden>
        <rect width="20" height="14" rx="3" fill="#006a4e" />
        <circle cx="9" cy="7" r="4" fill="#f42a41" />
      </svg>
    );
  if (LETTERS[id])
    return (
      <span className="mr-2 inline-block h-[1.35em] w-[1.35em] rounded-full bg-amber-500 text-center text-[0.85em] font-black leading-[1.35em] text-black" aria-hidden>
        {LETTERS[id]}
      </span>
    );
  const I = ICONS[id] ?? LayoutGrid;
  return <I className={`mr-2 inline-block h-[1.1em] w-[1.1em] align-[-0.18em] ${id === '__fav__' ? 'fill-rose-500 text-rose-500' : 'opacity-80'}`} aria-hidden />;
}

const bnDigits = (s: string) => s.replace(/\d/g, (d) => '০১২৩৪৫৬৭৮৯'[+d]);

export function LiveCatChip({ id, label, count, bn, big }: { id: string; label: string; count: number; bn: boolean; big?: boolean }) {
  const n = count > 999 ? '999+' : String(count);
  return (
    <>
      <CatIcon id={id} />
      {label}
      {count > 0 && (
        <span
          className={`absolute rounded-full text-center font-bold text-white ${id === '__fav__' ? 'bg-rose-600' : 'bg-green-600'} ${
            big ? '-right-3.5 -top-2.5 h-7 min-w-[1.75rem] px-1.5 text-sm leading-7' : '-right-2.5 -top-2 h-5 min-w-[1.25rem] px-1 text-[11px] leading-5'
          }`}
          style={{ boxShadow: '0 0 0 2px #07070a' }}
        >
          {bn ? bnDigits(n) : n}
        </span>
      )}
    </>
  );
}
