import { Check, Download, Loader2, Pause } from 'lucide-react';
import { useState, type SyntheticEvent } from 'react';
import { useNavigate } from 'react-router-dom';
import { openUrl } from '../../../lib/native';
import { settings } from '../../../lib/settings';
import { toast } from '../../../lib/store';
import { itemPercent, onPhone, refreshHubDownloads, startHubDownload, useHubDownloads } from '../data/hubDownloads';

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

/** one file's download: its state, and what a press does (start it, or open the Downloads page when it is already there) */
function useDownload({ url, fileName, title, titleKey, subtitle = '', poster }: Omit<DownloadButtonProps, 'lang'>) {
  const nav = useNavigate();
  const hub = useHubDownloads();
  const [fallbackDone, setFallbackDone] = useState(false);

  const existing = hub.available ? hub.items.find((x) => x.url === url) : undefined;
  const isActive = existing?.status === 'downloading' || existing?.status === 'queued';
  const isPaused = existing?.status === 'paused';
  const isDone = existing?.status === 'completed' || fallbackDone;
  const isFailed = existing?.status === 'failed';
  const pct = existing ? itemPercent(existing) : fallbackDone ? 100 : 0;

  const press = async () => {
    if (hub.available || (!hub.checked && (await refreshHubDownloads()))) {
      if (existing) {
        nav('/downloads');
        return;
      }
      const ok = await startHubDownload({ url, title, titleKey, subtitle, poster });
      if (ok) {
        if (onPhone()) toast(settings.get().lang === 'bn' ? 'ডাউনলোড শুরু হয়েছে। চলতে থাকবে, জানালা বন্ধ করলেও ✓' : 'Download started. It goes on even when you close Janala ✓');
        return;
      }
    }
    triggerDirectDownload(url, fileName);
    setFallbackDone(true);
  };

  return { existing, isActive, isPaused, isDone, isFailed, fallbackDone, pct, press };
}

/**
 * Eye-catching Download button with a 100% full-height liquid progress fill
 * behind the button, sweeping shimmer sheen, glowing leading edge, and dynamic
 * near-completion emerald energy (Brand -> Amber -> Glowing Emerald).
 *
 * - On PC Hub (Windows/Mac/Linux): streams directly to disk via local Hub API
 *   with zero browser popup and live % · MB/s progress.
 * - On an Android phone (app 0.43): Android's download service, without leaving Janala.
 * - On the web and older apps: hands off cleanly to the OS/browser downloader.
 */
export function DownloadButton({ url, fileName, title, titleKey, subtitle = '', poster, lang }: DownloadButtonProps) {
  const { existing, isActive, isPaused, isDone, isFailed, fallbackDone, pct, press: handlePress } = useDownload({ url, fileName, title, titleKey, subtitle, poster });
  const speed = existing && isActive ? fmtSpeed(existing.speedBps) : '';

  const fillGradient = isDone
    ? 'linear-gradient(90deg, rgba(6,95,70,0.34), rgba(5,150,105,0.48))'
    : isPaused
      ? 'linear-gradient(90deg, rgba(120,53,15,0.28), rgba(180,83,9,0.40))'
      : isFailed
        ? 'linear-gradient(90deg, rgba(127,29,29,0.30), rgba(185,28,28,0.42))'
        : pct >= 75
          ? 'linear-gradient(90deg, rgba(15,118,110,0.40), rgba(16,185,129,0.58))'
          : 'linear-gradient(90deg, rgba(30,58,95,0.42), rgba(14,116,144,0.60))';

  const edgeColor = isPaused ? '#fbbf24' : pct >= 75 ? '#34d399' : '#38bdf8';
  const borderColor = isDone
    ? 'rgba(16,185,129,0.52)'
    : isActive || isPaused
      ? `${edgeColor}66`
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
        boxShadow: isActive && pct >= 75 ? '0 0 12px rgba(16,185,129,0.18)' : undefined,
      }}
      className="relative inline-flex h-[46px] cursor-pointer min-w-[144px] items-center justify-center gap-2 overflow-hidden rounded-xl border bg-white/[0.08] px-5 text-sm font-bold text-white backdrop-blur-md transition-all duration-200 hover:bg-white/[0.13] focus:outline-none focus-visible:ring-2 focus-visible:ring-white/70 active:scale-[0.98]"
    >
      <style>{`@keyframes janalaDlSheen{0%{transform:translateX(-120%) skewX(-18deg)}100%{transform:translateX(240%) skewX(-18deg)}}`}</style>
      {(isActive || isPaused || isDone || isFailed) && (
        <span
          aria-hidden="true"
          style={{
            width: `${isDone ? 100 : Math.max(isActive ? 3 : 0, pct)}%`,
            background: fillGradient,
            transition: 'width 380ms cubic-bezier(0.22, 1, 0.36, 1), background 400ms ease',
          }}
          className="pointer-events-none absolute inset-y-0 left-0 z-0 overflow-hidden"
        >
          {isActive && (
            <span
              style={{
                background: 'linear-gradient(90deg, transparent, rgba(255,255,255,0.14), transparent)',
                animation: 'janalaDlSheen 1.9s linear infinite',
              }}
              className="absolute inset-y-0 left-0 w-1/2"
            />
          )}
          {isActive && pct < 99 && (
            <span
              style={{
                background: edgeColor,
                boxShadow: `0 0 6px ${edgeColor}`,
              }}
              className="absolute inset-y-0 right-0 w-[2px] opacity-80"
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

/** The small download button beside one episode. It sits inside the episode's own button, so nothing it does may reach that one. */
export function EpisodeDownload({ lang, ...file }: DownloadButtonProps) {
  const { isActive, isPaused, isDone, isFailed, pct, press } = useDownload(file);
  const bn = lang === 'bn';
  const label = `${bn ? 'ডাউনলোড' : 'Download'} ${file.subtitle ?? ''}`.trim();
  const stop = (e: SyntheticEvent) => (e.stopPropagation(), e.preventDefault());
  return (
    <span
      role="button"
      tabIndex={-1}
      title={label}
      aria-label={label}
      onContextMenu={stop}
      onClick={(e) => (stop(e), void press())}
      className={`-my-1 -mr-2 grid h-11 w-11 shrink-0 cursor-pointer place-items-center rounded-full transition hover:bg-white/15 active:scale-90 ${isDone ? 'text-emerald-400' : isFailed ? 'text-red-400' : 'text-white/75'}`}
    >
      {isDone ? (
        <Check className="h-5 w-5" />
      ) : isActive || isPaused ? (
        <span className="text-[11px] font-bold tabular-nums">{pct}%</span>
      ) : (
        <Download className="h-5 w-5" />
      )}
    </span>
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

/** Phones: the round button on Home's top row, there once something was downloaded */
export function DownloadsRoundButton({ lang }: { lang: 'bn' | 'en' }) {
  const nav = useNavigate();
  const hub = useHubDownloads();
  if (!hub.available || !hub.items.length) return null;
  const label = lang === 'bn' ? 'ডাউনলোডস' : 'Downloads';
  const active = hub.items.some((x) => x.status === 'downloading' || x.status === 'queued');
  return (
    <button
      type="button"
      onClick={() => nav('/downloads')}
      title={label}
      aria-label={label}
      className="relative inline-flex h-9 w-9 shrink-0 items-center justify-center rounded-full border border-white/15 bg-ink-900 text-white transition active:scale-95"
    >
      <Download className="h-4 w-4 text-emerald-400" />
      {active && <span className="absolute right-0 top-0 h-2.5 w-2.5 animate-pulse rounded-full bg-emerald-400" />}
    </button>
  );
}
