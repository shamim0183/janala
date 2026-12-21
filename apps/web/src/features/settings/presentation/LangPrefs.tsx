/**
 * Settings → Languages (#16; favourite servers are starred on a title page). Works with mouse, touch and the TV remote (every
 * control is an F / Chip). Same meaning as Janala Next's settings: an order of wanted languages, blocked
 * languages that never come on by themselves (a language in the order can't also be blocked).
 */
import { LANGS, langName, moveLang } from '@janala/core';
import { useSyncExternalStore } from 'react';
import { Chip, F } from '../../../components/ui';
import { settings, type Settings } from '../../../lib/settings';

type OrderKey = 'audioLangs' | 'subLangs';
type BlockKey = 'audioBlock' | 'subBlock';

const small = 'rounded-lg px-2.5 py-1 text-sm text-white/80 hover:bg-white/10 [&.is-focused]:bg-white [&.is-focused]:text-black';

function LangList({ bn, title, hint, order, block }: { bn: boolean; title: string; hint: string; order: OrderKey; block: BlockKey }) {
  const s = useSyncExternalStore(settings.subscribe, settings.get);
  const L = (en: string, b: string) => (bn ? b : en);
  const list = s[order];
  const blocked = s[block];
  const set = (patch: Partial<Settings>) => settings.set(patch);
  const add = (c: string) => set({ [order]: [...list, c], [block]: blocked.filter((x) => x !== c) } as Partial<Settings>);
  const toggleBlock = (c: string) =>
    blocked.indexOf(c) >= 0
      ? set({ [block]: blocked.filter((x) => x !== c) } as Partial<Settings>)
      : set({ [block]: [...blocked, c], [order]: list.filter((x) => x !== c) } as Partial<Settings>);
  return (
    <div className="space-y-2">
      <h4 className="text-sm font-semibold text-white/80">{title}</h4>
      {list.length ? (
        <ol className="space-y-2">
          {list.map((c, i) => (
            <li key={c} className="flex items-center gap-1 rounded-xl bg-white/5 px-3 py-1.5">
              <span className="w-6 text-sm text-white/50">{i + 1}.</span>
              {/* ▲ ▼ ✕ sit on the left, right after the number: on a TV ↓ from the chips above lands here (at the far
                  right they were skipped and the remote jumped to the "+ add" chips) */}
              {/* ▲ ▼ always there (dimmed at the ends): a button that vanished under the remote's cursor lost it on
                  Samsung, so the next press skipped rows. The cursor now stays on the moved language. */}
              <F onPress={() => i > 0 && set({ [order]: moveLang(list, c, -1) } as Partial<Settings>)} className={`${small} ${i > 0 ? '' : 'opacity-30'}`}>
                ▲
              </F>
              <F onPress={() => i < list.length - 1 && set({ [order]: moveLang(list, c, 1) } as Partial<Settings>)} className={`${small} ${i < list.length - 1 ? '' : 'opacity-30'}`}>
                ▼
              </F>
              <F onPress={() => set({ [order]: list.filter((x) => x !== c) } as Partial<Settings>)} className={small}>
                ✕
              </F>
              <span className="ml-2 flex-1 font-semibold">{langName(c, bn)}</span>
            </li>
          ))}
        </ol>
      ) : (
        <p className="text-sm text-white/50">{hint}</p>
      )}
      <p className="text-xs uppercase tracking-wider text-white/40">{L('Add', 'যোগ করুন')}</p>
      <div className="flex flex-wrap gap-2">
        {LANGS.filter((l) => list.indexOf(l.code) < 0 && blocked.indexOf(l.code) < 0).map((l) => (
          <Chip key={l.code} onPress={() => add(l.code)}>
            + {bn ? l.bn : l.en}
          </Chip>
        ))}
      </div>
      <p className="text-xs uppercase tracking-wider text-white/40">{L('Block (never on by itself)', 'ব্লক (নিজে থেকে কখনো চালু হবে না)')}</p>
      <div className="flex flex-wrap gap-2">
        {/* #16 feedback: a language in your order can't be blocked too (take it out of the order first) */}
        {LANGS.filter((l) => list.indexOf(l.code) < 0).map((l) => (
          <Chip key={l.code} active={blocked.indexOf(l.code) >= 0} onPress={() => toggleBlock(l.code)}>
            {blocked.indexOf(l.code) >= 0 ? '⛔ ' : ''}
            {bn ? l.bn : l.en}
          </Chip>
        ))}
      </div>
    </div>
  );
}

export function LanguagesCard({ bn }: { bn: boolean }) {
  const L = (en: string, b: string) => (bn ? b : en);
  return (
    <section className="space-y-5">
      <h3 className="text-sm font-semibold uppercase tracking-widest text-white/50">{L('Audio & subtitle languages', 'অডিও ও সাবটাইটেলের ভাষা')}</h3>
      <LangList
        bn={bn}
        title={L('Audio: preferred order', 'অডিও: পছন্দের ক্রম')}
        hint={L('Not set: Bangla first, then Hindi (as before).', 'ঠিক করা নেই: আগের মতো আগে বাংলা, তারপর হিন্দি।')}
        order="audioLangs"
        block="audioBlock"
      />
      <LangList
        bn={bn}
        title={L('Subtitles: preferred order', 'সাবটাইটেল: পছন্দের ক্রম')}
        hint={L('Not set: the subtitle choice above is used (as before).', 'ঠিক করা নেই: উপরের সাবটাইটেল বাছাইটাই চলবে (আগের মতো)।')}
        order="subLangs"
        block="subBlock"
      />
      <p className="text-sm text-white/50">
        {L(
          'Every player follows this when a video has several languages: the first one in your order that the file has. A blocked language is only used if you pick it yourself.',
          'ভিডিওতে কয়েকটা ভাষা থাকলে সব প্লেয়ার এটা মানবে: আপনার ক্রমে প্রথম যে ভাষাটা ফাইলে আছে। ব্লক করা ভাষা শুধু আপনি নিজে বেছে নিলে চলবে।',
        )}
      </p>
    </section>
  );
}
