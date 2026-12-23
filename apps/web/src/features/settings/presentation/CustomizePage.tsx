/** "Customize Home & Live TV": switch Home rows, sports and Live TV categories on / off
 *  (TV remote ↑ ↓ + OK, touch and mouse alike). Same choices as Janala Next. */
import { ArrowLeft } from 'lucide-react';
import { useMemo } from 'react';
import { useNavigate } from 'react-router-dom';
import { PINNABLE_ROWS } from '@janala/core';
import { Button, F, Zone } from '../../../components/ui';
import { useLang } from '../../../lib/i18n';
import { useStore } from '../../../lib/store';
import { useList } from '../../../lib/mylist';
import { applyOrder, resetHomeOrder, setHome, setLiveCats, useHomeHidden, useHomeOrder, useLiveHidden } from '../../../lib/viewPrefs';
import { liveFullFirst, liveShowAll, setLiveFullFirst, setLiveShowAll, useHealthVersion } from '../../../lib/channelHealth';
import { liveCatLabel, liveCatRank, liveInfo } from '../../live_tv/domain/liveCats';
import { isAndroid, isTV } from '../../../lib/platform';
import { SortableHomeRows } from './SortableHomeRows';

/** every Home section the viewer can switch (id, English, Bangla) */
export const HOME_SECTIONS: { id: string; en: string; bn: string }[] = [
  { id: 'hero', en: 'Big banner at the top', bn: 'উপরের বড় ব্যানার' },
  { id: 'live-matches', en: 'Live football & cricket', bn: 'লাইভ ফুটবল ও ক্রিকেট' },
  { id: 'my-videos', en: 'My videos (files on this device)', bn: 'আমার ভিডিও (এই ডিভাইসের ফাইল)' },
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
const PINNED_TOP = new Set(['hero', 'live-matches', 'my-videos']);
/** ids of the Home rows the viewer can move, in Janala's default order */
export const homeRowIds = () => HOME_SECTIONS.filter((x) => !PINNED_TOP.has(x.id)).map((x) => x.id);

/** shown under a Home row that is switched on but has nothing in it yet, so it doesn't look broken */
function emptyReason(id: string, L: (en: string, bn: string) => string) {
  switch (id) {
    case 'continue': return L('Empty for now · shows once you start watching something', 'এখন খালি · কিছু দেখা শুরু করলে এখানে আসবে');
    case 'later': return L('Empty for now · tap + Watch later on a movie or series', 'এখন খালি · কোনো মুভি বা সিরিজে + "পরে দেখব" চাপুন');
    case 'fav': return L('Empty for now · tap ♥ on a movie or series you love', 'এখন খালি · পছন্দের মুভি বা সিরিজে ♥ চাপুন');
    case 'trending': return L('Empty for now · today’s trending titles aren’t on your servers yet', 'এখন খালি · আজকের ট্রেন্ডিং টাইটেলগুলো এখনো আপনার সার্ভারে আসেনি');
    default: return L('Empty for now · nothing like this on your servers yet', 'এখন খালি · আপনার সার্ভারে এমন কিছু এখনো নেই');
  }
}

function Toggle({ on, onPress, label, sub, note, autoFocus }: { on: boolean; onPress: () => void; label: string; sub?: string; note?: string; autoFocus?: boolean }) {
  return (
    <F autoFocus={autoFocus} onPress={onPress} className="flex w-full items-center gap-4 rounded-2xl bg-white/5 px-4 py-3 text-left hover:bg-white/10 [&.is-focused]:bg-white/15 [&.is-focused]:ring-[3px] [&.is-focused]:ring-white">
      <div className="flex-1">
        <div className="font-semibold">{label}</div>
        {sub && <div className="mt-0.5 text-sm text-white/50">{sub}</div>}
        {!sub && note && <div className="mt-0.5 text-sm text-amber-400/90">{note}</div>}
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
  const cats = useMemo(() => [...new Set([...channels.flatMap((c) => liveInfo(c).cats), ...liveHidden])].sort((a, b) => liveCatRank(a) - liveCatRank(b)), [channels, liveHidden]);
  const ids = HOME_SECTIONS.map((x) => x.id);
  const savedOrder = useHomeOrder();
  const rows = applyOrder(homeRowIds(), savedOrder); // as Home shows them now
  const byId = new Map(HOME_SECTIONS.map((x) => [x.id, x]));
  // rows with something in them right now (Home leaves empty rows out)
  const baseRows = useStore((s) => s.rows);
  const ready = useStore((s) => s.ready);
  const later = useList('later');
  const favs = useList('fav');
  const filled = useMemo(() => {
    const f = new Set(baseRows.filter((r) => r.items.length > 0).map((r) => r.id));
    if (later.length) f.add('later');
    if (favs.length) f.add('fav');
    return f;
  }, [baseRows, later, favs]);
  return (
    <Zone className="mx-auto max-w-2xl space-y-3 px-4 pb-16 pt-6 md:pt-10">
      <div className="flex items-center gap-2">
        <Button variant="ghost" icon={<ArrowLeft className="h-5 w-5" />} onPress={() => nav(-1)} className="-ml-3 px-3" />
        <h1 className="text-2xl font-black md:text-3xl">{L('Customize Home & Live TV', 'হোম ও লাইভ টিভি সাজান')}</h1>
      </div>

      <h3 className="pt-4 text-sm font-semibold uppercase tracking-widest text-amber-400">{L('Home rows', 'হোম-এর সারি')}</h3>
      <p className="text-sm text-white/50">
        {isTV()
          ? L('Switch off what you never watch. To move a row: go to ⠿, press OK, move it with ↑ ↓, press OK again.', 'যা দেখেন না তা বন্ধ করুন। সারি সরাতে: ⠿ এ যান, OK চাপুন, ↑ ↓ দিয়ে সরান, আবার OK চাপুন।')
          : L('Switch off what you never watch, and drag ⠿ to put your favourite rows first (e.g. Korean at the top).', 'যা দেখেন না তা বন্ধ করুন, আর ⠿ ধরে টেনে পছন্দের সারি উপরে আনুন (যেমন কোরিয়ান সবার আগে)।')}
      </p>
      <div className="flex flex-wrap gap-2">
        <Button variant="glass" className="text-sm" onPress={() => setHome(ids, true)}>{L('Show all', 'সব দেখাও')}</Button>
        <Button variant="glass" className="text-sm" onPress={() => setHome(ids, false)}>{L('Hide all', 'সব লুকাও')}</Button>
        {savedOrder.length > 0 && (
          <Button variant="glass" className="text-sm" onPress={resetHomeOrder}>{L('Reset order', 'আগের ক্রমে ফেরাও')}</Button>
        )}
      </div>
      {HOME_SECTIONS.filter((r) => PINNED_TOP.has(r.id)).map((r, i) => (
        // the remote starts here when the page opens (opened with OK from Settings, the old button is gone)
        <Toggle autoFocus={i === 0} key={r.id} on={!homeHidden.has(r.id)} label={bn ? r.bn : r.en} onPress={() => setHome([r.id], homeHidden.has(r.id))} />
      ))}
      <SortableHomeRows
        rows={rows}
        hint={() => (isTV() ? L('OK to move this row', 'সারি সরাতে OK চাপুন') : L('Drag to move', 'টেনে সরান'))}
        render={(id, picked) => {
          const r = byId.get(id)!;
          const on = !homeHidden.has(id);
          return (
            <Toggle
              on={on}
              label={bn ? r.bn : r.en}
              sub={picked ? L('↑ ↓ to move · OK to drop', '↑ ↓ দিয়ে সরান · OK চাপলে বসবে') : on ? undefined : L('Hidden on Home', 'হোম-এ লুকানো')}
              note={on && ready && !filled.has(id) ? emptyReason(id, L) : undefined}
              onPress={() => setHome([id], homeHidden.has(id))}
            />
          );
        }}
      />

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
            <Toggle key={c} on={!liveHidden.has(c)} label={liveCatLabel(c, bn)} onPress={() => setLiveCats([c], liveHidden.has(c))} />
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
      {isAndroid() && !isTV() && (
        <Toggle
          on={liveFullFirst()}
          onPress={() => setLiveFullFirst(!liveFullFirst())}
          label={L('Always open channels in full screen', 'চ্যানেল সবসময় ফুল স্ক্রিনে খোলো')}
          sub={L('Off: a channel plays small at the top first, with the list below.', 'বন্ধ: চ্যানেল আগে উপরে ছোট করে চলে, নিচে তালিকা থাকে।')}
        />
      )}
    </Zone>
  );
}
