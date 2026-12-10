import { Check, Download, Loader2, Pause } from 'lucide-react';
import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { openUrl } from '../../../lib/native';
import { itemPercent, startHubDownload, useHubDownloads } from '../data/hubDownloads';

interface DownloadButtonProps {
  url: string;
  fileName: string;
  title: string;
  titleKey: string;
  subtitle?: string;
  poster?: string;
  lang: 'bn' | 'en';
}

function fmtSpeed(bps: number): string {
  if (bps <= 0) return '';
  const mb = bps / (1024 * 1024);
  if (mb >= 1) return ` · ${mb.toFixed(1)} MB/s`;
  return ` · ${Math.round(bps / 1024)} KB/s`;
}

function triggerDirectDownload(href: string, name: string) {
  const a = document.createElement('a');
  a.href = href;
  a.download = name;
  a.target = '_blank';
  a.rel = 'noopener noreferrer';
  document.body.appendChild(a);
  a.click();
  a.remove();
  openUrl(href);
}

/**
 * Eye-catching Download button with a 100% full-height liquid progress fill
 * behind the button, sweeping shimmer sheen, glowing leading edge, and dynamic
 * near-completion emerald energy (Brand -> Amber -> Glowing Emerald).
 *
 * - On PC Hub (Windows/Mac/Linux): streams directly to disk via local Hub API
 *   with zero browser popup and live % · MB/s progress.
 * - On Mobile / Web: hands off cleanly to the OS/browser downloader.
 */
export function DownloadButton({ url, fileName, title, titleKey, subtitle = '', poster, lang }: DownloadButtonProps) {
  const nav = useNavigate();
  const hub = useHubDownloads();
  const [fallbackDone, setFallbackDone] = useState(false);

  const existing = hub.available ? hub.items.find((x) => x.url === url) : undefined;
  const isActive = existing?.status === 'downloading' || existing?.status === 'queued';
  const isPaused = existing?.status === 'paused';
  const isDone = existing?.status === 'completed' || fallbackDone;
  const isFailed = existing?.status === 'failed';
  const pct = existing ? itemPercent(existing) : fallbackDone ? 100 : 0;
  const speed = existing && isActive ? fmtSpeed(existing.speedBps) : '';

  const handlePress = async () => {
    if (hub.available) {
      if (existing) {
        nav('/downloads');
        return;
      }
      const ok = await startHubDownload({ url, title, titleKey, subtitle, poster });
      if (ok) return;
    }
    triggerDirectDownload(url, fileName);
    setFallbackDone(true);
  };

  const fillGradient = isDone
    ? 'linear-gradient(90deg, rgba(5,150,105,0.42), rgba(34,197,94,0.62))'
    : isPaused
      ? 'linear-gradient(90deg, rgba(217,119,6,0.34), rgba(245,158,11,0.52))'
      : isFailed
        ? 'linear-gradient(90deg, rgba(239,68,68,0.34), rgba(248,113,113,0.52))'
        : pct >= 80
          ? 'linear-gradient(90deg, rgba(5,150,105,0.62), rgba(34,197,94,0.88))'
          : pct >= 50
            ? 'linear-gradient(90deg, rgba(245,158,11,0.62), rgba(16,185,129,0.86))'
            : 'linear-gradient(90deg, rgba(229,9,20,0.62), rgba(249,115,22,0.86))';

  const edgeColor = isPaused ? '#f59e0b' : pct >= 80 ? '#4ade80' : pct >= 50 ? '#34d399' : '#fb923c';
  const borderColor = isDone
    ? 'rgba(34,197,94,0.65)'
    : isActive || isPaused
      ? `${edgeColor}99`
      : 'rgba(255,255,255,0.16)';

  const label = isDone
    ? fallbackDone && !existing
      ? lang === 'bn'
        ? 'ডাউনলোড শুরু ✓'
        : 'Started ✓'
      : lang === 'bn'
        ? 'ডাউনলোডড ✓'
        : 'Downloaded ✓'
    : isActive
      ? `${pct}%${speed}`
      : isPaused
        ? `${lang === 'bn' ? 'পজ' : 'Paused'} ${pct}%`
        : isFailed
          ? lang === 'bn'
            ? 'আবার চেষ্টা'
            : 'Retry'
          : lang === 'bn'
            ? 'ডাউনলোড'
            : 'Download';

  return (
    <button
      type="button"
      onClick={handlePress}
      style={{
        borderColor,
        boxShadow: isActive && pct >= 80 ? '0 0 18px rgba(34,197,94,0.32)' : undefined,
      }}
      className="relative inline-flex min-w-[144px] items-center justify-center gap-2 overflow-hidden rounded-xl border bg-white/[0.08] px-5 py-3 text-sm font-bold text-white backdrop-blur-md transition-all duration-200 hover:bg-white/[0.13] focus:outline-none focus-visible:ring-2 focus-visible:ring-white/70 active:scale-[0.98]"
    >
      <style>{`@keyframes janalaDlSheen{0%{transform:translateX(-120%) skewX(-18deg)}100%{transform:translateX(240%) skewX(-18deg)}}`}</style>
      {(isActive || isPaused || isDone || isFailed) && (
        <span
          aria-hidden="true"
          style={{
            width: `${isDone ? 100 : Math.max(isActive ? 4 : 0, pct)}%`,
            background: fillGradient,
            transition: 'width 380ms cubic-bezier(0.22, 1, 0.36, 1), background 400ms ease',
          }}
          className="pointer-events-none absolute inset-y-0 left-0 z-0 overflow-hidden"
        >
          {isActive && (
            <span
              style={{
                background: 'linear-gradient(90deg, transparent, rgba(255,255,255,0.28), transparent)',
                animation: 'janalaDlSheen 1.8s linear infinite',
              }}
              className="absolute inset-y-0 left-0 w-1/2"
            />
          )}
          {isActive && pct < 99 && (
            <span
              style={{
                background: edgeColor,
                boxShadow: `0 0 12px ${edgeColor}`,
              }}
              className="absolute inset-y-0 right-0 w-[2.5px]"
            />
          )}
        </span>
      )}

      <span className="relative z-10 inline-flex items-center gap-2 drop-shadow-[0_1px_3px_rgba(0,0,0,0.6)]">
        {isDone ? (
          <Check className="h-4 w-4 text-emerald-300" />
        ) : isActive ? (
          <Loader2 className="h-4 w-4 animate-spin text-white" />
        ) : isPaused ? (
          <Pause className="h-4 w-4 text-amber-300" />
        ) : (
          <Download className="h-4 w-4" />
        )}
        <span>{label}</span>
      </span>
    </button>
  );
}

/** Compact Home top-bar Downloads button for PC Hub (with live pulsing dot when downloading). */
export function DownloadsCornerButton({ lang }: { lang: 'bn' | 'en' }) {
  const nav = useNavigate();
  const hub = useHubDownloads();
  if (!hub.available) return null;
  const activeCount = hub.items.filter((x) => x.status === 'downloading' || x.status === 'queued').length;
  return (
    <button
      type="button"
      onClick={() => nav('/downloads')}
      className="relative inline-flex items-center gap-1.5 rounded-full border border-white/15 bg-black/55 px-3.5 py-2 text-xs font-bold text-white/90 backdrop-blur-md transition hover:border-white/30 hover:bg-black/75 active:scale-95"
    >
      <Download className={`h-3.5 w-3.5 ${activeCount > 0 ? 'text-emerald-400' : 'text-white/80'}`} />
      <span>{lang === 'bn' ? 'ডাউনলোডস' : 'Downloads'}</span>
      {activeCount > 0 && (
        <span className="ml-0.5 inline-flex items-center gap-1 rounded-full bg-emerald-500/25 px-1.5 py-0.5 text-[10px] font-extrabold text-emerald-300">
          <span className="h-1.5 w-1.5 animate-pulse rounded-full bg-emerald-400" />
          {activeCount}
        </span>
      )}
    </button>
  );
}
