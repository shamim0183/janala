/**
 * What a Live TV category button shows (same look as Janala Next): a small picture, the name, and the exact number of
 * channels in a round badge on the corner, like the unread count in Messenger. The button itself needs `relative`.
 */
import { Baby, Clapperboard, Compass, Film, Globe, Heart, Languages, LayoutGrid, Moon, Music, Newspaper, PartyPopper, Sparkles, Trophy, Tv, type LucideIcon } from 'lucide-react';

const ICONS: Record<string, LucideIcon> = {
  all: Tv,
  __fav__: Heart,
  'Bangla News': Newspaper,
  Sports: Trophy,
  Kids: Baby,
  'Bangla Movies': Film,
  'Hindi Movies': Film,
  'English Movies': Film,
  'Hindi / India': Clapperboard,
  Music: Music,
  Islamic: Moon,
  Religious: Sparkles,
  News: Globe,
  Documentary: Compass,
  English: Languages,
  Entertainment: PartyPopper,
};

function CatIcon({ id }: { id: string }) {
  if (id === 'Bangladesh')
    return (
      <svg viewBox="0 0 20 14" className="mr-2 inline-block h-[0.85em] w-[1.25em] align-[-0.08em]" aria-hidden>
        <rect width="20" height="14" rx="3" fill="#006a4e" />
        <circle cx="9" cy="7" r="4" fill="#f42a41" />
      </svg>
    );
  if (id === 'India Bangla')
    return (
      <svg viewBox="0 0 20 14" className="mr-2 inline-block h-[0.85em] w-[1.25em] align-[-0.08em]" aria-hidden>
        <rect width="20" height="14" rx="3" fill="#fff" />
        <path d="M3 0h14a3 3 0 0 1 3 3v1.7H0V3a3 3 0 0 1 3-3z" fill="#ff9933" />
        <path d="M0 9.3h20V11a3 3 0 0 1-3 3H3a3 3 0 0 1-3-3z" fill="#138808" />
        <circle cx="10" cy="7" r="1.6" fill="none" stroke="#000080" strokeWidth="0.8" />
      </svg>
    );
  const I = ICONS[id] ?? LayoutGrid;
  return <I className={`mr-2 inline-block h-[1.1em] w-[1.1em] align-[-0.18em] ${id === '__fav__' ? 'fill-rose-500 text-rose-500' : 'opacity-80'}`} aria-hidden />;
}

const bnDigits = (s: string) => s.replace(/\d/g, (d) => '০১২৩৪৫৬৭৮৯'[+d]);

export function LiveCatChip({ id, label, count, bn, big }: { id: string; label: string; count: number; bn: boolean; big?: boolean }) {
  const n = String(count);
  return (
    <>
      <CatIcon id={id} />
      {label}
      {/* a long number gets its own room, so the badge never covers the name */}
      {n.length > 2 && <span className="inline-block" style={{ width: (n.length - 2) * (big ? 9 : 7) }} />}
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
