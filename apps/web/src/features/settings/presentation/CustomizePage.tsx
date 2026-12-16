/** "Customize Home & Live TV": switch Home rows, sports and Live TV categories on / off
 *  (TV remote ↑ ↓ + OK, touch and mouse alike). Same choices as Janala Next. */
import { ArrowLeft, ChevronDown, ChevronUp } from 'lucide-react';
import { useMemo } from 'react';
import { useNavigate } from 'react-router-dom';
import { PINNABLE_ROWS } from '@janala/core';
import { Button, F, Zone } from '../../../components/ui';
import { useLang } from '../../../lib/i18n';
import { useStore } from '../../../lib/store';
import { applyOrder, moveHome, resetHomeOrder, setHome, setLiveCats, useHomeHidden, useHomeOrder, useLiveHidden } from '../../../lib/viewPrefs';
import { liveShowAll, setLiveShowAll, useHealthVersion } from '../../../lib/channelHealth';
import { cleanLiveCategory } from '../../live_tv/domain/broadcasterRules';

/** every Home section the viewer can switch (id, English, Bangla) */
export const HOME_SECTIONS: { id: string; en: string; bn: string }[] = [
  { id: 'hero', en: 'Big banner at the top', bn: 'উপরের বড় ব্যানার' },
  { id: 'live-matches', en: 'Live football & cricket', bn: 'লাইভ ফুটবল ও ক্রিকেট' },
  { id: 'continue', en: 'Continue watching', bn: 'আবার দেখুন' },
  { id: 'later', en: 'Watch later', bn: 'পরে দেখব' },
  { id: 'fav', en: 'Favourites', bn: 'পছন্দের' },
  { id: 'trending', en: 'Trending now', bn: 'এখন ট্রেন্ডিং' },
  { id: 'new', en: 'Just added (all languages)', bn: 'নতুন এসেছে (সব ভাষা)' },
  { id: 'new-movies', en: 'New movies (all languages)', bn: 'নতুন মুভি (সব ভাষা)' },
  { id: 'new-series', en: 'New TV & web series (all languages)', bn: 'নতুন সিরিজ (সব ভাষা)' },
  ...PINNABLE_ROWS,
  { id: 'top', en: 'Top rated', bn: 'সেরা রেটিং' },
];

/** banner + live matches stay at the very top: they can be hidden, not moved */
const PINNED_TOP = new Set(['hero', 'live-matches']);
/** ids of the Home rows the viewer can move, in Janala's default order */
export const homeRowIds = () => HOME_SECTIONS.filter((x) => !PINNED_TOP.has(x.id)).map((x) => x.id);

/** ↑ / ↓ beside a Home row (TV remote → from the switch, mouse, touch) */
function Move({ up, onPress, label }: { up: boolean; onPress?: () => void; label: string }) {
  if (!onPress)
    return (
      <span className="grid h-11 w-11 shrink-0 place-items-center text-white/15" aria-hidden="true">
        {up ? <ChevronUp className="h-6 w-6" /> : <ChevronDown className="h-6 w-6" />}
      </span>
    );
  return (
    <F
      onPress={onPress}
      title={label}
      className="grid h-11 w-11 shrink-0 cursor-pointer place-items-center rounded-xl text-white/70 hover:bg-white/10 [&.is-focused]:bg-white/20 [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
    >
      {up ? <ChevronUp className="h-6 w-6" /> : <ChevronDown className="h-6 w-6" />}
    </F>
  );
}

const CAT_BN: Record<string, string> = {
  Sports: 'স্পোর্টস', Bangla: 'বাংলা', News: 'খবর', Movies: 'মুভি', Kids: 'কিডস', 'Hindi / India': 'হিন্দি / ইন্ডিয়া',
  English: 'ইংরেজি', Music: 'গান', Documentary: 'ডকুমেন্টারি', Islamic: 'ইসলামিক', Entertainment: 'বিনোদন', Other: 'অন্যান্য',
};

function Toggle({ on, onPress, label, sub }: { on: boolean; onPress: () => void; label: string; sub?: string }) {
  return (
    <F onPress={onPress} className="flex w-full items-center gap-4 rounded-2xl bg-white/5 px-4 py-3 text-left hover:bg-white/10 [&.is-focused]:bg-white/15 [&.is-focused]:ring-[3px] [&.is-focused]:ring-white">
      <div className="flex-1">
        <div className="font-semibold">{label}</div>
        {sub && <div className="mt-0.5 text-sm text-white/50">{sub}</div>}
      </div>
      <span className={`relative h-7 w-12 shrink-0 rounded-full transition ${on ? 'bg-bd-green' : 'bg-white/20'}`}>
        <span className={`absolute top-1 h-5 w-5 rounded-full bg-white transition-all ${on ? 'left-6' : 'left-1'}`} />
      </span>
    </F>
  );
}

export function CustomizePage() {
  const bn = useLang() === 'bn';
  const nav = useNavigate();
  const L = (en: string, b: string) => (bn ? b : en);
  const homeHidden = useHomeHidden();
  const liveHidden = useLiveHidden();
  useHealthVersion(); // re-renders when the "show all" switch changes
  const showAll = liveShowAll();
  const channels = useStore((s) => s.channels);
  const cats = useMemo(() => [...new Set([...channels.map((c) => cleanLiveCategory(c.category)), ...liveHidden])].sort(), [channels, liveHidden]);
  const ids = HOME_SECTIONS.map((x) => x.id);
  const savedOrder = useHomeOrder();
  const rows = applyOrder(homeRowIds(), savedOrder); // as Home shows them now
  const byId = new Map(HOME_SECTIONS.map((x) => [x.id, x]));
  return (
    <Zone className="mx-auto max-w-2xl space-y-3 px-4 pb-16 pt-6 md:pt-10">
      <div className="flex items-center gap-2">
        <Button variant="ghost" icon={<ArrowLeft className="h-5 w-5" />} onPress={() => nav(-1)} className="-ml-3 px-3" />
        <h1 className="text-2xl font-black md:text-3xl">{L('Customize Home & Live TV', 'হোম ও লাইভ টিভি সাজান')}</h1>
      </div>

      <h3 className="pt-4 text-sm font-semibold uppercase tracking-widest text-amber-400">{L('Home rows', 'হোম-এর সারি')}</h3>
      <p className="text-sm text-white/50">
        {L('Switch off what you never watch, and use ↑ ↓ to put your favourite rows first (e.g. Korean at the top).', 'যা দেখেন না তা বন্ধ করুন, আর ↑ ↓ দিয়ে পছন্দের সারি উপরে আনুন (যেমন কোরিয়ান সবার আগে)।')}
      </p>
      <div className="flex flex-wrap gap-2">
        <Button variant="glass" className="text-sm" onPress={() => setHome(ids, true)}>{L('Show all', 'সব দেখাও')}</Button>
        <Button variant="glass" className="text-sm" onPress={() => setHome(ids, false)}>{L('Hide all', 'সব লুকাও')}</Button>
        {savedOrder.length > 0 && (
          <Button variant="glass" className="text-sm" onPress={resetHomeOrder}>{L('Reset order', 'আগের ক্রমে ফেরাও')}</Button>
        )}
      </div>
      {HOME_SECTIONS.filter((r) => PINNED_TOP.has(r.id)).map((r) => (
        <Toggle key={r.id} on={!homeHidden.has(r.id)} label={bn ? r.bn : r.en} onPress={() => setHome([r.id], homeHidden.has(r.id))} />
      ))}
      {rows.map((id, i) => {
        const r = byId.get(id)!;
        return (
          <div key={id} className="flex items-center gap-1">
            <div className="min-w-0 flex-1">
              <Toggle on={!homeHidden.has(id)} label={bn ? r.bn : r.en} onPress={() => setHome([id], homeHidden.has(id))} />
            </div>
            <Move up label={L('Move up', 'উপরে নাও')} onPress={i > 0 ? () => moveHome(rows, id, -1) : undefined} />
            <Move up={false} label={L('Move down', 'নিচে নাও')} onPress={i < rows.length - 1 ? () => moveHome(rows, id, 1) : undefined} />
          </div>
        );
      })}

      <h3 className="pt-6 text-sm font-semibold uppercase tracking-widest text-amber-400">{L('Live TV categories', 'লাইভ টিভির ক্যাটাগরি')}</h3>
      <p className="text-sm text-white/50">{L('Hidden categories disappear from Live TV.', 'বন্ধ করা ক্যাটাগরি লাইভ টিভি থেকে সরে যাবে।')}</p>
      {cats.length === 0 ? (
        <p className="text-sm text-white/50">{L('Live TV channels are still loading…', 'লাইভ টিভি চ্যানেল এখনো লোড হচ্ছে…')}</p>
      ) : (
        <>
          <div className="flex gap-2">
            <Button variant="glass" className="text-sm" onPress={() => setLiveCats(cats, true)}>{L('Show all', 'সব দেখাও')}</Button>
            <Button variant="glass" className="text-sm" onPress={() => setLiveCats(cats, false)}>{L('Hide all', 'সব লুকাও')}</Button>
          </div>
          {cats.map((c) => (
            <Toggle key={c} on={!liveHidden.has(c)} label={bn ? CAT_BN[c] ?? c : c} onPress={() => setLiveCats([c], liveHidden.has(c))} />
          ))}
        </>
      )}

      <h3 className="pt-6 text-sm font-semibold uppercase tracking-widest text-amber-400">{L('Live TV channels', 'লাইভ টিভি চ্যানেল')}</h3>
      <Toggle
        on={showAll}
        onPress={() => setLiveShowAll(!showAll)}
        label={L('Also show channels that don’t play on my internet', 'আমার ইন্টারনেটে চলে না এমন চ্যানেলও দেখাও')}
        sub={L('Off (recommended): Janala checks every channel on your ISP and shows only the ones that play.', 'বন্ধ (ভালো): জানালা আপনার ISP-তে প্রতিটা চ্যানেল যাচাই করে, শুধু যেগুলো চলে সেগুলোই দেখায়।')}
      />
    </Zone>
  );
}
