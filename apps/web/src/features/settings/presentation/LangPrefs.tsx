/**
 * Settings → Languages and Favourite servers (#16). Works with mouse, touch and the TV remote (every
 * control is an F / Chip). Same meaning as Janala Next's settings: an order of wanted languages, blocked
 * languages that never come on by themselves, and starred servers whose files are played first.
 */
import { LANGS, langName, moveLang } from '@janala/core';
import { Star } from 'lucide-react';
import { useSyncExternalStore } from 'react';
import { Chip, F } from '../../../components/ui';
import { useStore } from '../../../lib/store';
import { settings, toggleFavServer, type Settings } from '../../../lib/settings';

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
        <ol className="space-y-1">
          {list.map((c, i) => (
            <li key={c} className="flex items-center gap-1 rounded-xl bg-white/5 px-3 py-1.5">
              <span className="w-6 text-sm text-white/50">{i + 1}.</span>
              <span className="flex-1 font-semibold">{langName(c, bn)}</span>
              {i > 0 && (
                <F onPress={() => set({ [order]: moveLang(list, c, -1) } as Partial<Settings>)} className={small}>
                  ▲
                </F>
              )}
              {i < list.length - 1 && (
                <F onPress={() => set({ [order]: moveLang(list, c, 1) } as Partial<Settings>)} className={small}>
                  ▼
                </F>
              )}
              <F onPress={() => set({ [order]: list.filter((x) => x !== c) } as Partial<Settings>)} className={small}>
                ✕
              </F>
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
        {LANGS.map((l) => (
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

export function FavServersCard({ bn }: { bn: boolean }) {
  const L = (en: string, b: string) => (bn ? b : en);
  const favs = useSyncExternalStore(settings.subscribe, () => settings.get().favServers);
  const servers = useStore((st) => st.servers).filter((x) => x.kind !== 'livetv' && x.kind !== 'm3u');
  if (!servers.length) return null;
  return (
    <section className="space-y-3">
      <h3 className="text-sm font-semibold uppercase tracking-widest text-white/50">{L('Favourite servers', 'প্রিয় সার্ভার')}</h3>
      <div className="flex flex-wrap gap-2">
        {servers.map((x) => (
          <Chip key={x.id} active={favs.indexOf(x.id) >= 0} onPress={() => toggleFavServer(x.id)}>
            <span className="inline-flex items-center gap-1.5">
              <Star className={`h-3.5 w-3.5 ${favs.indexOf(x.id) >= 0 ? 'fill-amber-500 text-amber-500' : ''}`} />
              {x.name}
            </span>
          </Chip>
        ))}
      </div>
      <p className="text-sm text-white/50">
        {L('A starred server’s files are shown and played first, whenever it has the title.', 'তারা দেওয়া সার্ভারে মুভি/সিরিজটা থাকলে তার ফাইলই আগে দেখাবে আর আগে চলবে।')}
      </p>
    </section>
  );
}
