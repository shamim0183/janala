/**
 * The player page: buttons, seek bar, audio / subtitle menus, next episode, and the message when a file won't play.
 * The picture itself is Video.tsx. In the Android app this page opens the native player (JanalaVlcActivity.java) instead.
 * কোনো পেজ থেকে ভিডিও চালাতে: setPlayback(), তারপর /play। ←/→ চাপলে কত সেকেন্ড এগোবে: jumpFor। বাটন কতক্ষণ পরে লুকাবে: hideTimer (3500 = ৩.৫ সেকেন্ড)।
 */
import { decodeSubtitle, isSubtitleName, normLang, subLabel, type MediaFile } from '@janala/core';
import { AlertTriangle, ArrowLeft, AudioLines, Captions, Check, ExternalLink, Maximize, Minimize, Pause, Play, RotateCcw, RotateCw, Shuffle } from 'lucide-react';
import { VolumeControl } from './VolumeControl';
import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { setFocus, useFocusable } from '@noriginmedia/norigin-spatial-navigation';
import { Button, F, Zone } from '../../../components/ui';
import { Video, type Track, type Tracks } from './Video';
import { clampLift, loadLift, saveLift, stepLift } from './subLift';
import { applySubStyle, loadSubStyle, saveSubStyle, SUB_COLOR_NAMES, SUB_COLORS, SUB_SIZE_NAMES, SUB_SIZES } from './subStyle';
import { AvMovie, canAvPlay, type VideoLike } from './AvMovie';
import { GestureLayer } from './GestureLayer';
import { SleepButton } from './SleepTimer';
import { holdHealth } from '../../../lib/channelHealth';
import { saveProgress, markWatched } from '../../../lib/engine';
import { tEn as t, useLang } from '../../../lib/i18n';
import { openExternal, playNative } from '../../../lib/native';
import { onlineSubs, type OnlineSub } from '../../../lib/onlineSubs';
import { isAndroid, isTV } from '../../../lib/platform';
import { step, videoFailed } from '../../../lib/problems';
import { settings, SPEEDS } from '../../../lib/settings';
import { whenSleep } from '../../../lib/sleepTimer';
import { toast, useStore, resumeAt } from '../../../lib/store';
import { versions } from '../../../lib/quality';
import { getMySub, saveMySub } from '../../../lib/mySubs';
import { OpenInPlayer } from '../../../components/OpenInPlayer';
import { pcPlayerChosen, pcPlayerForButton, playInPcPlayer, type PcPlayer } from '../../../lib/pcPlayers';


export interface Playback {
  file: MediaFile;
  alternatives: MediaFile[];
  title: string;
  label: string;
  progressKey: string;
  poster?: string;
  imdbId?: string;
  type?: 'movie' | 'series';
  season?: number;
  episode?: number;
  /** the following episode of a series, if there is one */
  next?: () => Playback | null;
}

let current: Playback | null = null;
export function setPlayback(p: Playback) {
  current = p;
}

const langOf = (label: string) => (/english|\beng?\b/i.test(label) ? 'eng' : /বাংলা|bangla|bengali/i.test(label) ? 'ben' : /hindi/i.test(label) ? 'hin' : undefined);

/** how far one press jumps: the longer ← / → is held, the bigger the jump (10 s → 30 s → 1 min → 5 min) */
function jumpFor(held: number, dur: number) {
  const step = held < 4 ? 10 : held < 10 ? 30 : held < 18 ? 60 : 300;
  return Math.min(step, Math.max(10, dur / 20));
}

/**
 * Progress bar the remote can use: ↑ from the buttons lands on it, ← → move a marker (hold = bigger jumps)
 * with the target time shown above it, and the video jumps there when you stop (or press OK).
 * Waiting until you stop means no re-buffering on every single press.
 */
function SeekBar({ pos, dur, onSeek }: { pos: number; dur: number; onSeek: (t: number) => void }) {
  const [target, setTarget] = useState<number | null>(null);
  const targetRef = useRef<number | null>(null);
  const timer = useRef<number>();
  const commit = () => {
    clearTimeout(timer.current);
    if (targetRef.current !== null) onSeek(targetRef.current);
    targetRef.current = null;
    setTarget(null);
  };
  const { ref, focused } = useFocusable({
    onArrowPress: (dir: string, _props: object, details: { pressedKeys?: Record<string, number> }) => {
      if (dir !== 'left' && dir !== 'right') {
        commit();
        return true; // ↑ ↓ leave the bar as usual
      }
      if (!dur) return false;
      const held = details?.pressedKeys?.[dir] ?? 1;
      const from = targetRef.current ?? pos;
      const next = Math.min(Math.max(0, from + (dir === 'left' ? -1 : 1) * jumpFor(held, dur)), Math.max(0, dur - 1));
      targetRef.current = next;
      setTarget(next);
      clearTimeout(timer.current);
      timer.current = window.setTimeout(commit, 900);
      return false;
    },
    onEnterPress: commit,
    onBlur: commit,
  });
  useEffect(() => () => clearTimeout(timer.current), []);
  const pct = (x: number) => (dur ? Math.min(100, (x / dur) * 100) : 0);
  const shown = target ?? pos;
  return (
    <div
      ref={ref}
      className={`relative cursor-pointer py-3 ${focused ? 'is-focused' : ''}`}
      onClick={(e) => {
        const r = e.currentTarget.getBoundingClientRect();
        if (dur && r.width) onSeek(((e.clientX - r.left) / r.width) * dur);
      }}
    >
      <div className={`relative w-full rounded-full bg-white/25 ${focused ? 'h-2.5' : 'h-1.5'}`}>
        <div className="absolute left-0 top-0 h-full rounded-full bg-brand" style={{ width: pct(pos) + '%' }} />
        {target !== null && <div className="absolute top-0 h-full rounded-full bg-white/60" style={{ left: pct(Math.min(pos, target)) + '%', width: Math.abs(pct(target) - pct(pos)) + '%' }} />}
        <div
          className={`absolute top-1/2 rounded-full bg-white shadow ${focused ? 'h-6 w-6' : 'h-3.5 w-3.5'}`}
          style={{ left: pct(shown) + '%', transform: 'translate(-50%, -50%)' }}
        />
      </div>
      {focused && (
        <div className="pointer-events-none absolute bottom-full mb-1 rounded-lg bg-white px-3 py-1.5 text-lg font-bold tabular-nums text-black" style={{ left: pct(shown) + '%', transform: 'translateX(-50%)' }}>
          {fmt(shown)}
          {target !== null && <span className="ml-2 text-sm font-semibold text-black/60">{target >= pos ? '+' : '−'}{fmt(Math.abs(target - pos))}</span>}
        </div>
      )}
    </div>
  );
}

function fmt(s: number) {
  if (!isFinite(s)) return '0:00';
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = Math.floor(s % 60);
  return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(sec).padStart(2, '0');
}

/** audio and subtitles have their own buttons (#120): `part` picks which menu */
function TracksMenu({ tracks, part, lift, onLift, onClose, videoKey }: { tracks: Tracks | null; part: 'audio' | 'subs'; lift: number; onLift: (v: number) => void; onClose: () => void; videoKey?: string }) {
  const lang = 'en' as const; // the player's labels are English (tEn)
  const [st, setSt] = useState(loadSubStyle);
  const style = (s: typeof st) => (setSt(s), saveSubStyle(s));
  // the viewer's own .srt / .ass / .ssa / .vtt (#91): on now, and again next time this video opens
  const loadFile = () => {
    const inp = document.createElement('input');
    inp.type = 'file';
    inp.accept = '.srt,.vtt,.ass,.ssa';
    inp.onchange = async () => {
      const f = inp.files?.[0];
      if (!f || !tracks) return;
      if (!isSubtitleName(f.name)) return toast(t('pickSubFile'), 'err');
      const text = decodeSubtitle(new Uint8Array(await f.arrayBuffer()));
      tracks.addSubFile(subLabel(f.name), text);
      if (videoKey) saveMySub(videoKey, subLabel(f.name), text);
      toast(t('subOn') + ' ' + subLabel(f.name));
    };
    inp.click();
  };
  const subOpts = [{ id: 'off', label: t('off'), on: !tracks?.subs.some((x) => x.on) }, ...(tracks?.subs ?? [])];
  // plain function (not a component): the remote's focus survives re-renders
  // active choice = red with ✓ · remote cursor = white — so you always see both
  const col = (title: string, opts: Track[], pick: (id: string) => void, focusFirst: boolean, empty?: string) => (
    <div className="min-w-[11rem]">
      <div className="mb-2 text-xs font-bold uppercase tracking-wider text-white/50">{title}</div>
      <div className="flex flex-col gap-1">
        {opts.map((o) => (
          <F
            key={o.id}
            autoFocus={focusFirst && o.on}
            onPress={() => pick(o.id)}
            className={`flex items-center gap-2 rounded-xl px-4 py-2.5 text-left text-sm ${o.on ? 'bg-brand font-semibold text-white' : 'text-white/80 hover:bg-white/10'} [&.is-focused]:bg-white [&.is-focused]:text-black`}
          >
            {o.on ? <Check className="h-4 w-4 shrink-0" /> : <span className="h-4 w-4 shrink-0" />}
            <span className="truncate">{o.label}</span>
          </F>
        ))}
        {!opts.length && empty && <p className="max-w-[12rem] px-1 text-xs text-white/50">{empty}</p>}
      </div>
    </div>
  );
  return (
    <Zone trapVertical className="absolute bottom-28 right-4 z-10 flex max-h-[60vh] max-w-[calc(100vw-2rem)] gap-6 overflow-auto rounded-2xl bg-neutral-900/95 p-5 shadow-2xl backdrop-blur animate-popIn md:right-8" >
      {part === 'subs' &&
        col(
          t('subtitle'),
          subOpts,
          (id) => {
            tracks?.setSub(id);
            const picked = tracks?.subs.find((x) => x.id === id);
            settings.set({ subLang: id === 'off' ? 'off' : (picked?.lang ?? settings.get().subLang) });
            // an order is set (#16): the language picked now goes first
            const code = picked ? normLang(picked.lang, picked.label) : '';
            const order = settings.get().subLangs;
            if (code && order.length && order[0] !== code && settings.get().subBlock.indexOf(code) < 0) settings.set({ subLangs: [code, ...order.filter((c) => c !== code)] });
          },
          true,
        )}
      {part === 'audio' && col(t('audio'), (tracks?.audio.length ?? 0) > 1 ? tracks!.audio : [], (id) => tracks!.setAudio(id), true, t('oneAudio'))}
      {part === 'subs' && (
        // subtitle position with the remote (same as pressing and dragging the subtitles on the picture)
        <div className="min-w-[10rem]">
          <div className="mb-2 text-xs font-bold uppercase tracking-wider text-white/50">{t('subPos')}</div>
          <div className="mb-2 text-sm font-semibold">{lift > 0 ? '+' + Math.round(lift * 100) + '%' : t('subBottom')}</div>
          <div className="flex flex-col gap-1">
            <F onPress={() => onLift(stepLift(lift, true))} className="rounded-xl px-4 py-2.5 text-left text-sm text-white/80 hover:bg-white/10 [&.is-focused]:bg-white [&.is-focused]:text-black">
              ▲ {t('subHigher')}
            </F>
            <F onPress={() => onLift(stepLift(lift, false))} className="rounded-xl px-4 py-2.5 text-left text-sm text-white/80 hover:bg-white/10 [&.is-focused]:bg-white [&.is-focused]:text-black">
              ▼ {t('subLower')}
            </F>
            {lift > 0 && (
              <F onPress={() => onLift(0)} className="rounded-xl px-4 py-2.5 text-left text-sm text-white/80 hover:bg-white/10 [&.is-focused]:bg-white [&.is-focused]:text-black">
                {t('subReset')}
              </F>
            )}
          </div>
          {!isTV() && <p className="mt-2 max-w-[11rem] text-xs text-white/50">{t('subDragHint')}</p>}
        </div>
      )}
      {part === 'subs' && (
        // subtitle size and colour (#127), kept for every video
        <div className="min-w-[10rem]">
          <div className="mb-2 text-xs font-bold uppercase tracking-wider text-white/50">{t('subSize')}</div>
          <div className="mb-2 text-sm font-semibold">{SUB_SIZE_NAMES[lang][st.size]}</div>
          <div className="flex flex-col gap-1">
            {st.size < SUB_SIZES.length - 1 && <F onPress={() => style({ ...st, size: st.size + 1 })} className="rounded-xl px-4 py-2.5 text-left text-sm text-white/80 hover:bg-white/10 [&.is-focused]:bg-white [&.is-focused]:text-black">A+ {t('subBigger')}</F>}
            {st.size > 0 && <F onPress={() => style({ ...st, size: st.size - 1 })} className="rounded-xl px-4 py-2.5 text-left text-sm text-white/80 hover:bg-white/10 [&.is-focused]:bg-white [&.is-focused]:text-black">A− {t('subSmaller')}</F>}
          </div>
          <div className="mb-2 mt-3 text-xs font-bold uppercase tracking-wider text-white/50">{t('subColor')}</div>
          <div className="flex flex-col gap-1">
            {SUB_COLORS.map((c, i) => (
              <F key={c} onPress={() => style({ ...st, color: i })} className="flex items-center gap-2 rounded-xl px-4 py-2.5 text-left text-sm text-white/80 hover:bg-white/10 [&.is-focused]:bg-white [&.is-focused]:text-black">
                <span className="h-3 w-3 rounded-full ring-1 ring-white/40" style={{ background: c }} />
                {SUB_COLOR_NAMES[lang][i]} {i === st.color ? '✓' : ''}
              </F>
            ))}
          </div>
        </div>
      )}
      <div className="flex flex-col justify-end gap-2">
        {part === 'subs' && !isTV() && (
          <Button variant="glass" className="text-sm" onPress={loadFile}>
            {t('loadSubtitle')}
          </Button>
        )}
        <p className="max-w-[12rem] text-xs text-white/50">{t('tracksHint')}</p>
        <Button variant="ghost" className="text-sm" onPress={onClose}>
          {t('close')}
        </Button>
      </div>
    </Zone>
  );
}

/** PC: the browser itself is in full screen (F11) — the window covers the whole screen. Phones / TVs
 *  never count (their windows always fill the screen). */
function browserFull(): boolean {
  if (isTV() || !window.matchMedia?.('(hover: hover) and (pointer: fine)').matches) return false;
  return Math.abs(window.innerWidth - screen.width) <= 1 && Math.abs(window.innerHeight - screen.height) <= 1;
}

export function Player() {
  const nav = useNavigate();
  const navRef = useRef(nav);
  navRef.current = nav;
  const pb = current;
  const [file, setFile] = useState<MediaFile | undefined>(pb?.file);
  const [tried, setTried] = useState<string[]>([]);
  const [error, setError] = useState(false);
  const [pos, setPos] = useState(0);
  const [dur, setDur] = useState(0);
  const [playing, setPlaying] = useState(false);
  const [ui, setUi] = useState(true);
  const [menu, setMenu] = useState<false | 'audio' | 'subs'>(false);
  // subtitle position (#120), kept for every video
  const [subLift, setSubLiftState] = useState(loadLift);
  useEffect(() => holdHealth(), []); // the Live TV channel check waits while a video plays
  useEffect(() => applySubStyle(), []); // subtitle size and colour (#127)
  const setSubLift = (v: number, save = true) => {
    setSubLiftState(clampLift(v));
    if (save) saveLift(v);
  };
  const [bright, setBright] = useState(1);
  const [speed, setSpeed] = useState(() => settings.get().defaultSpeed); // Settings → default speed (#148)
  const [fast, setFast] = useState(false); // the picture is held: 2× until let go
  const [speedMenu, setSpeedMenu] = useState(false);
  const [qMenu, setQMenu] = useState(false);
  const [sleepMenu, setSleepMenu] = useState(false);
  /** every version of this video (other qualities / servers), best first */
  const vers = useMemo(() => (pb ? versions(pb.file, pb.alternatives) : []), [pb]);
  const [native, setNative] = useState(false);
  /** PC app: "Continue in VLC" (the chosen player, else the first one found on this computer) */
  const [other, setOther] = useState<PcPlayer | null>(null);
  useEffect(() => {
    void pcPlayerForButton().then(setOther);
  }, []);
  const [tracks, setTracks] = useState<Tracks | null>(null);
  // the viewer's own subtitle for this video (#91), put back once the player is ready
  const mySubFor = useRef('');
  /** which video the current `tracks` belong to (a quality switch remounts the player) */
  const tracksOf = useRef('');
  const onTracks = (tr: Tracks | null) => {
    tracksOf.current = file?.url ?? '';
    setTracks(tr);
  };
  useEffect(() => {
    if (!tracks || !pb || tracksOf.current !== file?.url || mySubFor.current === file?.url) return;
    mySubFor.current = file?.url ?? '';
    const mine = getMySub(pb.progressKey);
    if (mine) tracks.addSubFile(mine.name, mine.text);
  }, [tracks, pb, file?.url]);
  const [online, setOnline] = useState<OnlineSub[]>([]);
  useEffect(() => {
    if (!pb?.imdbId) return;
    let alive = true;
    onlineSubs(pb.imdbId, pb.type ?? 'movie', pb.season, pb.episode).then((l) => alive && setOnline(l));
    return () => {
      alive = false;
    };
  }, [pb?.imdbId, pb?.season, pb?.episode]);
  // a subtitle the viewer added to their own video (My videos) is switched on at once
  const ownFile = !!pb?.progressKey.startsWith('file|local:');
  const allSubs = useMemo(
    () => [...(file?.subs ?? []).map((x) => ({ ...x, lang: ownFile ? 'und' : langOf(x.label) })), ...online],
    [file, online, ownFile],
  );
  const subPref = settings.get().subLang;
  const { subLangs, subBlock } = settings.get();
  // the viewer's subtitle order (#16) when set, else the single choice as before; blocked languages never come on
  const autoSub = ownFile
    ? ['und']
    : subPref === 'off'
      ? []
      : (subLangs.length ? subLangs : subPref === 'auto' ? ['eng', 'ben'] : [subPref, ...(subPref === 'eng' ? [] : ['eng'])]).filter((l) => subBlock.indexOf(l) < 0);
  const clickTimer = useRef<number>();
  const [full, setFull] = useState(false);
  const [flash, setFlash] = useState<{ id: number; playing: boolean } | null>(null);
  const v = useRef<HTMLVideoElement | null>(null);
  const hideTimer = useRef<number>();
  /** is the control bar visible right now? (read inside the key handler) */
  const barShownRef = useRef(true);
  /** how long ← / → has been held (for bigger jumps) */
  const heldRef = useRef(0);
  barShownRef.current = ui || !playing || !!menu || speedMenu || qMenu || sleepMenu;
  const startAt = useRef(pb ? resumeAt(useStore.getState().progress[pb.progressKey]) : 0);
  const last = useRef<{ pos: number; dur: number } | null>(null);
  /** another episode comes after this one */
  const more = useRef(false);
  useEffect(() => void (more.current = !!pb?.next?.()), [pb]);

  // Remember where you stopped: every 5 s, when paused, and the moment you leave the player.
  useEffect(() => {
    if (!pb) return;
    const save = (flush = false) => {
      const l = last.current;
      if (l && l.pos > 3) saveProgress(pb.progressKey, { pos: l.pos, dur: l.dur, at: Date.now(), label: pb.label, more: more.current }, flush);
    };
    const id = window.setInterval(save, 5000);
    const onHide = () => save(true);
    window.addEventListener('pagehide', onHide);
    document.addEventListener('visibilitychange', onHide);
    return () => {
      save(true);
      clearInterval(id);
      window.removeEventListener('pagehide', onHide);
      document.removeEventListener('visibilitychange', onHide);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // sleep timer: leaving the player saves the place and lets the screen go dark (the Android player closes itself)
  useEffect(() => (native ? undefined : whenSleep(() => navRef.current(-1))), [native]);

  const poke = useCallback(() => {
    setUi(true);
    clearTimeout(hideTimer.current);
    hideTimer.current = window.setTimeout(() => setUi(false), 3500);
  }, []);

  useEffect(() => {
    if (!pb) {
      nav('/', { replace: true });
      return;
    }
    if (pb.file.format === 'web') {
      openExternal(pb.file.url, pb.title).then(() => nav(-1));
    } else if (pcPlayerChosen()) {
      // PC app: VLC / PotPlayer / MPC … chosen in Settings — that player plays it, from where it was left
      setNative(true);
      playInPcPlayer({ url: pb.file.url, title: pb.label || pb.title, startSec: startAt.current }).then((r) => {
        const bn = settings.get().lang === 'bn';
        if (r.ok) {
          toast(bn ? `${r.name}-এ খোলা হয়েছে` : `Opened in ${r.name}`);
          nav(-1);
        } else {
          toast(
            r.reason === 'missing'
              ? bn ? 'Settings-এ বাছা প্লেয়ারটা এই কম্পিউটারে নেই — জানালাতেই চালানো হচ্ছে' : 'The player chosen in Settings is not on this computer — playing in Janala'
              : bn ? 'প্লেয়ারটা চালু হলো না — জানালাতেই চালানো হচ্ছে' : 'That player did not start — playing in Janala',
            'err',
          );
          setNative(false);
        }
      });
    } else if (isAndroid() && (settings.get().nativePlayer !== false || /^(?:content|file):\/\//i.test(pb.file.url))) {
      // Android phone / TV: Janala's own ExoPlayer — plays MKV/HEVC, audio/subtitles, and content:// offline files
      // (WebView rejects content:// / file:// with "Media load rejected by URL safety check")
      const isAndroidLocalUri = (u: string) => /^(?:content|file):\/\//i.test(u);
      setNative(true);
      const withOnline = pb.imdbId ? Promise.race([onlineSubs(pb.imdbId, pb.type ?? 'movie', pb.season, pb.episode), new Promise<OnlineSub[]>((ok) => setTimeout(() => ok([]), 4000))]) : Promise.resolve([] as OnlineSub[]);
      const triedNative = new Set<string>();
      const hostOf = (u: string) => { try { return new URL(u).host.toLowerCase(); } catch { return ''; } };
      const run = (p: Playback, extra: OnlineSub[], from: number, engine = settings.get().playerEngine): Promise<void> =>
        playNative({
          url: p.file.url,
          force: isAndroidLocalUri(p.file.url),
          key: p.progressKey,
          title: p.label || p.title,
          // language order / blocked languages (#16); subtitles only when they aren't switched off
          audioLangs: settings.get().audioLangs.join(','),
          audioBlock: settings.get().audioBlock.join(','),
          subLangs: settings.get().subLang === 'off' ? '' : settings.get().subLangs.join(','),
          subBlock: settings.get().subBlock.join(','),
          startSec: from,
          speed: settings.get().defaultSpeed,
          brightness: settings.get().defaultBrightness,
          engine,
          subs: [...(p.file.subs ?? []), ...extra],
          hasNext: !!p.next?.(),
          lang: 'en',
          // the player's "Quality" button lists every version; a pick comes back as "quality:N"
          qualities: versions(p.file, p.alternatives).map((x) => x.label),
          qualityCur: Math.max(0, versions(p.file, p.alternatives).findIndex((x) => x.file.url === p.file.url)),
        }).then((r) => {
          if (!r) {
            if (isAndroidLocalUri(p.file.url)) {
              setError(true);
              return;
            }
            return setNative(false); // plugin missing (old APK) → web player
          }
          if (r.reason === 'missing') {
            // the chosen player app isn't on this device → Janala's own player this time
            toast('MX Player / VLC is not installed — playing in Janala', 'err');
            return run(p, extra, from, 'vlc');
          }
          // played to the end (or "Next Ep." near the end) → fully watched; otherwise remember where it stopped
          if (r.reason === 'ended' || (r.duration > 0 && r.position > 0 && (r.position >= r.duration * 0.92 || r.duration - r.position <= 180))) markWatched(p.progressKey, r.position, r.duration, p.label, !!p.next?.());
          else if (r.position > 3) saveProgress(p.progressKey, { pos: r.position, dur: r.duration, at: Date.now(), label: p.label, more: !!p.next?.() }, true);
          // another video was started while this one was in the PiP window: its spot is saved, the new one owns the screen
          if (r.reason === 'replaced') return;
          // another quality picked inside the player → reopen that version from the same moment
          const qm = /^quality:(\d+)$/.exec(r.reason ?? '');
          const pick = qm ? versions(p.file, p.alternatives)[+qm[1]] : undefined;
          if (pick && pick.file.url !== p.file.url) {
            const all = versions(p.file, p.alternatives);
            const np: Playback = { ...p, file: pick.file, alternatives: all.filter((x) => x.file.url !== pick.file.url).map((x) => x.file) };
            setPlayback(np);
            return run(np, extra, r.position || from, engine);
          }
          // subtitle size / colour changed: the player reopens this video from the same moment (#127)
          if (r.reason === 'reopen') return run(p, extra, r.position || from, engine);
          // "Next Ep." button or the episode ended → straight into the next one
          const n = r.reason === 'next' ? p.next?.() : null;
          if (n) {
            triedNative.clear();
            setPlayback(n);
            return (n.imdbId ? onlineSubs(n.imdbId, n.type ?? 'series', n.season, n.episode).catch(() => [] as OnlineSub[]) : Promise.resolve([] as OnlineSub[])).then((x) => run(n, x, 0));
          }
          // BDIX server error (e.g. ERROR_CODE_IO_BAD_HTTP_STATUS): auto-try another server/copy before failing
          if (r.reason.startsWith('error')) {
            triedNative.add(p.file.url);
            const all = versions(p.file, p.alternatives);
            const untried = all.filter((x) => !triedNative.has(x.file.url));
            const failedHost = hostOf(p.file.url);
            const nextCopy = untried.find((x) => failedHost && hostOf(x.file.url) !== failedHost) ?? untried[0];
            if (nextCopy) {
              step('copy failed');
              toast(settings.get().lang === 'en' ? 'Trying another copy…' : 'অন্য কপি চালানোর চেষ্টা হচ্ছে…');
              const np: Playback = { ...p, file: nextCopy.file, alternatives: all.filter((x) => x.file.url !== nextCopy.file.url).map((x) => x.file) };
              setPlayback(np);
              return run(np, extra, r.position > 3 ? r.position : from, engine);
            }
          }
          return done(r, p, extra, engine);
        });
      const done = (r: { position: number; duration: number; reason: string }, p: Playback, extra: OnlineSub[], engine: 'vlc' | 'exo' | 'mx' | 'vlcapp' | 'ask') => {
        if (r.reason === 'unseekable') {
          if (isAndroidLocalUri(p.file.url)) {
            // Android WebView blocks content:// / file:// URLs; retry with libVLC instead of web player
            if (engine !== 'vlc') return run(p, extra, r.position, 'vlc');
            setError(true);
            return;
          }
          // ExoPlayer can't seek this file — continue in the web player at the same spot
          startAt.current = r.position;
          return setNative(false);
        }
        if (r.reason.startsWith('error')) {
          videoFailed(r.reason, p.file.url, 'android ' + settings.get().playerEngine, r.position > 3);
          setError(true);
        }
        else nav(-1);
      };
      withOnline.then((extra) => run(pb, extra, startAt.current));
    }
    poke();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const toggleFull = useCallback(() => {
    const d = document as Document & { webkitFullscreenElement?: Element; webkitExitFullscreen?: () => void };
    const root = document.documentElement as HTMLElement & { webkitRequestFullscreen?: () => void };
    if (document.fullscreenElement || d.webkitFullscreenElement) (document.exitFullscreen?.() ?? d.webkitExitFullscreen?.());
    // the browser's own full screen (F11): a page can't leave it — say how
    else if (browserFull()) toast(settings.get().lang === 'en' ? 'Press F11 on the keyboard to leave full screen' : 'পুরো স্ক্রিন থেকে বের হতে কি-বোর্ডে F11 চাপুন');
    else (root.requestFullscreen?.() ?? root.webkitRequestFullscreen?.())?.catch?.(() => {});
  }, []);
  useEffect(() => {
    const on = () => setFull(!!(document.fullscreenElement || (document as Document & { webkitFullscreenElement?: Element }).webkitFullscreenElement) || browserFull());
    on();
    document.addEventListener('fullscreenchange', on);
    document.addEventListener('webkitfullscreenchange', on);
    window.addEventListener('resize', on);
    return () => {
      document.removeEventListener('fullscreenchange', on);
      document.removeEventListener('webkitfullscreenchange', on);
      window.removeEventListener('resize', on);
      if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
    };
  }, []);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      const el = v.current;
      if (!el) return;
      // controls on screen → ← → move between the buttons (subtitles, audio, VLC …) like everywhere else;
      // controls hidden → ← → jump 10 s (the remote's ⏪ ⏩ keys always jump)
      const barShown = barShownRef.current;
      poke();
      const k = e.key;
      const c = e.keyCode;
      if (barShown && (k === 'ArrowLeft' || k === 'ArrowRight' || c === 37 || c === 39)) return;
      const isJump = k === 'ArrowLeft' || k === 'ArrowRight' || c === 412 || c === 417;
      heldRef.current = isJump && e.repeat ? heldRef.current + 1 : 0;
      const jump = jumpFor(heldRef.current, el.duration || 0);
      if (k === 'ArrowLeft' || c === 412) el.currentTime = Math.max(0, el.currentTime - jump);
      else if (k === 'ArrowRight' || c === 417) el.currentTime = Math.min(el.duration || 1e9, el.currentTime + jump);
      else if (k === ' ' || k === 'MediaPlayPause' || c === 10252 || c === 179) el.paused ? el.play() : el.pause();
      else if ((k === 'f' || k === 'F') && !e.ctrlKey) toggleFull();
      else if (k === '>' || k === '.') setSpeed((x) => Math.min(2, Math.round((x + 0.25) * 4) / 4));
      else if (k === '<' || k === ',') setSpeed((x) => Math.max(0.5, Math.round((x - 0.25) * 4) / 4));
      else if (c === 415 || k === 'MediaPlay') el.play();
      else if (c === 19 || k === 'MediaPause') el.pause();
      else return;
      e.preventDefault();
      e.stopPropagation();
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [poke, toggleFull]);

  // a file from this device (My videos): no other copies to fall back to; the browser either plays it or
  // can't (HEVC on some PCs, AC3 / DTS sound) → say so plainly and point to Janala Next, which plays them
  const isLocal = !!pb?.progressKey.startsWith('file|local:');
  const [noSound, setNoSound] = useState(false);
  useEffect(() => {
    if (!isLocal || native || !playing) return;
    const id = window.setTimeout(() => {
      const el = v.current as (HTMLVideoElement & { webkitAudioDecodedByteCount?: number; mozHasAudio?: boolean }) | null;
      if (!el || el.paused || el.muted) return;
      const decoded = el.webkitAudioDecodedByteCount;
      if (decoded === 0 || el.mozHasAudio === false) setNoSound(true);
    }, 6000);
    return () => clearTimeout(id);
  }, [isLocal, native, playing]);

  if (!pb || !file) return null;
  if (native && !error) return <div className="fixed inset-0 z-50 bg-black" />;

  const webHostOf = (u: string) => {
    try {
      return new URL(u).host.toLowerCase();
    } catch {
      return '';
    }
  };
  const isBrowserFriendly = (f: MediaFile) => f.format === 'hls' || /\.(mp4|m4v|webm|m3u8)(?:[?#]|$)/i.test(f.url);
  const pickWebNext = (why: string) => {
    const untried = pb.alternatives.filter((f) => f.url !== file.url && !tried.includes(f.url));
    if (!untried.length) return undefined;
    const failedHost = webHostOf(file.url);
    const preferMp4 = /format|demuxer|pipeline|codec|decode/i.test(why) || /\.(mkv|avi|ts)(?:[?#]|$)/i.test(file.url);
    // Avoid failing 10+ times on incompatible MKVs on the same server: prefer MP4/HLS and another server first.
    if (preferMp4) {
      return (
        untried.find((f) => isBrowserFriendly(f) && failedHost && webHostOf(f.url) !== failedHost) ??
        untried.find((f) => isBrowserFriendly(f)) ??
        untried.find((f) => failedHost && webHostOf(f.url) !== failedHost) ??
        untried[0]
      );
    }
    return untried.find((f) => failedHost && webHostOf(f.url) !== failedHost) ?? untried[0];
  };
  const next = pickWebNext('');
  const failover = (why = '') => {
    step('copy failed');
    const chosen = why ? pickWebNext(why) : next;
    if (chosen) {
      if ((last.current?.pos ?? 0) > 3) startAt.current = last.current!.pos;
      setTried([...tried, file.url]);
      setFile(chosen);
      setError(false);
    } else {
      if (!error) videoFailed(why, file.url, isTV() && canAvPlay() ? 'samsung' : 'web', (last.current?.pos ?? 0) > startAt.current + 3);
      setError(true);
    }
  };

  // Samsung TV: the TV's own hardware player (MKV / HEVC / AC3 play, nothing heavy on the page)
  const useAv = isTV() && canAvPlay();

  return (
    <div className={`fixed inset-0 z-50 ${useAv ? 'avplay-host bg-transparent' : 'bg-black'}`} onMouseMove={poke} onClick={poke}>
      {useAv ? (
        <AvMovie
          ref={v as unknown as React.Ref<VideoLike>}
          key={file.url}
          src={file.url}
          startAt={startAt.current}
          subs={allSubs}
          autoSub={autoSub}
          onTracks={onTracks}
          subLift={subLift}
          onError={failover}
          onEnded={() => {
            // reached the end: saved as fully watched when the player closes
            if (last.current) last.current = { pos: last.current.dur, dur: last.current.dur };
            nav(-1);
          }}
          onState={(p) => {
            setPlaying(p);
            setFlash({ id: Date.now(), playing: p });
            if (!p && last.current && pb) saveProgress(pb.progressKey, { ...last.current, at: Date.now(), label: pb.label, more: more.current });
          }}
          onTime={(p, d) => {
            setPos(p);
            setDur(d);
            if (d && p > 0) last.current = { pos: p, dur: d };
          }}
        />
      ) : (
      <Video
        ref={v}
        key={file.url}
        src={file.url}
        hls={file.format === 'hls'}
        startAt={startAt.current}
        poster={pb.poster}
        className="h-full w-full bg-black object-contain"
        style={bright !== 1 ? { filter: `brightness(${bright})` } : undefined}
        rate={fast ? 2 : speed}
        subs={allSubs}
        autoSub={autoSub}
        onTracks={onTracks}
        subLift={subLift}
        onError={failover}
        onState={(p) => {
          setPlaying(p);
          setFlash({ id: Date.now(), playing: p });
          if (!p && last.current && pb) saveProgress(pb.progressKey, { ...last.current, at: Date.now(), label: pb.label, more: more.current });
        }}
        onTime={(p, d) => {
          setPos(p);
          setDur(d);
          if (d && p > 0) last.current = { pos: p, dur: d };
        }}
      />
      )}

      {/* tap / swipe / double-tap gestures (mouse: click = play-pause, double-click = fullscreen) */}
      <GestureLayer
        video={v}
        uiVisible={ui}
        onShowUi={() => (menu ? setMenu(false) : poke())}
        onToggleFull={toggleFull}
        brightness={bright}
        onBrightness={setBright}
        subLift={subLift}
        onSubLift={(v, done) => {
          setSubLift(v, done);
          if (done) toast(t('subSaved'));
        }}
        onSubDragStart={() => toast(t('subDragNow'))}
        onFast={useAv ? undefined : setFast}
      />

      {noSound && !error && (
        <Zone className="absolute inset-x-0 top-16 z-20 mx-auto w-fit max-w-[92vw] rounded-2xl bg-black/85 px-4 py-3 text-sm ring-1 ring-white/15">
          <LocalCodecHelp compact onBack={() => setNoSound(false)} />
        </Zone>
      )}
      {flash && !error && (
        <div key={flash.id} className="pointer-events-none absolute inset-0 grid place-items-center">
          <div className="grid h-24 w-24 place-items-center rounded-full bg-black/50 backdrop-blur" style={{ animation: 'popIn .35s ease-out both, fadeOut .5s ease-in .45s forwards' }}>
            {flash.playing ? <Play className="h-10 w-10 fill-white" /> : <Pause className="h-10 w-10 fill-white" />}
          </div>
        </div>
      )}

      {error && isLocal && (
        <Zone className="absolute inset-0 grid place-items-center bg-black/85 p-6 text-center">
          <LocalCodecHelp onBack={() => nav(-1)} />
        </Zone>
      )}
      {error && !isLocal && (
        <Zone className="absolute inset-0 grid place-items-center bg-black/85 p-6 text-center">
          <div className="max-w-md animate-fadeUp">
            <AlertTriangle className="mx-auto h-12 w-12 text-amber-400" />
            <h2 className="mt-4 text-2xl font-bold">{t('playError')}</h2>
            <p className="mt-2 text-white/60">HEVC / MKV / AC3 — {t('openExternal')}</p>
            <div className="mt-6 flex flex-col gap-3">
              <OpenInPlayer autoFocus url={file.url} title={pb.label || pb.title} startSec={last.current?.pos || startAt.current} onOpened={() => nav(-1)} />
              <Button variant="glass" onPress={() => nav(-1)}>
                {t('back')}
              </Button>
            </div>
          </div>
        </Zone>
      )}

      {!error && (
        <div className={`pointer-events-none absolute inset-0 flex flex-col justify-between transition-opacity duration-300 ${ui || !playing || menu || speedMenu || qMenu || sleepMenu ? 'opacity-100 [&>*]:pointer-events-auto' : 'opacity-0'}`}>
          <Zone className="flex items-center gap-3 bg-gradient-to-b from-black/80 to-transparent p-4 md:p-8">
            <Button variant="ghost" icon={<ArrowLeft className="h-6 w-6" />} onPress={() => nav(-1)} className="px-3" />
            <div className="min-w-0">
              <div className="truncate text-lg font-bold md:text-2xl">{pb.title}</div>
              <div className="truncate text-sm text-white/60">{pb.label}</div>
            </div>
            <SleepButton onOpen={setSleepMenu} className="ml-auto shrink-0" />
          </Zone>
          {/* the shaded strip lets presses through to the picture (only its seek bar and buttons catch them), so the
              subtitles under it can be pressed and dragged (#120) */}
          <Zone className="!pointer-events-none bg-gradient-to-t from-black/90 to-transparent p-4 pb-6 md:p-8 [&>*]:pointer-events-auto">
            <SeekBar pos={pos} dur={dur} onSeek={(x) => v.current && (v.current.currentTime = x)} />
            {/* phones: the option buttons go to a second line instead of off the right edge (#120) */}
            <div className="mt-3 flex flex-wrap items-center gap-2 lg:flex-nowrap !pointer-events-none [&>*]:pointer-events-auto">
              <Button variant="ghost" className="px-3" icon={<RotateCcw className="h-6 w-6" />} onPress={() => v.current && (v.current.currentTime -= 10)} />
              <Button
                autoFocus
                variant="primary"
                className="h-14 w-14 rounded-full p-0"
                icon={playing ? <Pause className="h-7 w-7 fill-current" /> : <Play className="h-7 w-7 fill-current" />}
                onPress={() => (v.current?.paused ? v.current.play() : v.current?.pause())}
              />
              <Button variant="ghost" className="px-3" icon={<RotateCw className="h-6 w-6" />} onPress={() => v.current && (v.current.currentTime += 10)} />
              <span className="ml-2 whitespace-nowrap text-sm tabular-nums text-white/80">
                {fmt(pos)} / {fmt(dur)}
              </span>
              {!useAv && <VolumeControl videoRef={v} className="ml-2" />}
              <div className="ml-auto flex flex-wrap justify-end gap-2 lg:flex-nowrap">
                {/* the TV's hardware player has no in-between speeds */}
                {!useAv && <div className="relative">
                  <Button variant="glass" onPress={() => setSpeedMenu((x) => !x)} className="min-w-[3.5rem] text-sm font-bold tabular-nums">
                    {speed}×
                  </Button>
                  {speedMenu && (
                    <Zone trapVertical className="absolute bottom-14 left-1/2 z-20 flex -translate-x-1/2 flex-col gap-1 rounded-2xl bg-neutral-900/95 p-2 shadow-2xl backdrop-blur animate-popIn">
                      {SPEEDS.map((x) => (
                        <Button key={x} variant={x === speed ? 'primary' : 'ghost'} className="justify-center px-5 text-sm tabular-nums" onPress={() => (setSpeed(x), setSpeedMenu(false))}>
                          {x}×
                        </Button>
                      ))}
                    </Zone>
                  )}
                </div>}
                {/* Quality: every version of this video; switching keeps the moment you were at */}
                <div className="relative">
                  <Button focusKey="QUALITY_BTN" variant="glass" onPress={() => (setQMenu((x) => !x), setSpeedMenu(false), setMenu(false))} className="min-w-[3.5rem] text-sm font-bold">
                    <span className="mr-1 rounded border border-current px-1 text-[0.65rem] leading-tight">HD</span>
                    {vers.find((x) => x.file.url === file.url)?.quality ?? t('quality')}
                  </Button>
                  {qMenu && (
                    <Zone trapVertical className="absolute bottom-14 right-0 z-20 flex max-h-[60vh] w-[19rem] max-w-[86vw] flex-col overflow-auto rounded-2xl bg-neutral-900/95 p-2 shadow-2xl backdrop-blur animate-popIn">
                      <div className="px-3 pb-1 pt-1 text-xs font-semibold uppercase tracking-widest text-white/50">{t('quality')}</div>
                      {vers.map((x) => {
                        const on = x.file.url === file.url;
                        return (
                          <Button
                            key={x.file.url}
                            autoFocus={on}
                            variant={on ? 'primary' : 'ghost'}
                            className="mb-1 !justify-start px-3 text-left text-sm"
                            onPress={() => {
                              setQMenu(false);
                              setTimeout(() => setFocus('QUALITY_BTN'), 0);
                              if (on) return;
                              startAt.current = last.current?.pos ?? pos;
                              setTried([]);
                              setError(false);
                              setFile(x.file);
                            }}
                          >
                            {on && <Check className="mr-2 h-4 w-4 shrink-0" />}
                            <span className="truncate">{x.label}</span>
                          </Button>
                        );
                      })}
                      {vers.length <= 1 && <p className="px-3 py-2 text-sm text-white/55">{t('oneQuality')}</p>}
                    </Zone>
                  )}
                </div>
                <Button focusKey="AUDIO_BTN" variant="glass" icon={<AudioLines className="h-5 w-5" />} onPress={() => setMenu((m) => (m === 'audio' ? false : 'audio'))} className="text-sm">
                  <span className="hidden md:inline">{t('audio')}</span>
                </Button>
                <Button focusKey="TRACKS_BTN" variant="glass" icon={<Captions className="h-5 w-5" />} onPress={() => setMenu((m) => (m === 'subs' ? false : 'subs'))} className="text-sm">
                  <span className="hidden md:inline">{t('subtitle')}</span>
                </Button>
                {next && <Button variant="glass" icon={<Shuffle className="h-4 w-4" />} onPress={failover} className="hidden text-sm sm:inline-flex">{t('tryNext')}</Button>}
                {other ? (
                  <Button
                    variant="glass"
                    icon={<ExternalLink className="h-4 w-4" />}
                    onPress={() => {
                      // PC app: carry on in that player from this moment
                      const at = v.current?.currentTime ?? 0;
                      playInPcPlayer({ url: file.url, title: pb.label || pb.title, startSec: at, player: other.id }).then((r) => {
                        const bn = settings.get().lang === 'bn';
                        if (r.ok) {
                          v.current?.pause();
                          if (at > 3) saveProgress(pb.progressKey, { pos: at, dur: v.current?.duration || 0, at: Date.now(), label: pb.label, more: more.current }, true);
                          toast(bn ? `${r.name}-এ খোলা হয়েছে` : `Opened in ${r.name}`);
                          nav(-1);
                        } else toast(bn ? 'প্লেয়ারটা চালু হলো না' : 'That player did not start', 'err');
                      });
                    }}
                    className="text-sm"
                  >
                    <span className="hidden sm:inline">{other.name}</span>
                  </Button>
                ) : (
                  <Button variant="glass" icon={<ExternalLink className="h-4 w-4" />} onPress={() => openExternal(file.url, pb.title)} className="text-sm">
                    <span className="hidden sm:inline">VLC / MX</span>
                  </Button>
                )}
                {/* a TV app already fills the screen; the browser's full-screen mode doesn't work there */}
                {!isTV() && <Button variant="glass" className="px-3" icon={full ? <Minimize className="h-5 w-5" /> : <Maximize className="h-5 w-5" />} onPress={toggleFull} />}
              </div>
            </div>
          </Zone>
          {menu && (
            <TracksMenu
              key={menu}
              tracks={tracks}
              part={menu}
              videoKey={pb.progressKey}
              lift={subLift}
              onLift={setSubLift}
              onClose={() => {
                const back = menu === 'audio' ? 'AUDIO_BTN' : 'TRACKS_BTN';
                setMenu(false);
                setTimeout(() => setFocus(back), 0);
              }}
            />
          )}
        </div>
      )}
    </div>
  );
}

const NEXT_PC = 'https://github.com/shamim0183/janala/releases/download/next-beta/Janala-Next-Windows.zip';

/** this browser can't play a file of the viewer's (or plays it without sound): what to do instead */
function LocalCodecHelp({ onBack, compact }: { onBack: () => void; compact?: boolean }) {
  const bn = useLang() === 'bn';
  const L = (en: string, b: string) => (bn ? b : en);
  if (compact)
    return (
      <div className="flex flex-wrap items-center gap-3">
        <span>
          🔇 {L('No sound? This file’s sound (AC3 / DTS) doesn’t play in a browser.', 'শব্দ নেই? এই ফাইলের সাউন্ড (AC3 / DTS) browser-এ চলে না।')}
        </span>
        <Button className="text-sm" onPress={() => openExternal(NEXT_PC)}>
          {L('Get Janala Next for PC', 'PC-র জন্য Janala Next নিন')}
        </Button>
        <Button variant="glass" className="text-sm" onPress={onBack}>
          {L('OK', 'ঠিক আছে')}
        </Button>
      </div>
    );
  return (
    <div className="max-w-md animate-fadeUp">
      <AlertTriangle className="mx-auto h-12 w-12 text-amber-400" />
      <h2 className="mt-4 text-2xl font-bold">{L('This file doesn’t play here', 'এই ফাইলটা এখানে চলছে না')}</h2>
      <p className="mt-2 text-white/60">
        {L(
          'Browsers can’t play some videos (HEVC / x265 on some PCs, AC3 / DTS sound). Janala Next plays all of them, like VLC.',
          'কিছু ভিডিও browser-এ চলে না (কিছু PC-তে HEVC / x265, AC3 / DTS সাউন্ড)। Janala Next সবগুলোই চালায়, VLC-র মতো।',
        )}
      </p>
      <div className="mt-6 flex flex-col gap-3">
        <Button autoFocus icon={<ExternalLink className="h-5 w-5" />} onPress={() => openExternal(NEXT_PC)}>
          {L('Get Janala Next for PC', 'PC-র জন্য Janala Next নিন')}
        </Button>
        <Button variant="glass" onPress={onBack}>
          {t('back')}
        </Button>
      </div>
    </div>
  );
}
