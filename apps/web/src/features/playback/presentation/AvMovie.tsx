/**
 * Samsung TVs: movies and episodes play through the TV's own hardware player (AVPlay), like
 * live TV does. MKV, HEVC, AC3/DTS sound and big 4K files play smoothly because nothing is
 * decoded on the page. To the Player page it looks like a <video> (currentTime, duration,
 * paused, play(), pause()), so the seek bar, ← → jumps, resume and progress all stay the same.
 *
 * Audio languages inside the file can be switched; subtitles inside the file and .srt/.vtt
 * subtitles from the server or online are drawn on the page by us.
 */
import { forwardRef, useEffect, useImperativeHandle, useRef, useState } from 'react';
import { httpClient } from '../../../lib/http';
import { chooseTrack, normLang } from '@janala/core';
import { settings } from '../../../lib/settings';
import { avplay } from './AvVideo';
import { LoaderRing } from '../../../components/ui';
import { niceAudio, toVtt, type Track, type Tracks } from './Video';

export const canAvPlay = () => !!avplay();

type Cue = { a: number; b: number; text: string };
/** WebVTT text → cues (seconds) */
function parseVtt(vtt: string): Cue[] {
  const ts = (x: string) => {
    const p = x.trim().split(':').map(Number);
    return p.length === 3 ? p[0] * 3600 + p[1] * 60 + p[2] : p[0] * 60 + p[1];
  };
  const out: Cue[] = [];
  for (const block of vtt.replace(/\r/g, '').split(/\n\n+/)) {
    const lines = block.split('\n');
    const i = lines.findIndex((l) => l.includes('-->'));
    if (i < 0) continue;
    const [a, b] = lines[i].split('-->');
    const text = lines
      .slice(i + 1)
      .join('\n')
      .replace(/<[^>]+>/g, '')
      .trim();
    if (text) out.push({ a: ts(a), b: ts(b.trim().split(/\s/)[0]), text });
  }
  return out.sort((x, y) => x.a - y.a);
}

interface Props {
  src: string;
  startAt?: number;
  subs?: { url: string; label: string; lang?: string }[];
  autoSub?: string[];
  onError?: (why: string) => void;
  onTime?: (pos: number, dur: number) => void;
  onState?: (playing: boolean) => void;
  onTracks?: (t: Tracks) => void;
  onEnded?: () => void;
  /** subtitle position (#120): share of the picture height above the normal place */
  subLift?: number;
}

/** the bits of <video> the Player page uses */
export interface VideoLike {
  currentTime: number;
  readonly duration: number;
  readonly paused: boolean;
  play(): Promise<void>;
  pause(): void;
  muted: boolean;
  volume: number;
}

export const AvMovie = forwardRef<VideoLike | null, Props>(function AvMovie({ src, startAt = 0, subs, autoSub, onError, onTime, onState, onTracks, onEnded, subLift = 0 }, outer) {
  const [buffering, setBuffering] = useState(true);
  const [line, setLine] = useState('');
  const cbs = useRef({ onError, onTime, onState, onTracks, onEnded });
  cbs.current = { onError, onTime, onState, onTracks, onEnded };

  const st = useRef({ pos: startAt, dur: 0, paused: true, ready: false, seekTo: null as number | null, seekTimer: 0, audio: [] as Track[] });
  /** subtitle: 'off', 'e<index>' (inside the file) or 'x<n>' (a loaded .srt/.vtt) */
  const sub = useRef('off');
  const ext = useRef<{ id: string; label: string; lang?: string; cues: Cue[] }[]>([]);
  const textTracks = useRef<Track[]>([]);
  const embeddedLine = useRef<{ text: string; until: number }>({ text: '', until: 0 });
  const autoDone = useRef(false);

  const publish = () => {
    const s = st.current;
    cbs.current.onTracks?.({
      audio: s.audio.length > 1 ? s.audio : [],
      subs: [...textTracks.current.map((x) => ({ ...x, on: sub.current === x.id })), ...ext.current.map((x) => ({ id: x.id, label: x.label, lang: x.lang, on: sub.current === x.id }))],
      setAudio(id) {
        const av = avplay();
        try {
          av?.setSelectTrack('AUDIO', Number(id.slice(1)));
          s.audio = s.audio.map((a) => ({ ...a, on: a.id === id }));
        } catch {
          /* track can't be switched */
        }
        publish();
      },
      setSub(id) {
        sub.current = id;
        autoDone.current = true;
        const av = avplay();
        try {
          if (id[0] === 'e') {
            av?.setSelectTrack('TEXT', Number(id.slice(1)));
            av?.setSilentSubtitle(false);
          } else av?.setSilentSubtitle(true);
        } catch {
          /* no subtitle support on this firmware */
        }
        embeddedLine.current = { text: '', until: 0 };
        setLine('');
        publish();
      },
      addSubFile(name, text) {
        const id = 'x' + ext.current.length;
        ext.current.push({ id, label: name, cues: parseVtt(toVtt(text)) });
        this.setSub(id);
      },
    });
  };

  const autoPick = () => {
    if (autoDone.current || !autoSub?.length) return;
    const all = [...textTracks.current, ...ext.current];
    for (const lang of autoSub) {
      const want = normLang(lang);
      const t = all.find((x) => x.lang === lang || (!!want && normLang(x.lang, x.label) === want));
      if (t) {
        sub.current = t.id;
        if (t.id[0] === 'e') {
          try {
            avplay()?.setSelectTrack('TEXT', Number(t.id.slice(1)));
            avplay()?.setSilentSubtitle(false);
          } catch {
            /* ignore */
          }
        }
        if (lang === autoSub[0]) autoDone.current = true;
        return;
      }
    }
  };

  /** the subtitle line for this moment */
  const showLine = (pos: number) => {
    const id = sub.current;
    if (id === 'off') return setLine('');
    if (id[0] === 'e') return setLine(Date.now() < embeddedLine.current.until ? embeddedLine.current.text : '');
    const cues = ext.current.find((x) => x.id === id)?.cues ?? [];
    let lo = 0;
    let hi = cues.length - 1;
    while (lo <= hi) {
      const m = (lo + hi) >> 1;
      if (cues[m].b < pos) lo = m + 1;
      else if (cues[m].a > pos) hi = m - 1;
      else return setLine(cues[m].text);
    }
    setLine('');
  };

  useImperativeHandle(outer, () => {
    const s = st.current;
    const doSeek = () => {
      const av = avplay();
      const to = s.seekTo;
      if (!av || to === null) return;
      setBuffering(true);
      av.seekTo(
        Math.round(to * 1000),
        () => {
          s.seekTo = null;
          setBuffering(false);
        },
        () => {
          s.seekTo = null;
          setBuffering(false);
        },
      );
    };
    return {
      get currentTime() {
        return s.seekTo ?? s.pos;
      },
      // many quick presses (← ← ←) become one jump when you stop, so the TV doesn't re-buffer each time
      set currentTime(x: number) {
        s.seekTo = Math.max(0, Math.min(x, s.dur ? s.dur - 1 : x));
        s.pos = s.seekTo;
        cbs.current.onTime?.(s.pos, s.dur);
        showLine(s.pos);
        clearTimeout(s.seekTimer);
        s.seekTimer = window.setTimeout(doSeek, 450);
      },
      get duration() {
        return s.dur;
      },
      get paused() {
        return s.paused;
      },
      play() {
        try {
          avplay()?.play();
          s.paused = false;
          cbs.current.onState?.(true);
        } catch {
          /* not ready yet */
        }
        return Promise.resolve();
      },
      pause() {
        try {
          avplay()?.pause();
          s.paused = true;
          cbs.current.onState?.(false);
        } catch {
          /* not ready yet */
        }
      },
      muted: false,
      volume: 1,
    };
  }, []);

  // open → prepare → jump to where you stopped → play
  useEffect(() => {
    const av = avplay();
    const s = st.current;
    if (!av) {
      cbs.current.onError?.('no avplay');
      return;
    }
    let done = false;
    let lastTick = 0;
    try {
      av.stop();
      av.close();
    } catch {
      /* nothing open */
    }
    document.documentElement.classList.add('avplay-on');
    const fail = (e: unknown) => {
      if (done) return;
      done = true;
      cbs.current.onError?.(String(e));
    };
    try {
      av.open(src);
      const k = 1920 / window.innerWidth;
      av.setDisplayRect(0, 0, Math.round(window.innerWidth * k), Math.round(window.innerHeight * k));
      try {
        av.setDisplayMethod('PLAYER_DISPLAY_MODE_LETTER_BOX');
      } catch {
        /* older firmware */
      }
      try {
        av.setTimeoutForBuffering(20); // slow FTP servers: wait longer before giving up
      } catch {
        /* older firmware */
      }
      av.setListener({
        onbufferingstart: () => !done && setBuffering(true),
        onbufferingprogress: () => {},
        onbufferingcomplete: () => !done && setBuffering(false),
        oncurrentplaytime: (ms: number) => {
          if (done || s.seekTo !== null) return;
          s.pos = ms / 1000;
          const now = Date.now();
          if (now - lastTick < 500) return; // half a second is plenty for the bar and saves the TV work
          lastTick = now;
          cbs.current.onTime?.(s.pos, s.dur);
          showLine(s.pos);
        },
        onstreamcompleted: () => {
          if (done) return;
          s.paused = true;
          cbs.current.onState?.(false);
          cbs.current.onEnded?.();
        },
        onevent: () => {},
        onsubtitlechange: (duration: number, text: string) => {
          if (done || sub.current[0] !== 'e') return;
          embeddedLine.current = { text: String(text || '').replace(/<[^>]+>/g, ''), until: Date.now() + Number(duration || 3000) };
          setLine(embeddedLine.current.text);
        },
        onerror: fail,
      });
      av.prepareAsync(() => {
        if (done) return;
        s.ready = true;
        try {
          s.dur = (av.getDuration() || 0) / 1000;
        } catch {
          /* live-like stream */
        }
        // tracks inside the file (MKV: several audio languages, built-in subtitles)
        try {
          const info: { index: number; type: string; extra_info: string }[] = av.getTotalTrackInfo() || [];
          let cur = -1;
          try {
            const now: { index: number; type: string }[] = av.getCurrentStreamInfo() || [];
            cur = now.find((x) => x.type === 'AUDIO')?.index ?? -1;
          } catch {
            /* ignore */
          }
          const extra = (x: string) => {
            try {
              return JSON.parse(x) as { language?: string; track_lang?: string };
            } catch {
              return {};
            }
          };
          s.audio = info
            .filter((x) => x.type === 'AUDIO')
            .map((x, i) => {
              const e = extra(x.extra_info);
              const lang = e.language || e.track_lang || '';
              return { id: 'a' + x.index, label: niceAudio('', lang, i), on: x.index === cur, lang };
            });
          // the viewer's audio language order / blocked languages (#16)
          if (s.audio.length > 1) {
            const { audioLangs, audioBlock } = settings.get();
            const on = s.audio.filter((a) => a.on)[0];
            const pick = chooseTrack(s.audio, audioLangs, audioBlock, on ? on.id : null);
            if (pick) {
              try {
                av.setSelectTrack('AUDIO', Number(pick.slice(1)));
                s.audio = s.audio.map((a) => ({ ...a, on: a.id === pick }));
              } catch {
                /* this firmware can't switch audio */
              }
            }
          }
          textTracks.current = info
            .filter((x) => x.type === 'TEXT')
            .map((x, i) => {
              const e = extra(x.extra_info);
              const lang = e.track_lang || e.language || '';
              return { id: 'e' + x.index, label: niceAudio('', lang, i).replace('Audio', 'Subtitle'), on: false, lang };
            });
          av.setSilentSubtitle(true);
        } catch {
          /* firmware without track info */
        }
        autoPick();
        publish();
        const go = () => {
          if (done) return;
          try {
            av.play();
            s.paused = false;
            setBuffering(false);
            cbs.current.onState?.(true);
            cbs.current.onTime?.(s.pos, s.dur);
          } catch (e) {
            fail(e);
          }
        };
        if (startAt > 3) av.seekTo(Math.round(startAt * 1000), go, go);
        else go();
      }, fail);
    } catch (e) {
      fail(e);
    }
    return () => {
      done = true;
      clearTimeout(s.seekTimer);
      try {
        av.stop();
      } catch {
        /* already stopped */
      }
      try {
        av.close();
      } catch {
        /* already closed */
      }
      document.documentElement.classList.remove('avplay-on');
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [src]);

  // .srt / .vtt from the server and online subtitles
  useEffect(() => {
    let alive = true;
    for (const x of subs ?? []) {
      if (ext.current.some((e) => e.label === x.label && e.lang === x.lang)) continue;
      httpClient()({ url: x.url, timeoutMs: 15000 })
        .then((r) => {
          if (!alive || r.status >= 400 || !r.text) return;
          ext.current.push({ id: 'x' + ext.current.length, label: x.label, lang: x.lang, cues: parseVtt(toVtt(r.text)) });
          autoPick();
          publish();
        })
        .catch(() => {});
    }
    return () => {
      alive = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [subs, src]);

  return (
    <>
      <object type="application/avplayer" style={{ position: 'absolute', left: 0, top: 0, width: '100%', height: '100%' }} />
      {line && (
        <div className="pointer-events-none absolute inset-x-0 z-[1] flex justify-center px-8" style={{ bottom: (12 + Math.round(subLift * 100)) + '%' }}>
          <span className="jl-sub-line whitespace-pre-line rounded-md bg-black/70 px-3 py-1 text-center text-3xl font-semibold leading-snug text-white">{line}</span>
        </div>
      )}
      {buffering && (
        <div className="pointer-events-none absolute inset-0 grid place-items-center">
          <LoaderRing />
        </div>
      )}
    </>
  );
});
