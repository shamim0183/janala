import type { MediaFile } from '@janala/core';
import { AlertTriangle, ArrowLeft, Captions, ExternalLink, Maximize, Minimize, Pause, Play, RotateCcw, RotateCw, Shuffle } from 'lucide-react';
import { useCallback, useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { Button, Zone } from '../components/ui';
import { Video } from '../components/Video';
import { saveProgress } from '../lib/engine';
import { t } from '../lib/i18n';
import { openExternal } from '../lib/native';
import { settings } from '../lib/settings';
import { useStore } from '../lib/store';

export interface Playback {
  file: MediaFile;
  alternatives: MediaFile[];
  title: string;
  label: string;
  progressKey: string;
  poster?: string;
}

let current: Playback | null = null;
export function setPlayback(p: Playback) {
  current = p;
}

function fmt(s: number) {
  if (!isFinite(s)) return '0:00';
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = Math.floor(s % 60);
  return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(sec).padStart(2, '0');
}

/** SRT → WebVTT so a subtitle file picked from the PC/phone can be shown. */
function srtToVtt(srt: string) {
  return 'WEBVTT\n\n' + srt.replace(/\r/g, '').replace(/(\d\d:\d\d:\d\d),(\d\d\d)/g, '$1.$2');
}

type Opt = { id: string; label: string; on: boolean };
// audioTracks exists on Safari / TV webviews and Chromium with media features enabled
type AT = { length: number; [i: number]: { label: string; language: string; enabled: boolean } };

function TracksMenu({ video, onClose }: { video: HTMLVideoElement; onClose: () => void }) {
  const [, force] = useState(0);
  const audio = (video as unknown as { audioTracks?: AT }).audioTracks;
  const audioOpts: Opt[] = [];
  if (audio) for (let i = 0; i < audio.length; i++) audioOpts.push({ id: String(i), label: audio[i].label || audio[i].language || `${t('audio')} ${i + 1}`, on: audio[i].enabled });
  const subs = Array.from(video.textTracks).filter((x) => x.kind === 'subtitles' || x.kind === 'captions');
  const subOpts: Opt[] = [
    { id: 'off', label: t('off'), on: subs.every((x) => x.mode !== 'showing') },
    ...subs.map((x, i) => ({ id: String(i), label: x.label || x.language || `${t('subtitle')} ${i + 1}`, on: x.mode === 'showing' })),
  ];
  const pickSub = (id: string) => {
    subs.forEach((x, i) => (x.mode = String(i) === id ? 'showing' : 'disabled'));
    force((n) => n + 1);
  };
  const pickAudio = (id: string) => {
    if (!audio) return;
    for (let i = 0; i < audio.length; i++) audio[i].enabled = String(i) === id;
    force((n) => n + 1);
  };
  const loadFile = () => {
    const inp = document.createElement('input');
    inp.type = 'file';
    inp.accept = '.srt,.vtt';
    inp.onchange = async () => {
      const f = inp.files?.[0];
      if (!f) return;
      let txt = await f.text();
      if (!/^WEBVTT/.test(txt.trimStart())) txt = srtToVtt(txt);
      const tr = document.createElement('track');
      tr.kind = 'subtitles';
      tr.label = f.name.replace(/\.(srt|vtt)$/i, '');
      tr.src = URL.createObjectURL(new Blob([txt], { type: 'text/vtt' }));
      video.appendChild(tr);
      tr.addEventListener('load', () => force((n) => n + 1));
      setTimeout(() => pickSub(String(Array.from(video.textTracks).filter((x) => x.kind === 'subtitles' || x.kind === 'captions').length - 1)), 50);
    };
    inp.click();
  };
  const Col = ({ title, opts, pick }: { title: string; opts: Opt[]; pick: (id: string) => void }) => (
    <div className="min-w-[10rem]">
      <div className="mb-2 text-xs font-bold uppercase tracking-wider text-white/50">{title}</div>
      <div className="flex flex-col gap-1">
        {opts.map((o) => (
          <Button key={o.id} variant={o.on ? 'primary' : 'ghost'} className="justify-start text-sm" onPress={() => pick(o.id)}>
            {o.label}
          </Button>
        ))}
      </div>
    </div>
  );
  return (
    <Zone trapVertical className="absolute bottom-28 right-4 z-10 flex max-h-[60vh] gap-6 overflow-auto rounded-2xl bg-neutral-900/95 p-5 shadow-2xl backdrop-blur animate-popIn md:right-8">
      <Col title={t('subtitle')} opts={subOpts} pick={pickSub} />
      {audioOpts.length > 1 && <Col title={t('audio')} opts={audioOpts} pick={pickAudio} />}
      <div className="flex flex-col justify-end gap-2">
        <Button variant="glass" className="text-sm" onPress={loadFile}>{t('loadSubtitle')}</Button>
        <p className="max-w-[12rem] text-xs text-white/50">{t('tracksHint')}</p>
        <Button variant="ghost" className="text-sm" onPress={onClose}>{t('close')}</Button>
      </div>
    </Zone>
  );
}

export function Player() {
  const nav = useNavigate();
  const pb = current;
  const [file, setFile] = useState<MediaFile | undefined>(pb?.file);
  const [tried, setTried] = useState<string[]>([]);
  const [error, setError] = useState(false);
  const [pos, setPos] = useState(0);
  const [dur, setDur] = useState(0);
  const [playing, setPlaying] = useState(false);
  const [ui, setUi] = useState(true);
  const [menu, setMenu] = useState(false);
  const [full, setFull] = useState(false);
  const [flash, setFlash] = useState<{ id: number; playing: boolean } | null>(null);
  const v = useRef<HTMLVideoElement | null>(null);
  const hideTimer = useRef<number>();
  const startAt = useRef(pb ? useStore.getState().progress[pb.progressKey]?.pos ?? 0 : 0);
  const last = useRef<{ pos: number; dur: number } | null>(null);

  // Remember where you stopped: every 5 s, when paused, and the moment you leave the player.
  useEffect(() => {
    if (!pb) return;
    const save = (flush = false) => {
      const l = last.current;
      if (l && l.pos > 3) saveProgress(pb.progressKey, { pos: l.pos, dur: l.dur, at: Date.now(), label: pb.label }, flush);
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
    if (settings.get().externalPlayer || pb.file.format === 'web') {
      openExternal(pb.file.url, pb.title).then(() => nav(-1));
    }
    poke();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const toggleFull = useCallback(() => {
    const d = document as Document & { webkitFullscreenElement?: Element; webkitExitFullscreen?: () => void };
    const root = document.documentElement as HTMLElement & { webkitRequestFullscreen?: () => void };
    if (document.fullscreenElement || d.webkitFullscreenElement) (document.exitFullscreen?.() ?? d.webkitExitFullscreen?.());
    else (root.requestFullscreen?.() ?? root.webkitRequestFullscreen?.())?.catch?.(() => {});
  }, []);
  useEffect(() => {
    const on = () => setFull(!!(document.fullscreenElement || (document as Document & { webkitFullscreenElement?: Element }).webkitFullscreenElement));
    document.addEventListener('fullscreenchange', on);
    document.addEventListener('webkitfullscreenchange', on);
    return () => {
      document.removeEventListener('fullscreenchange', on);
      document.removeEventListener('webkitfullscreenchange', on);
      if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
    };
  }, []);

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      const el = v.current;
      if (!el) return;
      poke();
      const k = e.key;
      const c = e.keyCode;
      if (k === 'ArrowLeft' || c === 412) el.currentTime = Math.max(0, el.currentTime - 10);
      else if (k === 'ArrowRight' || c === 417) el.currentTime = Math.min(el.duration || 1e9, el.currentTime + 10);
      else if (k === ' ' || k === 'MediaPlayPause' || c === 10252 || c === 179) el.paused ? el.play() : el.pause();
      else if ((k === 'f' || k === 'F') && !e.ctrlKey) toggleFull();
      else if (c === 415 || k === 'MediaPlay') el.play();
      else if (c === 19 || k === 'MediaPause') el.pause();
      else return;
      e.preventDefault();
      e.stopPropagation();
    };
    window.addEventListener('keydown', onKey, true);
    return () => window.removeEventListener('keydown', onKey, true);
  }, [poke, toggleFull]);

  if (!pb || !file) return null;

  const next = pb.alternatives.find((f) => f.url !== file.url && !tried.includes(f.url));
  const failover = () => {
    if (next) {
      setTried([...tried, file.url]);
      setFile(next);
      setError(false);
    } else setError(true);
  };

  return (
    <div className="fixed inset-0 z-50 bg-black" onMouseMove={poke} onClick={poke} onDoubleClick={(e) => (e.target as HTMLElement).tagName === 'VIDEO' && toggleFull()}>
      <Video
        ref={v}
        key={file.url}
        src={file.url}
        hls={file.format === 'hls'}
        startAt={startAt.current}
        poster={pb.poster}
        className="h-full w-full bg-black object-contain"
        onError={failover}
        onState={(p) => {
          setPlaying(p);
          setFlash({ id: Date.now(), playing: p });
          if (!p && last.current && pb) saveProgress(pb.progressKey, { ...last.current, at: Date.now(), label: pb.label });
        }}
        onTime={(p, d) => {
          setPos(p);
          setDur(d);
          if (d && p > 0) last.current = { pos: p, dur: d };
        }}
      />

      {flash && !error && (
        <div key={flash.id} className="pointer-events-none absolute inset-0 grid place-items-center">
          <div className="grid h-24 w-24 place-items-center rounded-full bg-black/50 backdrop-blur" style={{ animation: 'popIn .35s ease-out both, fadeOut .5s ease-in .45s forwards' }}>
            {flash.playing ? <Play className="h-10 w-10 fill-white" /> : <Pause className="h-10 w-10 fill-white" />}
          </div>
        </div>
      )}

      {error && (
        <Zone className="absolute inset-0 grid place-items-center bg-black/85 p-6 text-center">
          <div className="max-w-md animate-fadeUp">
            <AlertTriangle className="mx-auto h-12 w-12 text-amber-400" />
            <h2 className="mt-4 text-2xl font-bold">{t('playError')}</h2>
            <p className="mt-2 text-white/60">HEVC / MKV / AC3 — {t('openExternal')}</p>
            <div className="mt-6 flex flex-col gap-3">
              <Button autoFocus icon={<ExternalLink className="h-5 w-5" />} onPress={() => openExternal(file.url, pb.title)}>
                {t('openExternal')}
              </Button>
              <Button variant="glass" onPress={() => nav(-1)}>
                {t('back')}
              </Button>
            </div>
          </div>
        </Zone>
      )}

      {!error && (
        <div className={`absolute inset-0 flex flex-col justify-between transition-opacity duration-300 ${ui || !playing || menu ? 'opacity-100' : 'pointer-events-none opacity-0'}`}>
          <Zone className="flex items-center gap-3 bg-gradient-to-b from-black/80 to-transparent p-4 md:p-8">
            <Button variant="ghost" icon={<ArrowLeft className="h-6 w-6" />} onPress={() => nav(-1)} className="px-3" />
            <div className="min-w-0">
              <div className="truncate text-lg font-bold md:text-2xl">{pb.title}</div>
              <div className="truncate text-sm text-white/60">{pb.label}</div>
            </div>
          </Zone>
          <Zone className="bg-gradient-to-t from-black/90 to-transparent p-4 pb-6 md:p-8">
            <input
              type="range"
              min={0}
              max={dur || 0}
              step={1}
              value={pos}
              onChange={(e) => v.current && (v.current.currentTime = +e.target.value)}
              className="h-1.5 w-full cursor-pointer accent-[#e50914]"
            />
            <div className="mt-3 flex items-center gap-2">
              <Button variant="ghost" className="px-3" icon={<RotateCcw className="h-6 w-6" />} onPress={() => v.current && (v.current.currentTime -= 10)} />
              <Button
                autoFocus
                variant="primary"
                className="h-14 w-14 rounded-full p-0"
                icon={playing ? <Pause className="h-7 w-7 fill-current" /> : <Play className="h-7 w-7 fill-current" />}
                onPress={() => (v.current?.paused ? v.current.play() : v.current?.pause())}
              />
              <Button variant="ghost" className="px-3" icon={<RotateCw className="h-6 w-6" />} onPress={() => v.current && (v.current.currentTime += 10)} />
              <span className="ml-2 text-sm tabular-nums text-white/80">
                {fmt(pos)} / {fmt(dur)}
              </span>
              <div className="ml-auto flex gap-2">
                <Button variant="glass" icon={<Captions className="h-5 w-5" />} onPress={() => setMenu((m) => !m)} className="text-sm">
                  <span className="hidden md:inline">{t('subAudio')}</span>
                </Button>
                {next && <Button variant="glass" icon={<Shuffle className="h-4 w-4" />} onPress={failover} className="hidden text-sm sm:inline-flex">{t('tryNext')}</Button>}
                <Button variant="glass" icon={<ExternalLink className="h-4 w-4" />} onPress={() => openExternal(file.url, pb.title)} className="text-sm">
                  <span className="hidden sm:inline">VLC / MX</span>
                </Button>
                <Button variant="glass" className="px-3" icon={full ? <Minimize className="h-5 w-5" /> : <Maximize className="h-5 w-5" />} onPress={toggleFull} />
              </div>
            </div>
          </Zone>
          {menu && v.current && <TracksMenu video={v.current} onClose={() => setMenu(false)} />}
        </div>
      )}
    </div>
  );
}
