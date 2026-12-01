import type Hls from 'hls.js';
import { forwardRef, useEffect, useImperativeHandle, useRef } from 'react';

export interface VideoProps {
  src: string;
  hls?: boolean;
  startAt?: number;
  autoPlay?: boolean;
  className?: string;
  poster?: string;
  onError?: (why: string) => void;
  onTime?: (pos: number, dur: number) => void;
  onPlaying?: () => void;
  onState?: (playing: boolean) => void;
}

/** <video> that plays files and HLS everywhere (hls.js where the browser can't). */
export const Video = forwardRef<HTMLVideoElement | null, VideoProps>(function Video({ src, hls, startAt, autoPlay = true, className, poster, onError, onTime, onPlaying, onState }, outer) {
  const ref = useRef<HTMLVideoElement>(null);
  useImperativeHandle(outer, () => ref.current!, []);

  useEffect(() => {
    const v = ref.current;
    if (!v) return;
    let h: Hls | null = null;
    let cancelled = false;
    let started = false;
    const isHls = hls || /\.m3u8(\?|$)/i.test(src);
    if (isHls && !v.canPlayType('application/vnd.apple.mpegurl')) {
      // hls.js (~400 KB) is downloaded only the first time someone plays a stream
      import('hls.js').then(({ default: HlsCtor }) => {
        if (cancelled) return;
        if (!HlsCtor.isSupported()) return onError?.('HLS not supported');
        h = new HlsCtor({ enableWorker: true, lowLatencyMode: false, maxBufferLength: 30 });
        h.loadSource(src);
        h.attachMedia(v);
        h.on(HlsCtor.Events.ERROR, (_e, d) => {
          if (!d.fatal) return;
          if (d.type === HlsCtor.ErrorTypes.MEDIA_ERROR) h?.recoverMediaError();
          else onError?.(d.details);
        });
        if (autoPlay) v.play().catch(() => {});
      });
    } else {
      v.src = src;
    }
    const onMeta = () => {
      if (!started && startAt && startAt > 5 && v.duration && startAt < v.duration - 10) v.currentTime = startAt;
      started = true;
    };
    const onErr = () => onError?.(v.error?.message || 'media error ' + (v.error?.code ?? ''));
    // a file that never starts (unsupported codec) → treat as error after 20s
    const stall = window.setTimeout(() => {
      if (!v.currentTime && v.readyState < 2) onError?.('timeout');
    }, 20000);
    v.addEventListener('loadedmetadata', onMeta);
    v.addEventListener('error', onErr);
    if (autoPlay) v.play().catch(() => {});
    return () => {
      cancelled = true;
      clearTimeout(stall);
      v.removeEventListener('loadedmetadata', onMeta);
      v.removeEventListener('error', onErr);
      h?.destroy();
      v.removeAttribute('src');
      v.load();
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [src]);

  return (
    <video
      ref={ref}
      className={className}
      poster={poster}
      playsInline
      preload="auto"
      onTimeUpdate={(e) => onTime?.(e.currentTarget.currentTime, e.currentTarget.duration || 0)}
      onPlaying={() => (onPlaying?.(), onState?.(true))}
      onPause={() => onState?.(false)}
    />
  );
});
