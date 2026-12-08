import { Github, Heart } from 'lucide-react';
import { useEffect, useState, useSyncExternalStore, type ReactNode } from 'react';
import { PINNABLE_ROWS } from '@janala/core';
import { Button, Chip, F, FocusWrap, Zone } from '../components/ui';
import { t, useLang } from '../lib/i18n';
import { isAndroid, platform } from '../lib/platform';
import { openUrl } from '../lib/native';
import { toast } from '../lib/store';
import { checkNow, nativeLevel, nativeVersion } from '../lib/updater';
import { APP_VERSION } from '../lib/version';
import { showWhatsNew } from '../components/WhatsNew';
import { settings } from '../lib/settings';
import { deviceCode } from '../lib/directory';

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

export function SettingsPage() {
  const lang = useLang();
  const s = useSyncExternalStore(settings.subscribe, settings.get);
  const [hub, setHub] = useState(s.hubUrl);
  const [apk, setApk] = useState<string | null>(null);
  useEffect(() => {
    nativeVersion().then(setApk);
  }, []);
  return (
    <Zone className="mx-auto max-w-2xl space-y-8 px-4 pb-16 pt-6 md:pt-10">
      <h1 className="text-3xl font-black md:text-4xl">{t('settings')}</h1>
      <Card>
        <h3 className="text-sm font-semibold uppercase tracking-widest text-white/50">{t('language')}</h3>
        <div className="flex gap-2">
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
        <div className="flex flex-wrap gap-2">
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
        <div className="rounded-2xl bg-white/5 p-4">
          <p className="font-semibold">{lang === 'bn' ? 'Home-এ সবার ওপরে' : 'Keep on top of Home'}</p>
          <p className="mb-3 text-sm text-white/55">{lang === 'bn' ? 'যে ধরনগুলো বেশি দেখেন, বেছে নিন — Home-এ সবার আগে থাকবে। (যা বেশি দেখেন, জানালা নিজেও সেগুলো ওপরে আনে।)' : 'Pick the kinds you watch most — they stay at the top of Home. (Janala also moves up what you watch most.)'}</p>
          <div className="flex flex-wrap gap-2">
            {PINNABLE_ROWS.filter((r) => !['wrestling', 'shows', '4k'].includes(r.id)).map((r) => {
              const on = (s.pinRows ?? []).includes(r.id);
              return (
                <Button
                  key={r.id}
                  variant={on ? 'primary' : 'glass'}
                  className="text-sm"
                  onPress={() => settings.set({ pinRows: on ? s.pinRows.filter((x) => x !== r.id) : [...(s.pinRows ?? []), r.id] })}
                >
                  {on ? '✓ ' : ''}
                  {lang === 'bn' ? r.bn : r.en}
                </Button>
              );
            })}
          </div>
        </div>
        <Toggle on={s.bgTrailer} onPress={() => settings.set({ bgTrailer: !s.bgTrailer })} label={t('bgTrailer')} sub={t('bgTrailerSub')} />
        <Toggle on={s.introSound} onPress={() => settings.set({ introSound: !s.introSound })} label={t('introSound')} sub={t('introSoundSub')} />
        {isAndroid() && (
          <div className="space-y-2 pl-1">
            <p className="text-sm text-white/60">{lang === 'bn' ? 'কোন প্লেয়ারে চলবে' : 'Play videos with'}</p>
            <div className="flex flex-wrap gap-2">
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
          <Button
            variant="glass"
            className="mt-3 rounded-xl px-4 py-2 text-sm"
            onPress={async () => {
              const bn = settings.get().lang !== 'en';
              toast(bn ? 'আপডেট খোঁজা হচ্ছে…' : 'Checking for updates…');
              const r = await checkNow();
              toast(
                r === 'new'
                  ? bn ? 'নতুন ভার্সন আছে — নিচের কার্ড থেকে নিন' : 'A new version is out — take it from the card below'
                  : r === 'latest'
                    ? bn ? 'সর্বশেষ ভার্সনই আছে' : 'You have the newest version'
                    : bn ? 'এখন দেখা গেল না — ইন্টারনেট দেখে আবার চেষ্টা করুন' : "Couldn't check — try again",
                r === 'offline' ? 'err' : 'ok',
              );
            }}
          >
            {lang === 'bn' ? 'আপডেট আছে কিনা দেখুন' : 'Check for updates'}
          </Button>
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
    </Zone>
  );
}
