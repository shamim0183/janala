/**
 * The <video> element used by the web player and Live TV: plays a file or a live stream (hls.js), finds the audio and
 * subtitle tracks and picks the viewer's language. It has no buttons; those are in PlayerPage.tsx and LivePage.tsx.
 * অডিও/সাবটাইটেল মেনুতে ভাষার নাম: LANG_NAMES।
 */
import { Capacitor } from '@capacitor/core';
import type Hls from 'hls.js';
import type React from 'react';
import { forwardRef, useEffect, useImperativeHandle, useRef } from 'react';
import { httpClient } from '../../../lib/http';
import { chooseTrack, normLang } from '@janala/core';
import { repairSubText } from './subFix';
import { isAndroid } from '../../../lib/platform';
import { settings } from '../../../lib/settings';

export interface Track {
  id: string;
  label: string;
  on: boolean;
  lang?: string;
}
/** Audio + subtitle tracks from every source we can reach (HLS, the browser, .srt next to the file). */
export interface Tracks {
  audio: Track[];
  subs: Track[];
  setAudio(id: string): void;
  setSub(id: string): void; // 'off' to hide
  addSubFile(name: string, text: string): void;
}

export interface VideoProps {
  src: string;
  hls?: boolean;
  /** Android app, live TV: hls.js with playlists read by the app; the phone's own player only if that fails */
  viaApp?: boolean;
  startAt?: number;
  autoPlay?: boolean;
  className?: string;
  style?: React.CSSProperties;
  /** playback speed */
  rate?: number;
  poster?: string;
  subs?: { url: string; label: string; lang?: string }[];
  /** subtitle languages to switch on automatically, in order (ISO 639-2). [] = keep off */
  autoSub?: string[];
  onError?: (why: string) => void;
  onTime?: (pos: number, dur: number) => void;
  onPlaying?: () => void;
  onState?: (playing: boolean) => void;
  onTracks?: (t: Tracks) => void;
  /** the browser refused to autoplay with sound, so the video started muted */
  onMuted?: () => void;
  /** subtitle position (#120): share of the picture height above the normal place */
  subLift?: number;
}

/** move the browser's subtitle lines up by `lift` (#120). Only lines the subtitle file didn't place itself; marked
 *  so they go back to normal at 0. (VTTCue line / snapToLines: also on old Samsung / LG engines.) */
function placeCues(list: TextTrackCueList | null | undefined, lift: number) {
  if (!list) return;
  for (let i = 0; i < list.length; i++) {
    const c = list[i] as VTTCue & { __jl?: boolean };
    if (!('line' in c)) continue;
    if (c.__jl === undefined) {
      if (c.line !== 'auto' || lift <= 0) continue;
      c.__jl = true;
    }
    if (lift > 0) {
      // the top of the text, in % from the top (Chrome ignores lineAlign): normal place minus the lift
      const rows = (c.text || '').split('\n').length;
      c.snapToLines = false;
      c.line = Math.max(0, Math.round((90 - 6 * rows - lift * 100) * 10) / 10);
    } else {
      c.snapToLines = true;
      c.lineAlign = 'start';
      c.line = 'auto';
    }
  }
}

/** SRT / ASS → WebVTT, enough for normal dialogue subtitles. */
export function toVtt(text: string): string {
  text = repairSubText(text); // broken letters: â™ª → ♪ (#127)
  const t = text.replace(/^\uFEFF/, '').replace(/\r/g, '');
  if (/^WEBVTT/.test(t.trimStart())) return t;
  if (/^\[Script Info\]/im.test(t)) {
    // ASS/SSA: Dialogue: 0,0:00:01.00,0:00:03.00,Style,,0,0,0,,Text
    const cues = t
      .split('\n')
      .filter((l) => l.startsWith('Dialogue:'))
      .map((l) => {
        const parts = l.slice(9).split(',');
        const ts = (x: string) => {
          const [h, m, s] = x.trim().split(':');
          return `${h.padStart(2, '0')}:${m}:${Number(s).toFixed(3).padStart(6, '0')}`;
        };
        const body = parts.slice(9).join(',').replace(/\{[^}]*\}/g, '').replace(/\\N/gi, '\n');
        return `${ts(parts[1])} --> ${ts(parts[2])}\n${body}`;
      });
    return 'WEBVTT\n\n' + cues.join('\n\n');
  }
  return 'WEBVTT\n\n' + t.replace(/(\d\d:\d\d:\d\d),(\d\d\d)/g, '$1.$2');
}

const LANG_NAMES: Record<string, string> = { hin: 'Hindi', hi: 'Hindi', ben: 'Bangla', bn: 'Bangla', eng: 'English', en: 'English', tam: 'Tamil', tel: 'Telugu', mal: 'Malayalam', kan: 'Kannada', urd: 'Urdu', jpn: 'Japanese', kor: 'Korean', spa: 'Spanish' };
/** "SoundHandler" / "" labels from MP4 → the language name */
export function niceAudio(label: string, lang: string, i: number) {
  const named = LANG_NAMES[(lang || '').toLowerCase()];
  if (label && !/^(soundhandler|sound media handler|audio|stereo|und|)$/i.test(label.trim())) return named && !label.includes(named) ? `${label} (${named})` : label;
  return named ?? `Audio ${i + 1}`;
}

type NativeAudio = { length: number; [i: number]: { label: string; language: string; enabled: boolean } };

/** <video> that plays files and HLS everywhere (hls.js where the browser can't). */
export const Video = forwardRef<HTMLVideoElement | null, VideoProps>(function Video(
  { src, hls, viaApp, startAt, autoPlay = true, className, style, rate = 1, poster, subs, autoSub, onError, onTime, onPlaying, onState, onTracks, onMuted, subLift = 0 },
  outer,
) {
  const ref = useRef<HTMLVideoElement>(null);
  const hlsRef = useRef<Hls | null>(null);
  const cb = useRef(onTracks);
  cb.current = onTracks;
  useImperativeHandle(outer, () => ref.current!, []);
  const added = useRef(new Set<string>());
  const autoDone = useRef(false);
  const audioDone = useRef(false);
  /** the ONE text track that may be visible (null = none). Enforced on every change. */
  const chosen = useRef<TextTrack | null>(null);
  const enforcing = useRef(false);
  const enforce = () => {
    const v = ref.current;
    if (!v || enforcing.current) return;
    enforcing.current = true;
    for (const t of Array.from(v.textTracks)) {
      if (t.kind !== 'subtitles' && t.kind !== 'captions') continue;
      const want = t === chosen.current ? 'showing' : 'disabled';
      if (t.mode !== want) t.mode = want;
    }
    enforcing.current = false;
  };
  const auto = useRef(autoSub);
  auto.current = autoSub;
  const lift = useRef(subLift);
  lift.current = subLift;
  // new subtitle lines (cues load as the video plays) take the chosen position
  const watchCues = () => {
    const v = ref.current;
    if (!v) return;
    for (const t of Array.from(v.textTracks)) {
      if (t.kind !== 'subtitles' && t.kind !== 'captions') continue;
      t.oncuechange = () => placeCues(t.activeCues, lift.current);
    }
  };
  useEffect(() => {
    const v = ref.current;
    if (!v) return;
    for (const t of Array.from(v.textTracks)) if (t.mode !== 'disabled') placeCues(t.cues, subLift);
  }, [subLift]);

  /** switch a subtitle on by itself once, following the viewer's language preference */
  const autoPick = () => {
    const v = ref.current;
    if (!v || autoDone.current) return;
    if (!auto.current?.length) return enforce();
    const tracks = Array.from(v.textTracks);
    for (const lang of auto.current) {
      // "eng" also matches tracks tagged "en" / labelled "English" (#16)
      const want = normLang(lang);
      const t = tracks.find((x) => (x.kind === 'subtitles' || x.kind === 'captions') && (x.language === lang || (!!want && normLang(x.language, x.label) === want)));
      if (t) {
        chosen.current = t;
        // a better choice (earlier in the preference list) may still be loading — only lock in the first language
        if (lang === auto.current[0]) autoDone.current = true;
        break;
      }
    }
    enforce();
  };

  /** fetch .srt/.vtt (no CORS needed: goes through the app) and add it as a track */
  const loadSubs = (list: { url: string; label: string; lang?: string }[] | undefined) => {
    const v = ref.current;
    for (const s of list ?? []) {
      if (!v || added.current.has(s.url)) continue;
      added.current.add(s.url);
      // the viewer's own subtitle (My videos) lives in this page (blob:): read it directly, not via the hub
      const get =
        s.url.startsWith('blob:') || s.url.startsWith('data:')
          ? fetch(s.url).then(async (x) => ({ status: x.status, text: await x.text() }))
          : httpClient()({ url: s.url, timeoutMs: 15000 });
      get
        .then((r) => {
          if (ref.current !== v || r.status >= 400 || !r.text || !added.current.has(s.url)) return;
          const tr = document.createElement('track');
          tr.kind = 'subtitles';
          tr.label = s.label;
          if (s.lang) tr.srclang = s.lang;
          tr.src = URL.createObjectURL(new Blob([toVtt(r.text)], { type: 'text/vtt' }));
          v.appendChild(tr);
          setTimeout(() => {
            autoPick();
            publish();
          }, 50);
        })
        .catch(() => {});
    }
  };
  useEffect(() => loadSubs(subs), [subs, src]);
  useEffect(() => {
    if (ref.current) ref.current.playbackRate = rate;
  }, [rate, src]);

  /** collect what's available right now and tell the player */
  const publish = () => {
    const v = ref.current;
    if (!v || !cb.current) return;
    const h = hlsRef.current;
    const audio: Track[] = [];
    if (h && h.audioTracks.length > 1) h.audioTracks.forEach((a, i) => audio.push({ id: 'h' + i, label: a.name || a.lang || `Audio ${i + 1}`, on: h.audioTrack === i, lang: a.lang || undefined }));
    const na = (v as unknown as { audioTracks?: NativeAudio }).audioTracks;
    if (!audio.length && na && na.length > 1)
      for (let i = 0; i < na.length; i++) audio.push({ id: 'n' + i, label: niceAudio(na[i].label, na[i].language, i), on: na[i].enabled, lang: na[i].language || undefined });
    // the viewer's audio language order / blocked languages (#16), once per video
    if (!audioDone.current && audio.length > 1) {
      audioDone.current = true;
      const { audioLangs, audioBlock } = settings.get();
      const cur = audio.find((a) => a.on);
      const pick = chooseTrack(audio, audioLangs, audioBlock, cur ? cur.id : null);
      if (pick) {
        if (pick[0] === 'h' && h) h.audioTrack = Number(pick.slice(1));
        else if (na) for (let i = 0; i < na.length; i++) na[i].enabled = 'n' + i === pick;
        setTimeout(publish, 50);
        return;
      }
    }

    const subsList: Track[] = [];
    if (h) h.subtitleTracks.forEach((s, i) => subsList.push({ id: 'h' + i, label: s.name || s.lang || `Subtitle ${i + 1}`, on: h.subtitleTrack === i && h.subtitleDisplay }));
    Array.from(v.textTracks).forEach((tt, i) => {
      if ((tt.kind === 'subtitles' || tt.kind === 'captions') && !(h && tt.label && h.subtitleTracks.some((s) => s.name === tt.label)))
        subsList.push({ id: 't' + i, label: tt.label || tt.language || `Subtitle ${i + 1}`, on: tt.mode === 'showing', lang: tt.language || undefined });
    });
    cb.current({
      audio,
      subs: subsList,
      setAudio(id) {
        if (id[0] === 'h' && h) h.audioTrack = Number(id.slice(1));
        else if (na) for (let i = 0; i < na.length; i++) na[i].enabled = 'n' + i === id;
        setTimeout(publish, 50);
      },
      setSub(id) {
        if (h) {
          h.subtitleTrack = id[0] === 'h' ? Number(id.slice(1)) : -1;
          h.subtitleDisplay = id[0] === 'h';
        }
        chosen.current = id[0] === 't' ? v.textTracks[Number(id.slice(1))] ?? null : null;
        autoDone.current = true;
        enforce();
        setTimeout(publish, 50);
      },
      addSubFile(name, text) {
        const tr = document.createElement('track');
        tr.kind = 'subtitles';
        tr.label = name;
        tr.src = URL.createObjectURL(new Blob([toVtt(text)], { type: 'text/vtt' }));
        v.appendChild(tr);
        const idx = v.textTracks.length - 1;
        setTimeout(() => {
          chosen.current = v.textTracks[idx] ?? null;
          if (hlsRef.current) hlsRef.current.subtitleDisplay = false;
          autoDone.current = true;
          enforce();
          publish();
        }, 30);
      },
    });
  };

  useEffect(() => {
    const v = ref.current;
    if (!v) return;
    let h: Hls | null = null;
    let cancelled = false;
    let started = false;
    // a browser that blocks autoplay with sound (TV / phone browsers, a page opened without a click)
    // would leave the picture frozen and later report "off air" → start muted instead and say so
    const start = () =>
      v.play().catch((e: unknown) => {
        if (cancelled || (e as { name?: string })?.name !== 'NotAllowedError' || v.muted) return;
        v.muted = true;
        onMuted?.();
        v.play().catch(() => {});
      });
    const safeSrc = isAndroid() && /^file:\/\//i.test(src) ? Capacitor.convertFileSrc(src) : src;
    const isHls = hls || /\.m3u8(\?|$)/i.test(safeSrc);
    if (isHls && (viaApp || !v.canPlayType('application/vnd.apple.mpegurl'))) {
      // hls.js (~400 KB) is downloaded only the first time someone plays a stream
      Promise.all([import('hls.js'), viaApp ? import('../../live_tv/data/appPlaylistLoader') : null]).then(([{ default: HlsCtor }, app]) => {
        if (cancelled) return;
        if (!HlsCtor.isSupported()) return onError?.('HLS not supported');
        h = new HlsCtor({ enableWorker: true, lowLatencyMode: false, maxBufferLength: 30, renderTextTracksNatively: true, startFragPrefetch: true, ...(app && { pLoader: app.AppPlaylistLoader }) });
        hlsRef.current = h;
        h.loadSource(safeSrc);
        h.attachMedia(v);
        let nativeFallback = false;
        let mediaErrors = 0;
        h.on(HlsCtor.Events.ERROR, (_e, d) => {
          if (!d.fatal) return;
          const media = d.type === HlsCtor.ErrorTypes.MEDIA_ERROR;
          const canNativeHls = isAndroid() || Boolean(v.canPlayType('application/vnd.apple.mpegurl'));
          if (media && !(viaApp && ++mediaErrors > 1)) h?.recoverMediaError();
          else if (!nativeFallback && canNativeHls && (media || d.type === HlsCtor.ErrorTypes.NETWORK_ERROR)) {
            // CORS / XHR blocked on external IPTV in Android WebView or Safari → try native <video src> directly
            nativeFallback = true;
            h?.destroy();
            h = null;
            hlsRef.current = null;
            v.src = safeSrc;
            if (autoPlay) start();
          } else onError?.(d.details);
        });
        for (const ev of [HlsCtor.Events.MANIFEST_PARSED, HlsCtor.Events.AUDIO_TRACKS_UPDATED, HlsCtor.Events.SUBTITLE_TRACKS_UPDATED, HlsCtor.Events.AUDIO_TRACK_SWITCHED]) h.on(ev, publish);
        if (autoPlay) start();
      });
    } else {
      v.src = safeSrc;
    }

    let recoverTries = 0;
    let resumeAt = startAt ?? 0;
    let lastTime = -1;
    let stallTicks = 0;
    // BDIX FTP servers often drop HTTP range sockets after rapid seeking or backgrounding;
    // silently reconnect once or twice at the exact timestamp before failing over to another copy.
    const reconnect = (pos: number): boolean => {
      if (isHls || recoverTries >= 2 || !(pos > 3)) return false;
      recoverTries++;
      resumeAt = pos;
      started = false;
      stallTicks = 0;
      v.src = safeSrc;
      v.load();
      if (autoPlay) start();
      return true;
    };

    const onMeta = () => {
      if (!started && resumeAt > 5 && v.duration && resumeAt < v.duration - 10) v.currentTime = resumeAt;
      started = true;
      publish();
    };
    const onErr = () => {
      const pos = v.currentTime || 0;
      // Only auto-retry when the video had already played (dropped socket / tab resume), never on 0s codec errors
      if (reconnect(pos)) return;
      onError?.(v.error?.message || 'media error ' + (v.error?.code ?? ''));
    };
    // a file that never starts (unsupported codec) → treat as error after 20s
    const stall = window.setTimeout(() => {
      if (!v.currentTime && v.readyState < 2) onError?.('timeout');
    }, isHls ? 10000 : 20000);
    // Mid-playback stall guard for plain HTTP files (readyState < 3 for 10s → reconnect, else failover)
    const midStall = !isHls
      ? window.setInterval(() => {
          if (cancelled || document.hidden || v.paused || v.ended || v.currentTime <= 3) {
            stallTicks = 0;
            return;
          }
          if (Math.abs(v.currentTime - lastTime) < 0.05) {
            if (v.readyState < 3 && ++stallTicks >= 4) {
              if (!reconnect(v.currentTime)) onError?.('stalled');
            }
          } else {
            lastTime = v.currentTime;
            stallTicks = 0;
          }
        }, 2500)
      : 0;
    v.addEventListener('loadedmetadata', onMeta);
    v.addEventListener('error', onErr);
    const onTT = () => {
      enforce();
      watchCues();
      publish();
    };
    v.textTracks.addEventListener?.('addtrack', onTT);
    v.textTracks.addEventListener?.('change', enforce);
    const na = (v as unknown as { audioTracks?: EventTarget }).audioTracks;
    na?.addEventListener?.('addtrack', publish);
    if (autoPlay) start();
    return () => {
      cancelled = true;
      clearTimeout(stall);
      if (midStall) clearInterval(midStall);
      v.removeEventListener('loadedmetadata', onMeta);
      v.removeEventListener('error', onErr);
      v.textTracks.removeEventListener?.('addtrack', onTT);
      v.textTracks.removeEventListener?.('change', enforce);
      na?.removeEventListener?.('addtrack', publish);
      h?.destroy();
      hlsRef.current = null;
      v.querySelectorAll('track').forEach((t) => t.remove());
      added.current.clear();
      autoDone.current = false;
      audioDone.current = false;
      chosen.current = null;
      v.removeAttribute('src');
      v.load();
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [src]);

  return (
    <video
      ref={ref}
      className={className}
      style={style}
      poster={poster}
      playsInline
      preload="auto"
      onTimeUpdate={(e) => onTime?.(e.currentTarget.currentTime, e.currentTarget.duration || 0)}
      onPlaying={(e) => ((e.currentTarget.playbackRate = rate), onPlaying?.(), onState?.(true))}
      onPause={() => onState?.(false)}
    />
  );
});
