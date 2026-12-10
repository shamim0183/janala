import { Check, Download, Loader2, X } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { openUrl } from '../../../lib/native';

interface DownloadButtonProps {
  url: string;
  fileName: string;
  lang: 'bn' | 'en';
}

type DlState = 'idle' | 'downloading' | 'done';

function fmtSpeed(bps: number): string {
  if (bps <= 0) return '';
  const mb = bps / (1024 * 1024);
  if (mb >= 1) return ` · ${mb.toFixed(1)} MB/s`;
  return ` · ${Math.round(bps / 1024)} KB/s`;
}

function triggerAnchor(href: string, name: string, openExternalFallback: boolean) {
  const a = document.createElement('a');
  a.href = href;
  a.download = name;
  a.target = '_blank';
  a.rel = 'noopener noreferrer';
  document.body.appendChild(a);
  a.click();
  a.remove();
  if (openExternalFallback) openUrl(href);
}

/**
 * Eye-catching Download button with a 100% full-height liquid progress fill
 * behind the button, sweeping shimmer sheen, glowing leading edge, and dynamic
 * near-completion emerald energy (Brand -> Amber -> Glowing Emerald).
 */
export function DownloadButton({ url, fileName, lang }: DownloadButtonProps) {
  const [state, setState] = useState<DlState>('idle');
  const [pct, setPct] = useState(0);
  const [speed, setSpeed] = useState('');
  const [fallbackNote, setFallbackNote] = useState(false);
  const abortRef = useRef<AbortController | null>(null);

  useEffect(() => {
    return () => {
      abortRef.current?.abort();
    };
  }, []);

  const handlePress = async () => {
    if (state === 'downloading') {
      abortRef.current?.abort();
      abortRef.current = null;
      setState('idle');
      setPct(0);
      setSpeed('');
      return;
    }

    setFallbackNote(false);
    setState('downloading');
    setPct(4);
    setSpeed('');

    const ac = new AbortController();
    abortRef.current = ac;

    try {
      const res = await fetch(url, { signal: ac.signal });
      if (!res.ok || !res.body) throw new Error(`HTTP ${res.status}`);

      const total = Number(res.headers.get('content-length') || 0);
      const reader = res.body.getReader();
      const chunks: Uint8Array[] = [];
      let received = 0;
      let lastBytes = 0;
      let lastTick = performance.now();

      while (true) {
        const { done, value } = await reader.read();
        if (done) break;
        if (value) {
          chunks.push(value);
          received += value.byteLength;
          const now = performance.now();
          if (now - lastTick >= 350) {
            const bps = ((received - lastBytes) / (now - lastTick)) * 1000;
            setSpeed(fmtSpeed(bps));
            lastBytes = received;
            lastTick = now;
            if (total > 0) {
              setPct(Math.max(4, Math.min(99, Math.round((received / total) * 100))));
            } else {
              // Indeterminate smooth ramp up to 92% when server omits Content-Length
              setPct((p) => Math.min(92, p + 4));
            }
          }
        }
      }

      const blob = new Blob(chunks as BlobPart[]);
      const blobUrl = URL.createObjectURL(blob);
      setPct(100);
      setSpeed('');
      setState('done');
      triggerAnchor(blobUrl, fileName, false);
      setTimeout(() => URL.revokeObjectURL(blobUrl), 60_000);
    } catch (err) {
      if ((err as Error)?.name === 'AbortError') return;
      // Seamless fallback for CORS-restricted BDIX hosts: hand off to browser/OS
      // downloader while giving crisp 0 -> 100% completion feedback on the card.
      triggerAnchor(url, fileName, true);
      setFallbackNote(true);
      setPct(100);
      setSpeed('');
      setState('done');
    } finally {
      abortRef.current = null;
    }
  };

  const isActive = state === 'downloading';
  const isDone = state === 'done';

  const fillGradient = isDone
    ? 'linear-gradient(90deg, rgba(5,150,105,0.42), rgba(34,197,94,0.62))'
    : pct >= 80
      ? 'linear-gradient(90deg, rgba(5,150,105,0.62), rgba(34,197,94,0.88))'
      : pct >= 50
        ? 'linear-gradient(90deg, rgba(245,158,11,0.62), rgba(16,185,129,0.86))'
        : 'linear-gradient(90deg, rgba(229,9,20,0.62), rgba(249,115,22,0.86))';

  const edgeColor = pct >= 80 ? '#4ade80' : pct >= 50 ? '#34d399' : '#fb923c';
  const borderColor = isDone
    ? 'rgba(34,197,94,0.65)'
    : isActive
      ? `${edgeColor}99`
      : 'rgba(255,255,255,0.16)';

  const label = isDone
    ? fallbackNote
      ? lang === 'bn'
        ? 'ডাউনলোড শুরু ✓'
        : 'Started ✓'
      : lang === 'bn'
        ? 'ডাউনলোডড ✓'
        : 'Downloaded ✓'
    : isActive
      ? `${pct}%${speed}`
      : lang === 'bn'
        ? 'ডাউনলোড'
        : 'Download';

  return (
    <button
      type="button"
      onClick={handlePress}
      title={isActive ? (lang === 'bn' ? 'বাতিল করতে ক্লিক করুন' : 'Click to cancel') : undefined}
      style={{
        borderColor,
        boxShadow: isActive && pct >= 80 ? '0 0 18px rgba(34,197,94,0.32)' : undefined,
      }}
      className="relative inline-flex min-w-[144px] items-center justify-center gap-2 overflow-hidden rounded-xl border bg-white/[0.08] px-5 py-3 text-sm font-bold text-white backdrop-blur-md transition-all duration-200 hover:bg-white/[0.13] focus:outline-none focus-visible:ring-2 focus-visible:ring-white/70 active:scale-[0.98]"
    >
      <style>{`@keyframes janalaDlSheen{0%{transform:translateX(-120%) skewX(-18deg)}100%{transform:translateX(240%) skewX(-18deg)}}`}</style>
      {(isActive || isDone) && (
        <span
          aria-hidden="true"
          style={{
            width: `${isDone ? 100 : Math.max(4, pct)}%`,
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
        ) : (
          <Download className="h-4 w-4" />
        )}
        <span>{label}</span>
        {isActive && <X className="ml-0.5 h-3.5 w-3.5 opacity-75" />}
      </span>
    </button>
  );
}
