/**
 * The Settings page: every switch and card, from top to bottom. Values are kept by lib/settings.ts.
 * নতুন ইউজারের শুরুর মান এখানে নয়, lib/settings.ts-এর DEFAULTS-এ। প্লেয়ারের তালিকা: PLAYERS। টিভির লোড মোডের লেখা: TV_MODES।
 */
import { FileVideo, Github, Heart, SlidersHorizontal } from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import { useEffect, useState, useSyncExternalStore, type ReactNode } from 'react';
import { PINNABLE_ROWS } from '@janala/core';
import { Button, Chip, F, FocusWrap, Zone } from '../../../components/ui';
import { t, useLang } from '../../../lib/i18n';
import { isAndroid, isOldEngine, isTV, platform } from '../../../lib/platform';
import { canPickFiles } from '../../../lib/localVideos';
import { rebuildCatalog, refresh } from '../../../lib/engine';
import { guardBack, openUrl } from '../../../lib/native';
import { useStore } from '../../../lib/store';
import { toast } from '../../../lib/store';
import { checkNow, nativeLevel, nativeVersion } from '../../../lib/updater';
import { APP_VERSION } from '../../../lib/version';
import { showWhatsNew } from '../../../components/WhatsNew';
import { ShareJanalaCard } from '../../../components/ShareJanala';
import { LanguagesCard } from './LangPrefs';
import { BackupCard } from '../../sync/presentation/BackupCard';
import { LinkDevicesCard, SupportThemesCard } from '../../sync/presentation/SyncPanels';
import { setProblemReports } from '../../../lib/problems';
import { settings, SPEEDS } from '../../../lib/settings';
import { listPcPlayers, pcPlayersSupported, pickPcPlayer, type PcPlayers } from '../../../lib/pcPlayers';
import { deviceCode } from '../../../lib/directory';
import { onShareStatsChanged } from '../../../lib/livePresence';
import { canAvPlay } from '../../playback/presentation/AvMovie';

function Toggle({ on, onPress, label, sub }: { on: boolean; onPress: () => void; label: string; sub?: string }) {
  return (
    <F onPress={onPress} className="flex w-full items-center gap-4 rounded-2xl bg-white/5 p-4 text-left hover:bg-white/10 [&.is-focused]:ring-2 [&.is-focused]:ring-white">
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

function Card({ children }: { children: ReactNode }) {
  return <section className="space-y-3">{children}</section>;
}

const ONLINE_ADDON = 'https://janala-directory.janala-bd.workers.dev/stremio/manifest.json';

/** "Add Janala to Stremio" — the PC's own addon (full library) and the online one (per ISP). */
// eslint-disable-next-line @typescript-eslint/no-unused-vars -- Stremio add-on retired (7 Dec 2026)
function StremioCard() {
  useLang();
  const local = platform() === 'hub' ? `http://127.0.0.1:${location.port || '7777'}/stremio/manifest.json` : null;
  const copy = async (u: string) => {
    try {
      await navigator.clipboard.writeText(u);
      toast(t('copied'));
    } catch {
      prompt('', u);
    }
  };
  const Line = ({ title, sub, url }: { title: string; sub: string; url: string }) => (
    <div className="rounded-2xl bg-white/5 p-4">
      <div className="font-semibold">{title}</div>
      <p className="mt-1 text-sm text-white/55">{sub}</p>
      <div className="mt-3 flex flex-wrap gap-2">
        <Button className="text-sm" onPress={() => openUrl(url.replace(/^https?:\/\//, 'stremio://'))}>
          {t('addToStremio')}
        </Button>
        <Button variant="glass" className="text-sm" onPress={() => copy(url)}>
          {t('copyLink')}
        </Button>
      </div>
      <code className="mt-2 block break-all text-xs text-white/35">{url}</code>
    </div>
  );
  return (
    <Card>
      <h3 className="text-sm font-semibold uppercase tracking-widest text-white/50">Stremio</h3>
      {local && <Line title={t('stremioLocal')} sub={t('stremioLocalSub')} url={local} />}
      <Line title={t('stremioOnline')} sub={t('stremioOnlineSub')} url={ONLINE_ADDON} />
    </Card>
  );
}

/** Settings → "সংযোগ পরীক্ষা": which internet services this device can reach (covers, movie info, phone pairing). */
const CHECKS: { name: string; url: string; img?: boolean }[] = [
  { name: 'Movie info (https)', url: 'https://v3-cinemeta.strem.io/manifest.json' },
  { name: 'Movie info (http)', url: 'http://v3-cinemeta.strem.io/manifest.json' },
  { name: 'Covers (https)', url: 'https://image.tmdb.org/t/p/w92/pB8BM7pdSp6B6Ih7QZ4DrQ3PmJK.jpg', img: true },
  { name: 'Covers (http)', url: 'http://image.tmdb.org/t/p/w92/pB8BM7pdSp6B6Ih7QZ4DrQ3PmJK.jpg', img: true },
  { name: 'Janala directory (https)', url: 'https://janala-directory.janala-bd.workers.dev/v1/whoami' },
  { name: 'Janala directory (http)', url: 'http://janala-directory.janala-bd.workers.dev/v1/whoami' },
];
function checkOne(c: { url: string; img?: boolean }): Promise<boolean> {
  return new Promise((ok) => {
    const done = (v: boolean) => (clearTimeout(timer), ok(v));
    const timer = setTimeout(() => ok(false), 8000);
    if (c.img) {
      const im = new Image();
      im.onload = () => done(true);
      im.onerror = () => done(false);
      im.src = c.url + '?t=' + Date.now();
    } else {
      fetch(c.url, { cache: 'no-store' }).then((r) => done(r.ok), () => done(false));
    }
  });
}
function ConnectionCheck() {
  const [res, setRes] = useState<Record<string, boolean | null>>({});
  const run = () => {
    setRes(Object.fromEntries(CHECKS.map((c) => [c.name, null])));
    for (const c of CHECKS) checkOne(c).then((v) => setRes((r) => ({ ...r, [c.name]: v })));
  };
  return (
    <div className="rounded-2xl bg-white/5 p-4">
      <p className="font-semibold">{settings.get().lang === 'bn' ? 'সংযোগ পরীক্ষা' : 'Connection check'}</p>
      <p className="mb-3 text-sm text-white/55">
        {settings.get().lang === 'bn' ? 'কভার, মুভির তথ্য আর ফোন-সংযোগের জন্য ইন্টারনেটের কোন অংশ এই ডিভাইসে খোলে, দেখুন।' : 'See which internet services this device can reach (covers, movie info, phone pairing).'}
      </p>
      <Button variant="glass" className="text-sm" onPress={run}>
        {settings.get().lang === 'bn' ? 'পরীক্ষা করুন' : 'Run check'}
      </Button>
      <div className="mt-3 space-y-1 text-sm">
        {CHECKS.filter((c) => c.name in res).map((c) => (
          <div key={c.name} className="flex justify-between gap-4">
            <span className="text-white/70">{c.name}</span>
            <span className={res[c.name] === null ? 'text-white/40' : res[c.name] ? 'text-bd-green' : 'text-red-400'}>{res[c.name] === null ? '…' : res[c.name] ? '✓ OK' : '✗'}</span>
          </div>
        ))}
      </div>
    </div>
  );
}

/** PC app: Janala's own player, a player found on this computer, or a program picked in the PC's dialog */
function PcPlayerPicker({ bn }: { bn: boolean }) {
  const s = useSyncExternalStore(settings.subscribe, settings.get);
  const [list, setList] = useState<PcPlayers | null>(null);
  const [busy, setBusy] = useState(false);
  const L = (en: string, b: string) => (bn ? b : en);
  const load = (again = false) => {
    setBusy(true);
    listPcPlayers(again)
      .then(setList)
      .catch(() => setList({ players: [], custom: null }))
      .finally(() => setBusy(false));
  };
  useEffect(() => load(), []);
  const choice = s.pcPlayer || 'app';
  const options: [string, string][] = [
    ['app', L('Janala (built in)', 'জানালা (নিজস্ব)')],
    ...(list?.players ?? []).map((p) => [p.id, p.name] as [string, string]),
    ...(list?.custom ? [['custom', list.custom] as [string, string]] : []),
  ];
  const shown = options.some(([id]) => id === choice) ? choice : list ? 'app' : choice;
  return (
    <div className="space-y-2 pl-1">
      <p className="text-sm text-white/60">{L('Play videos with', 'কোন প্লেয়ারে চলবে')}</p>
      <div className="flex flex-wrap gap-3">
        {options.map(([id, name]) => (
          <Button key={id} variant={shown === id ? 'primary' : 'glass'} className="text-sm" onPress={() => settings.set({ pcPlayer: id })}>
            {shown === id ? '✓ ' : ''}
            {name}
          </Button>
        ))}
      </div>
      <p className="text-xs text-white/45">
        {busy && !list
          ? L('Looking for players on this computer…', 'এই কম্পিউটারে প্লেয়ার খোঁজা হচ্ছে…')
          : list && !list.players.length && !list.custom
            ? L('No other player found (VLC, PotPlayer, MPC-HC, mpv …). Install one, or choose its program.', 'অন্য কোনো প্লেয়ার পাওয়া যায়নি (VLC, PotPlayer, MPC-HC, mpv …)। একটা ইনস্টল করুন, বা প্রোগ্রামটা বেছে দিন।')
            : L('Movies, episodes and Live TV open in the player you pick. Continue watching keeps your place only in Janala’s own player.', 'মুভি, পর্ব আর লাইভ টিভি আপনার বাছা প্লেয়ারে খুলবে। কোথায় থেমেছিলেন সেটা শুধু জানালার নিজস্ব প্লেয়ারে মনে থাকে।')}
      </p>
      <div className="flex flex-wrap gap-3">
        <Button
          variant="glass"
          className="text-sm"
          onPress={() => {
            setBusy(true);
            toast(L('Choose the player program in the window on your PC', 'PC-তে খোলা জানালা থেকে প্লেয়ারের প্রোগ্রামটা বেছে নিন'));
            pickPcPlayer()
              .then((r) => {
                setList(r);
                if (r.picked) settings.set({ pcPlayer: 'custom' });
              })
              .catch(() => toast(L('Could not open the chooser', 'বাছার জানালা খোলা গেল না'), 'err'))
              .finally(() => setBusy(false));
          }}
        >
          {L('Choose another player…', 'অন্য প্লেয়ার বেছে নিন…')}
        </Button>
        <Button variant="glass" className="text-sm" onPress={() => !busy && load(true)}>
          {L('Look again', 'আবার খুঁজুন')}
        </Button>
      </div>
    </div>
  );
}

const PLAYERS = [
  ['vlc', 'Janala player (same as Janala Next)', 'জানালা প্লেয়ার (Janala Next-এর মতো)'],
  ['mx', 'MX Player', 'MX Player'],
  ['vlcapp', 'VLC app', 'VLC অ্যাপ'],
  ['ask', 'Ask every time', 'প্রতিবার জিজ্ঞেস করুন'],
] as const;

/** saved at once (no Save button) — say so; MX / VLC app need APK 0.11+, older APKs ignore them */
async function pickPlayer(e: (typeof PLAYERS)[number][0], name: string, bn: boolean) {
  settings.set({ playerEngine: e, nativePlayer: true });
  if ((e === 'mx' || e === 'vlcapp' || e === 'ask') && (await nativeLevel()) < 11) {
    toast(bn ? 'এটা চালাতে নতুন অ্যাপ (0.11) ইনস্টল করুন — ওয়েবসাইট থেকে নামান' : 'Install the new app (0.11) from the website to use this', 'err');
    return;
  }
  toast(bn ? `সেভ হয়েছে ✓ এখন থেকে ${name}-এ চলবে` : `Saved ✓ Videos now play in ${name}`);
}

/** #148: the Android player reads the default speed from app 0.34 on */
async function pickSpeed(x: number, bn: boolean) {
  settings.set({ defaultSpeed: x });
  if (isAndroid() && x !== 1 && (await nativeLevel()) < 34)
    toast(bn ? 'সেভ হয়েছে। এই ফোন/টিভিতে কাজ করতে নতুন অ্যাপ (0.34) লাগবে' : 'Saved. This device needs the new app (0.34) for it to work', 'err');
}

export function SettingsPage() {
  const lang = useLang();
  const nav = useNavigate();
  // "Check for updates": a card with a spinner, then the answer
  const [chk, setChk] = useState<null | 'checking' | 'new' | 'latest' | 'offline'>(null);
  const runCheck = async () => {
    setChk('checking');
    const t0 = Date.now();
    const r = await checkNow();
    await new Promise((ok) => setTimeout(ok, Math.max(0, 900 - (Date.now() - t0)))); // a flash looks like a glitch
    setChk(r);
  };
  const s = useSyncExternalStore(settings.subscribe, settings.get);
  const [hub, setHub] = useState(s.hubUrl);
  const [tvModal, setTvModal] = useState<'fast' | 'more' | 'full' | null>(null);
  const [tvApplying, setTvApplying] = useState(false);

  useEffect(() => {
    if (!tvModal) return;
    return guardBack(() => {
      if (!tvApplying) setTvModal(null);
      return true;
    });
  }, [tvModal, tvApplying]);

  const TV_MODES = {
    fast: {
      icon: '⚡',
      en: 'Fast (800 / server)',
      bn: 'ফাস্ট (৮০০ / সার্ভার)',
      timeEn: '~2–4 seconds',
      timeBn: 'প্রায় ২–৪ সেকেন্ড',
      descEn: 'Loads the newest 800 titles per server across all categories. Fastest startup and smoothest remote navigation on older TVs.',
      descBn: 'সব ক্যাটাগরি মিলিয়ে প্রতি সার্ভারের নতুন ৮০০টি মুভি-সিরিজ লোড হবে। পুরোনো স্মার্ট টিভিতে সবচেয়ে ফাস্ট ও স্মুথ চলবে।',
      pill: 'bg-emerald-500/20 text-emerald-300 border-emerald-400/40',
      glow: 'from-emerald-500/25 via-teal-500/10 to-transparent border-emerald-400/35',
      bar: 'bg-emerald-400',
      btn: 'bg-emerald-500 hover:bg-emerald-400 text-black',
    },
    more: {
      icon: '⚖️',
      en: 'More (2,500 / server)',
      bn: 'মিডিয়াম (২,৫০০ / সার্ভার)',
      timeEn: '~8–15 seconds',
      timeBn: 'প্রায় ৮–১৫ সেকেন্ড',
      descEn: 'Loads up to 2,500 titles per server. Great balance of a much larger library while staying smooth after the first load.',
      descBn: 'প্রতি সার্ভার থেকে ২,৫০০টি মুভি-সিরিজ লোড হবে। প্রথমবার লোড হতে একটু সময় নেবে, এরপর টিভিতে সেভ হয়ে স্মুথ চলবে।',
      pill: 'bg-amber-500/20 text-amber-300 border-amber-400/40',
      glow: 'from-amber-500/25 via-orange-500/10 to-transparent border-amber-400/35',
      bar: 'bg-amber-400',
      btn: 'bg-amber-400 hover:bg-amber-300 text-black',
    },
    full: {
      icon: '🎬',
      en: 'Full (All titles)',
      bn: 'ফুল (সব মুভি-সিরিজ)',
      timeEn: '~20–45 seconds',
      timeBn: 'প্রায় ২০–৪৫ সেকেন্ড',
      descEn: 'Loads the complete mobile catalog (10,000–25,000+ titles). First scan takes longer, then caches on your TV for smooth browsing.',
      descBn: 'মোবাইলের মতো সম্পূর্ণ ক্যাটালগ (১০,০০০–২৫,০০০+ টাইটেল) লোড হবে। প্রথমবার লোড হতে একটু বেশি সময় লাগবে, এরপর টিভিতে ক্যাশ হয়ে যাবে।',
      pill: 'bg-rose-500/20 text-rose-300 border-rose-400/40',
      glow: 'from-rose-500/25 via-fuchsia-500/10 to-transparent border-rose-400/35',
      bar: 'bg-rose-500',
      btn: 'bg-rose-500 hover:bg-rose-400 text-white',
    },
  } as const;

  const applyTvLimit = async (mode: 'fast' | 'more' | 'full') => {
    setTvApplying(true);
    settings.set({ tvLimit: mode });
    try {
      await refresh(true, false);
    } finally {
      setTvApplying(false);
      setTvModal(null);
      toast(
        lang === 'bn'
          ? `টিভি লাইব্রেরি আপডেট সম্পন্ন (${TV_MODES[mode].bn}) ✓`
          : `TV library updated (${TV_MODES[mode].en}) ✓`,
        'ok',
      );
    }
  };
  const [apk, setApk] = useState<string | null>(null);
  useEffect(() => {
    nativeVersion().then(setApk);
  }, []);
  return (
    <Zone className="mx-auto max-w-2xl space-y-8 px-4 pb-16 pt-6 md:pt-10">
      <h1 className="text-3xl font-black md:text-4xl">{t('settings')}</h1>
      <LinkDevicesCard />
      <BackupCard />
      <SupportThemesCard />
      {canPickFiles() && (
        <F
          onPress={() => nav('/myvideos')}
          className="flex w-full items-center gap-4 rounded-2xl bg-white/5 p-4 text-left hover:bg-white/10 [&.is-focused]:bg-white/15 [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
        >
          <FileVideo className="h-6 w-6 text-amber-400" />
          <div className="flex-1">
            <div className="font-semibold">{lang === 'bn' ? 'আমার ভিডিও (এই ডিভাইসের ফাইল)' : 'My videos (files on this device)'}</div>
            <div className="mt-0.5 text-sm text-white/50">{lang === 'bn' ? 'যেখান থেকেই নামানো সিনেমা চালান, নিজের সাবটাইটেলসহ' : 'Play a movie you downloaded anywhere, with your own subtitles'}</div>
          </div>
        </F>
      )}
      <F
        onPress={() => nav('/customize')}
        className="flex w-full items-center gap-4 rounded-2xl bg-white/5 p-4 text-left hover:bg-white/10 [&.is-focused]:bg-white/15 [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
      >
        <SlidersHorizontal className="h-6 w-6 text-amber-400" />
        <div className="flex-1">
          <div className="font-semibold">{lang === 'bn' ? 'হোম ও লাইভ টিভি সাজান' : 'Customize Home & Live TV'}</div>
          <div className="mt-0.5 text-sm text-white/50">{lang === 'bn' ? 'হোম-এর সারি, খেলা আর লাইভ টিভির ক্যাটাগরি বেছে নিন' : 'Choose Home rows, sports and Live TV categories'}</div>
        </div>
      </F>
      <Card>
        <h3 className="text-sm font-semibold uppercase tracking-widest text-white/50">{t('language')}</h3>
        <div className="flex gap-3">
          <Chip active={s.lang === 'en'} onPress={() => settings.set({ lang: 'en' })}>
            English
          </Chip>
          <Chip active={s.lang === 'bn'} onPress={() => settings.set({ lang: 'bn' })}>
            বাংলা
          </Chip>
        </div>
      </Card>
      <Card>
        <h3 className="text-sm font-semibold uppercase tracking-widest text-white/50">{t('subtitleSetting')}</h3>
        <div className="flex flex-wrap gap-3">
          {(
            [
              ['eng', 'English'],
              ['ben', 'বাংলা'],
              ['hin', 'हिन्दी'],
              ['off', t('off')],
            ] as const
          ).map(([v, label]) => (
            <Chip key={v} active={(s.subLang === 'auto' ? 'eng' : s.subLang) === v} onPress={() => settings.set({ subLang: v })}>
              {label}
            </Chip>
          ))}
        </div>
        <p className="text-sm text-white/50">{t('subtitleSettingSub')}</p>
      </Card>
      <LanguagesCard bn={lang === 'bn'} />
      <ShareJanalaCard />
      <Card>
        <h3 className="text-sm font-semibold uppercase tracking-widest text-white/50">{t('appVersion')}</h3>
        {/* tap: what came in this update, again */}
        <Button variant="ghost" onPress={showWhatsNew} className="-mx-3 !justify-start text-left text-white/70">
          <span>
            {APP_VERSION} · {t('autoUpdates')}
            <span className="ml-2 text-sm font-semibold text-amber-400">{lang === 'bn' ? 'নতুন কী এসেছে ›' : "What's new ›"}</span>
          </span>
        </Button>
      </Card>
      <Card>
        <ConnectionCheck />
        <Toggle on={s.shareServers} onPress={() => settings.set({ shareServers: !s.shareServers })} label={t('share')} sub={t('shareSub')} />
        <Toggle
          on={s.shareStats !== false}
          onPress={() => {
            const next = s.shareStats === false;
            settings.set({ shareStats: next });
            onShareStatsChanged(next);
          }}
          label={lang === 'bn' ? 'নাম-পরিচয়হীন পরিসংখ্যান' : 'Anonymous statistics'}
          sub={lang === 'bn' ? 'ডিভাইস মডেল, ব্যবহারের সময় ও এখন কী চলছে (শুধু অস্থায়ী লাইভ, কোনো হিস্ট্রি জমা থাকে না — গোপনীয়তা নীতি: janalabd.cv/privacy.html)' : 'Device model, time used, and temporary live playing status (RAM-only, no watch history stored — privacy policy: janalabd.cv/privacy.html)'}
        />
        <Toggle
          on={s.shareProblems ?? s.shareStats !== false}
          onPress={() => setProblemReports(!(s.shareProblems ?? s.shareStats !== false))}
          label={lang === 'bn' ? 'সমস্যা হলে নিজে নিজে জানানো' : 'Automatic problem reports'}
          sub={lang === 'bn' ? 'অ্যাপ ক্র্যাশ, কালো স্ক্রিন, ভিডিও বা বোতাম কাজ না করলে ছোট একটা রিপোর্ট যায় (কী হয়েছে, ডিভাইস মডেল, শেষ কয়েকটা ধাপ), যাতে ঠিক করা যায়। মুভির নাম, সার্চ, লিংক বা পাসওয়ার্ড কখনো না।' : 'When the app crashes, stays black, or a video or button doesn’t work, a small report goes out (what happened, device model, the last few steps) so it can be fixed. Never film names, searches, links or passwords.'}
        />
        <div className="rounded-2xl bg-white/5 p-4">
          <p className="font-semibold">{lang === 'bn' ? 'Home-এ সবার ওপরে' : 'Keep on top of Home'}</p>
          <p className="mb-3 text-sm text-white/55">{lang === 'bn' ? 'যে ধরনগুলো বেশি দেখেন, বেছে নিন — Home-এ সবার আগে থাকবে। (যা বেশি দেখেন, জানালা নিজেও সেগুলো ওপরে আনে।)' : 'Pick the kinds you watch most — they stay at the top of Home. (Janala also moves up what you watch most.)'}</p>
          <Zone focusKey="SETTINGS_PIN_ROWS" className="grid grid-cols-2 sm:grid-cols-3 gap-3.5">
            {PINNABLE_ROWS.filter((r) => !['wrestling', 'shows', '4k'].includes(r.id)).map((r) => {
              const on = (s.pinRows ?? []).includes(r.id);
              return (
                <Button
                  key={r.id}
                  variant={on ? 'primary' : 'glass'}
                  className="w-full px-3 py-2.5 text-sm [&.is-focused]:scale-[1.03] [&.is-focused]:ring-2 [&.is-focused]:ring-white"
                  onPress={() => settings.set({ pinRows: on ? s.pinRows.filter((x) => x !== r.id) : [...(s.pinRows ?? []), r.id] })}
                >
                  {on ? '✓ ' : ''}
                  {lang === 'bn' ? r.bn : r.en}
                </Button>
              );
            })}
          </Zone>
        </div>
        {/* #148: default speed (Samsung's own hardware player has no speeds) + hide CAM prints */}
        {!(isTV() && canAvPlay()) && (
          <div>
            <p className="font-semibold">{lang === 'bn' ? 'ডিফল্ট স্পিড' : 'Default speed'}</p>
            <p className="mb-3 text-sm text-white/55">
              {lang === 'bn'
                ? 'প্রতিটা মুভি আর পর্ব এই স্পিডে শুরু হবে (জানালার নিজস্ব প্লেয়ারে; লাইভ টিভিতে নয়)। চলার সময় Speed বোতামে বদলানো যায়।'
                : 'Every movie and episode starts at this speed (in Janala’s own player; not Live TV). Change it any time with the Speed button.'}
            </p>
            <Zone className="flex flex-wrap gap-2">
              {SPEEDS.map((x) => (
                <Button key={x} variant={s.defaultSpeed === x ? 'primary' : 'glass'} className="text-sm tabular-nums" onPress={() => void pickSpeed(x, lang === 'bn')}>
                  {x}×
                </Button>
              ))}
            </Zone>
          </div>
        )}
        <Toggle
          on={s.hideCam}
          onPress={() => {
            settings.set({ hideCam: !s.hideCam });
            window.setTimeout(rebuildCatalog, 60); // the switch moves first; big lists take a moment
          }}
          label={lang === 'bn' ? 'CAM print লুকান' : 'Hide CAM prints'}
          sub={
            lang === 'bn'
              ? 'হলে ক্যামেরায় তোলা কপি দেখাবে না। যে মুভির শুধু CAM আছে, ভালো কপি না আসা পর্যন্ত সেটাও লুকানো থাকবে।'
              : 'Leaves out copies filmed in a cinema. A movie that only has a CAM copy stays hidden until a better one arrives.'
          }
        />
        <Toggle on={s.bgTrailer} onPress={() => settings.set({ bgTrailer: !s.bgTrailer })} label={t('bgTrailer')} sub={t('bgTrailerSub')} />
        {(isTV() || isOldEngine()) && (
          <div className="space-y-2.5 rounded-2xl border border-white/10 bg-white/5 p-4">
            <div className="flex items-center justify-between gap-2">
              <div>
                <div className="font-semibold">{lang === 'bn' ? 'টিভি মুভি লাইব্রেরি সাইজ' : 'TV Movie Library Size'}</div>
                <p className="mt-0.5 text-xs text-white/55">
                  {lang === 'bn'
                    ? 'ফাস্ট = দ্রুত ও স্মুথ · মিডিয়াম = ২,৫০০ · ফুল = মোবাইলের মতো সব মুভি'
                    : 'Fast = quickest & smoothest · More = 2,500 · Full = complete mobile catalog'}
                </p>
              </div>
            </div>
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
              {(['fast', 'more', 'full'] as const).map((m) => {
                const info = TV_MODES[m];
                const active = (s.tvLimit || 'fast') === m;
                return (
                  <Button
                    key={m}
                    variant={active ? 'primary' : 'glass'}
                    className="w-full px-3 py-2.5 text-sm [&.is-focused]:scale-[1.03] [&.is-focused]:ring-2 [&.is-focused]:ring-white"
                    onPress={() => {
                      if (!active) setTvModal(m);
                    }}
                  >
                    {active ? '✓ ' : ''}
                    {info.icon} {lang === 'bn' ? info.bn : info.en}
                  </Button>
                );
              })}
            </div>
          </div>
        )}
        <Toggle on={s.introSound} onPress={() => settings.set({ introSound: !s.introSound })} label={t('introSound')} sub={t('introSoundSub')} />
        <Toggle
          on={s.bgMusic}
          onPress={() => settings.set({ bgMusic: !s.bgMusic })}
          label={lang === 'bn' ? 'ব্যাকগ্রাউন্ড থিম মিউজিক' : 'Background Theme Music'}
          sub={
            lang === 'bn'
              ? 'অ্যাপ ব্রাউজ করার সময় হালকা জ্যাজ পিয়ানো মিউজিক বাজবে (মুভি, ট্রেইলার বা লাইভ টিভি চালালে অটো থেমে যাবে)'
              : 'Play soft jazz piano music while browsing (auto-pauses during movies, trailers & Live TV)'
          }
        />
        {s.bgMusic && (
          <div className="space-y-2 pl-1">
            <p className="text-sm text-white/60">{lang === 'bn' ? 'থিম মিউজিক সাউন্ড' : 'Theme Music Volume'}</p>
            <div className="grid max-w-md grid-cols-3 gap-3">
              {(
                [
                  ['low', 'Low', 'হালকা'],
                  ['med', 'Medium', 'মাঝারি'],
                  ['high', 'High', 'বেশি'],
                ] as const
              ).map(([lv, en, bn]) => (
                <Button
                  key={lv}
                  variant={(s.bgMusicVol || 'med') === lv ? 'primary' : 'glass'}
                  className="w-full px-3 py-2.5 text-sm [&.is-focused]:scale-[1.03] [&.is-focused]:ring-2 [&.is-focused]:ring-white"
                  onPress={() => settings.set({ bgMusicVol: lv })}
                >
                  {lang === 'bn' ? bn : en}
                </Button>
              ))}
            </div>
          </div>
        )}
        {pcPlayersSupported() && <PcPlayerPicker bn={lang === 'bn'} />}
        {isAndroid() && (
          <div className="space-y-2 pl-1">
            <p className="text-sm text-white/60">{lang === 'bn' ? 'কোন প্লেয়ারে চলবে' : 'Play videos with'}</p>
            <div className="flex flex-wrap gap-3">
              {PLAYERS.map(([e, en, bn]) => (
                <Button key={e} variant={s.nativePlayer && s.playerEngine === e ? 'primary' : 'glass'} className="text-sm" onPress={() => pickPlayer(e, lang === 'bn' ? bn : en, lang === 'bn')}>
                  {s.nativePlayer && s.playerEngine === e ? '✓ ' : ''}
                  {lang === 'bn' ? bn : en}
                </Button>
              ))}
            </div>
            {(s.playerEngine === 'mx' || s.playerEngine === 'vlcapp') && (
              <p className="text-xs text-white/45">
                {lang === 'bn'
                  ? 'অ্যাপটা ফোন/টিভিতে ইনস্টল থাকতে হবে। না থাকলে জানালার প্লেয়ারে চলবে। Continue watching ঠিকই থাকবে।'
                  : 'The app must be installed. If it isn’t, Janala’s own player is used. Continue watching still works.'}
              </p>
            )}
          </div>
        )}
      </Card>
      <Card>
        <h3 className="text-sm font-semibold uppercase tracking-widest text-white/50">{t('hub')}</h3>
        <div className="flex gap-2">
          <FocusWrap className="min-w-0 flex-1 rounded-2xl">
          <input
            value={hub}
            onChange={(e) => setHub(e.target.value)}
            placeholder="http://192.168.0.10:7777"
            className="w-full rounded-2xl border border-white/10 bg-black/40 px-4 py-3 outline-none focus:border-white/50"
          />
          </FocusWrap>
          <Button variant="glass" onPress={() => settings.set({ hubUrl: hub.trim() })}>
            OK
          </Button>
        </div>
      </Card>
      <Card>
        <h3 className="text-sm font-semibold uppercase tracking-widest text-white/50">{t('about')}</h3>
        <div className="rounded-2xl bg-white/5 p-5 text-sm leading-relaxed text-white/70">
          <p>
            {/* tap the version: what came in this update */}
            <button type="button" onClick={showWhatsNew} className="font-semibold text-white underline decoration-white/30 underline-offset-4">
              Janala {APP_VERSION}
            </button>
            {apk && <> · {lang === 'bn' ? 'অ্যাপ (APK)' : 'app (APK)'} {apk}</>} · free · © Md Shamim Hossain.
          </p>
          <Button variant="glass" className="mt-3 rounded-xl px-4 py-2 text-sm" onPress={() => void runCheck()}>
            {lang === 'bn' ? 'আপডেট আছে কিনা দেখুন' : 'Check for updates'}
          </Button>
          {chk && <UpdateCheckCard state={chk} onClose={() => setChk(null)} />}
          <p className="mt-2">{t('disclaimer')}</p>
          {/* the owner switches devices on with this code (Insights → admin) */}
          <p className="mt-2 text-white/50">
            {lang === 'bn' ? 'ডিভাইস কোড' : 'Device code'}: <span className="select-all font-mono font-semibold tracking-widest text-white/80">{deviceCode()}</span>
          </p>
          <a href="https://github.com/shamim0183/janala" target="_blank" rel="noreferrer" className="mt-4 inline-flex items-center gap-2 rounded-xl bg-white px-4 py-2 font-semibold text-black">
            <Github className="h-4 w-4" /> Star on GitHub <Heart className="h-4 w-4 fill-brand text-brand" />
          </a>
        </div>
      </Card>
      {tvModal && (() => {
        const info = TV_MODES[tvModal];
        return (
          <div
            className="fixed inset-0 z-[95] flex items-center justify-center bg-black/80 p-4 backdrop-blur-sm animate-cardIn"
            onClick={() => setTvModal(null)}
          >
            <Zone
              trap
              focusKey="TV_LIMIT_MODAL"
              className={`jl-modal w-full max-w-md overflow-hidden rounded-3xl border bg-gradient-to-b bg-ink-900 p-6 shadow-2xl transition-all duration-300 ${info.glow}`}
            >
            <div onClick={(e) => e.stopPropagation()}>
              <div className="flex items-center gap-3">
                <div className={`grid h-12 w-12 shrink-0 place-items-center rounded-2xl border text-2xl ${info.pill}`}>
                  {info.icon}
                </div>
                <div className="min-w-0">
                  <div className="text-lg font-black text-white">{lang === 'bn' ? info.bn : info.en}</div>
                  <div className={`mt-1 inline-flex items-center gap-1.5 rounded-full border px-2.5 py-0.5 text-xs font-extrabold ${info.pill}`}>
                    ⏱ {lang === 'bn' ? `আনুমানিক সময়: ${info.timeBn}` : `Estimated time: ${info.timeEn}`}
                  </div>
                </div>
              </div>
              <p className="mt-4 text-sm leading-relaxed text-white/80">
                {lang === 'bn' ? info.descBn : info.descEn}
              </p>
              {tvApplying ? (
                <TvLoadProgress bar={info.bar} bn={lang === 'bn'} onHide={() => setTvModal(null)} />
              ) : (
                <div className="mt-6 flex items-center justify-end gap-2.5">
                  <Button variant="glass" onPress={() => setTvModal(null)}>
                    {lang === 'bn' ? 'বাতিল' : 'Cancel'}
                  </Button>
                  <F
                    autoFocus
                    onPress={() => void applyTvLimit(tvModal)}
                    className={`rounded-full px-5 py-2.5 text-sm font-extrabold shadow-lg transition active:scale-95 ${info.btn} [&.is-focused]:scale-105 [&.is-focused]:!bg-white [&.is-focused]:!text-black [&.is-focused]:ring-4 [&.is-focused]:ring-white/60`}
                  >
                    {lang === 'bn' ? 'চালু করুন ও লোড দিন' : 'Apply & Load Library'}
                  </F>
                </div>
              )}
            </div>
            </Zone>
          </div>
        );
      })()}
    </Zone>
  );
}

/** the "Check for updates" answer: spinner → tick / new version / no internet. Enter, Esc or Back closes it. */
/**
 * Real progress while the TV library loads (#Samsung): which server is being read, titles found so far and the
 * seconds gone, instead of a bar frozen at two thirds. "Continue in background" (and RETURN / a click outside)
 * closes the pop-up; the loading goes on and a toast says when it's done.
 */
function TvLoadProgress({ bar, bn, onHide }: { bar: string; bn: boolean; onHide: () => void }) {
  const scan = useStore((x) => x.scan);
  const servers = useStore((x) => x.servers.filter((v) => v.enabled !== false).length);
  const [t0] = useState(() => Date.now());
  const [sec, setSec] = useState(0);
  const [seen, setSeen] = useState<string[]>([]);
  useEffect(() => {
    const id = setInterval(() => setSec(Math.round((Date.now() - t0) / 1000)), 1000);
    return () => clearInterval(id);
  }, [t0]);
  useEffect(() => {
    if (scan.server) setSeen((l) => (l.includes(scan.server!) ? l : [...l, scan.server!]));
  }, [scan.server]);
  useEffect(() => {
    return guardBack(() => (onHide(), true));
  }, [onHide]);
  const done = Math.max(0, seen.length - (scan.active ? 1 : 0));
  // servers read so far (the one being read counts half); time keeps it moving on a single big server
  const pct = Math.min(96, Math.max(servers ? ((done + (scan.active ? 0.5 : 0)) / servers) * 100 : 0, Math.min(60, sec * 2)));
  return (
    <div className="mt-5 space-y-2.5">
      <div className="h-2 w-full overflow-hidden rounded-full bg-white/10">
        <div className={`h-full rounded-full transition-all duration-700 ${bar}`} style={{ width: `${pct.toFixed(0)}%` }} />
      </div>
      <p className="text-center text-xs font-semibold text-white/75">
        {scan.server
          ? bn
            ? `${scan.server} পড়া হচ্ছে · ${scan.items.toLocaleString()} টাইটেল · ${done}/${servers || '?'} সার্ভার · ${sec} সে`
            : `Reading ${scan.server} · ${scan.items.toLocaleString()} titles · ${done}/${servers || '?'} servers · ${sec}s`
          : bn
            ? `লাইব্রেরি লোড হচ্ছে… ${sec} সে`
            : `Loading library… ${sec}s`}
      </p>
      <div className="flex justify-center pt-1">
        <Button variant="glass" autoFocus onPress={onHide}>
          {bn ? 'পেছনে চলুক, বন্ধ করুন' : 'Continue in background'}
        </Button>
      </div>
    </div>
  );
}

function UpdateCheckCard({ state, onClose }: { state: 'checking' | 'new' | 'latest' | 'offline'; onClose: () => void }) {
  const bn = settings.get().lang !== 'en';
  const L = (en: string, b: string) => (bn ? b : en);
  useEffect(() => {
    if (state === 'checking') return;
    const k = (e: KeyboardEvent) => {
      if (['Enter', 'Escape', 'Backspace', 'GoBack', 'XF86Back'].includes(e.key) || e.keyCode === 10009 || e.keyCode === 461) {
        e.preventDefault();
        e.stopPropagation();
        onClose();
      }
    };
    window.addEventListener('keydown', k, true);
    return () => window.removeEventListener('keydown', k, true);
  }, [state, onClose]);
  const [icon, title, sub] =
    state === 'latest'
      ? [<span key="ok" className="grid h-[4.5rem] w-[4.5rem] animate-popIn place-items-center rounded-full bg-emerald-500/20 text-4xl text-emerald-400">✓</span>, L('You have the newest version', 'সর্বশেষ ভার্সন আছে'), `Janala ${APP_VERSION}`]
      : state === 'new'
        ? [<span key="new" className="grid h-[4.5rem] w-[4.5rem] animate-popIn place-items-center rounded-full bg-brand/20 text-4xl text-brand">↓</span>, L('A new version is out', 'নতুন ভার্সন এসেছে'), L('Take it from the card at the bottom of the screen', 'স্ক্রিনের নিচের কার্ড থেকে নিন')]
        : state === 'offline'
          ? [<span key="off" className="grid h-[4.5rem] w-[4.5rem] animate-popIn place-items-center rounded-full bg-amber-500/20 text-3xl text-amber-400">!</span>, L("Couldn't check", 'এখন দেখা গেল না'), L('Check the internet and try again', 'ইন্টারনেট দেখে আবার চেষ্টা করুন')]
          : [<span key="spin" className="block h-[4.5rem] w-[4.5rem] animate-spin rounded-full border-[6px] border-white/10 border-t-brand" />, L('Checking for updates…', 'আপডেট খোঁজা হচ্ছে…'), `Janala ${APP_VERSION}`];
  return (
    <div className="fixed inset-0 z-[70] grid animate-fadeIn place-items-center bg-black/60 p-4" onClick={state === 'checking' ? undefined : onClose}>
      <div className="w-[min(21rem,100%)] animate-cardIn overflow-hidden rounded-3xl bg-ink-900 shadow-2xl ring-1 ring-white/10" onClick={(e) => e.stopPropagation()}>
        <div className="h-1.5 bg-gradient-to-r from-brand via-amber-400 to-emerald-500" />
        <div className="flex flex-col items-center px-6 pb-6 pt-7 text-center">
          {icon}
          <p className="mt-4 text-lg font-bold">{title}</p>
          <p className="mt-1 text-sm text-white/60">{sub}</p>
          {state === 'checking' ? (
            <div className="mt-5 h-12" />
          ) : (
            <button type="button" autoFocus onClick={onClose} className="mt-5 w-full rounded-xl bg-brand py-3 font-semibold text-white focus:outline-none focus:ring-4 focus:ring-white/60">
              {L('OK', 'ঠিক আছে')}
            </button>
          )}
        </div>
      </div>
    </div>
  );
}
