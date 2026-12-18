/**
 * "Open in another player" button.
 *  • PC app (the Hub's own computer): the player chosen in Settings, else the first one found (VLC, PotPlayer,
 *    MPC-HC …) — "Open in PotPlayer"; with more than one player found, ▾ lists the others.
 *    No player found: says so and opens Settings → Play videos with.
 *  • Everywhere else (Android, TV, browser): as before — VLC / MX Player (Android) or copy the link.
 */
import { ChevronDown, ExternalLink } from 'lucide-react';
import { useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { Button, Zone } from './ui';
import { t } from '../lib/i18n';
import { openExternal } from '../lib/native';
import { listPcPlayers, pcPlayersSupported, playInPcPlayer, type PcPlayer } from '../lib/pcPlayers';
import { settings } from '../lib/settings';
import { toast } from '../lib/store';

export function OpenInPlayer({ url, title, startSec = 0, autoFocus, onOpened }: { url: string; title: string; startSec?: number; autoFocus?: boolean; onOpened?: () => void }) {
  const pc = pcPlayersSupported();
  const nav = useNavigate();
  const bn = settings.get().lang === 'bn';
  const L = (en: string, b: string) => (bn ? b : en);
  const [players, setPlayers] = useState<PcPlayer[] | null>(null);
  const [menu, setMenu] = useState(false);

  useEffect(() => {
    if (!pc) return;
    listPcPlayers()
      .then((r) => setPlayers([...r.players, ...(r.custom ? [{ id: 'custom', name: r.custom }] : [])]))
      .catch(() => setPlayers([]));
  }, [pc]);

  if (!pc)
    return (
      <Button variant="glass" autoFocus={autoFocus} icon={<ExternalLink className="h-5 w-5" />} onPress={() => openExternal(url, title)}>
        {t('openExternal')}
      </Button>
    );

  const chosen = settings.get().pcPlayer || 'app';
  const main = players?.find((p) => p.id === chosen) ?? players?.[0] ?? null;
  const open = (p: PcPlayer) => {
    setMenu(false);
    playInPcPlayer({ url, title, startSec, player: p.id }).then((r) => {
      if (r.ok) {
        toast(L(`Opened in ${r.name}`, `${r.name}-এ খোলা হয়েছে`));
        onOpened?.();
      } else toast(L(`${p.name} did not start`, `${p.name} চালু হলো না`), 'err');
    });
  };

  if (players && !main)
    return (
      <Button
        variant="glass"
        autoFocus={autoFocus}
        icon={<ExternalLink className="h-5 w-5" />}
        onPress={() => {
          toast(L('No other player found on this PC — install VLC or PotPlayer, or choose its program in Settings', 'এই PC-তে অন্য কোনো প্লেয়ার পাওয়া যায়নি — VLC বা PotPlayer ইনস্টল করুন, বা Settings থেকে প্রোগ্রামটা বেছে দিন'), 'err');
          nav('/settings');
        }}
      >
        {L('Open in another player', 'অন্য প্লেয়ারে খুলুন')}
      </Button>
    );

  const others = (players ?? []).filter((p) => p.id !== main?.id);
  return (
    <div className="relative inline-flex">
      <Button variant="glass" autoFocus={autoFocus} icon={<ExternalLink className="h-5 w-5" />} onPress={() => main && open(main)}>
        {main ? L(`Open in ${main.name}`, `${main.name}-এ খুলুন`) : L('Open in another player', 'অন্য প্লেয়ারে খুলুন')}
      </Button>
      {others.length > 0 && (
        <Button variant="glass" className="ml-1 !px-3" icon={<ChevronDown className="h-5 w-5" />} onPress={() => setMenu((m) => !m)}>
          {null}
        </Button>
      )}
      {menu && (
        <Zone className="absolute left-0 top-full z-40 mt-2 min-w-[14rem] rounded-2xl bg-[#16161d] p-2 shadow-2xl ring-1 ring-white/10">
          {others.map((p) => (
            <Button key={p.id} variant="ghost" className="w-full justify-start text-sm" onPress={() => open(p)}>
              {L(`Open in ${p.name}`, `${p.name}-এ খুলুন`)}
            </Button>
          ))}
          <Button variant="ghost" className="w-full justify-start text-sm text-white/60" onPress={() => nav('/settings')}>
            {L('Choose the default player…', 'ডিফল্ট প্লেয়ার বাছুন…')}
          </Button>
        </Zone>
      )}
    </div>
  );
}
