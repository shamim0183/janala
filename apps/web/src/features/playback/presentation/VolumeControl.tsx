import { Volume1, Volume2, VolumeX } from 'lucide-react';
import { useEffect, useState, type RefObject } from 'react';

const VOL_KEY = 'janala:player:vol';

function loadSavedVol(): number {
  try {
    const raw = localStorage.getItem(VOL_KEY);
    if (raw != null) {
      const n = Number(raw);
      if (Number.isFinite(n) && n >= 0 && n <= 1) return n;
    }
  } catch {
    /* ignore */
  }
  return 1;
}

function saveVol(v: number) {
  try {
    localStorage.setItem(VOL_KEY, String(v));
  } catch {
    /* ignore */
  }
}

/**
 * Shared Volume & Mute control for both Movies/Series (PlayerPage) and Live TV (LivePage).
 * Persists volume across sessions, supports M mute key & mouse wheel scroll.
 */
export function VolumeControl({
  videoRef,
  compact = false,
  className = '',
  onInteract,
}: {
  videoRef: RefObject<HTMLVideoElement | null>;
  compact?: boolean;
  className?: string;
  onInteract?: () => void;
}) {
  const [vol, setVol] = useState<number>(() => loadSavedVol());
  const [muted, setMuted] = useState<boolean>(false);

  // Sync saved volume to <video> whenever it mounts or changes
  useEffect(() => {
    const v = videoRef.current;
    if (!v) return;
    v.volume = vol;
    const onVolChange = () => {
      setMuted(v.muted || v.volume === 0);
      if (!v.muted && v.volume > 0) setVol(v.volume);
    };
    v.addEventListener('volumechange', onVolChange);
    return () => v.removeEventListener('volumechange', onVolChange);
  }, [videoRef, vol]);

  // Keyboard M to toggle mute
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (e.target && ['INPUT', 'TEXTAREA'].includes((e.target as HTMLElement).tagName)) return;
      if (e.key === 'm' || e.key === 'M') {
        const v = videoRef.current;
        if (!v) return;
        v.muted = !v.muted;
        setMuted(v.muted);
        onInteract?.();
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [videoRef, onInteract]);

  const applyVol = (next: number) => {
    const clamped = Math.max(0, Math.min(1, Math.round(next * 100) / 100));
    setVol(clamped);
    saveVol(clamped);
    const v = videoRef.current;
    if (v) {
      v.volume = clamped;
      v.muted = clamped === 0;
    }
    setMuted(clamped === 0);
    onInteract?.();
  };

  const toggleMute = () => {
    const v = videoRef.current;
    if (!v) return;
    if (muted || vol === 0) {
      const restore = vol > 0 ? vol : 0.8;
      v.volume = restore;
      v.muted = false;
      setVol(restore);
      setMuted(false);
    } else {
      v.muted = true;
      setMuted(true);
    }
    onInteract?.();
  };

  const effective = muted ? 0 : vol;
  const pct = Math.round(effective * 100);
  const Icon = effective === 0 ? VolumeX : effective < 0.5 ? Volume1 : Volume2;

  return (
    <div
      onClick={(e) => e.stopPropagation()}
      onWheel={(e) => {
        e.preventDefault();
        e.stopPropagation();
        applyVol(effective + (e.deltaY < 0 ? 0.05 : -0.05));
      }}
      className={`inline-flex items-center gap-2 rounded-full bg-white/10 px-2.5 py-1.5 text-white backdrop-blur-md ring-1 ring-white/15 ${className}`}
    >
      <button
        type="button"
        onClick={toggleMute}
        aria-label={muted ? 'Unmute (M)' : 'Mute (M)'}
        title={muted ? 'Unmute (M)' : 'Mute (M)'}
        className="grid h-7 w-7 place-items-center rounded-full text-white/90 transition hover:bg-white/15 active:scale-90"
      >
        <Icon className="h-4 w-4" />
      </button>
      <input
        type="range"
        min={0}
        max={100}
        step={5}
        value={pct}
        aria-label="Volume"
        onChange={(e) => applyVol(Number(e.target.value) / 100)}
        className={`${compact ? 'w-16 sm:w-20' : 'w-20 sm:w-24'} h-1.5 cursor-pointer accent-brand`}
      />
      <span className="hidden min-w-[2.2rem] text-right font-mono text-[11px] font-bold text-white/80 sm:inline">
        {pct}%
      </span>
    </div>
  );
}
