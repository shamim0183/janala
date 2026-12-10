import { useEffect, useState } from 'react';
import { useLang } from '../../../lib/i18n';
import { useStore } from '../../../lib/store';

/** "Server scan complete": a card that rises at the bottom, a circle draws itself and a tick
 *  appears inside; gone after 3.5 s. Only stroke and transform animations (cheap on old TVs). */
export function ScanDone() {
  const done = useStore((s) => s.scanDone);
  const bn = useLang() === 'bn';
  const [show, setShow] = useState(false);
  useEffect(() => {
    if (!done || Date.now() - done.at > 5000) return;
    setShow(true);
    const id = setTimeout(() => setShow(false), 3500);
    return () => clearTimeout(id);
  }, [done]);
  // not over live TV or a playing video
  if (!show || !done || /^#\/(live|play)/.test(location.hash)) return null;
  return (
    <div className="pointer-events-none fixed inset-x-0 bottom-8 z-[70] flex justify-center px-4">
      <div className="jl-done flex items-center gap-4 rounded-2xl bg-ink-900/95 px-6 py-4 shadow-2xl ring-1 ring-white/10">
        <svg viewBox="0 0 52 52" className="h-12 w-12 shrink-0">
          <circle className="jl-done-c" cx="26" cy="26" r="24" fill="none" stroke="#22c55e" strokeWidth="3" />
          <path className="jl-done-p" fill="none" stroke="#fff" strokeWidth="4" strokeLinecap="round" strokeLinejoin="round" d="M15 27l7 7 15-16" />
        </svg>
        <div>
          <div className="text-lg font-bold">{bn ? 'স্ক্যান শেষ' : 'Scan complete'}</div>
          <div className="text-sm text-white/60">{bn ? 'নতুন মুভি আর সিরিজ দেখার জন্য তৈরি' : 'New movies & series are ready to watch'}</div>
        </div>
      </div>
    </div>
  );
}
