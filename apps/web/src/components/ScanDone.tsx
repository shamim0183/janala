import { useEffect, useState } from 'react';
import { useLang } from '../lib/i18n';
import { useStore } from '../lib/store';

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
  if (!show || !done) return null;
  const n = (x: number) => x.toLocaleString(bn ? 'bn-BD' : 'en-US');
  return (
    <div className="pointer-events-none fixed inset-x-0 bottom-8 z-[70] flex justify-center px-4">
      <div className="jl-done flex items-center gap-4 rounded-2xl bg-ink-900/95 px-6 py-4 shadow-2xl ring-1 ring-white/10">
        <svg viewBox="0 0 52 52" className="h-12 w-12 shrink-0">
          <circle className="jl-done-c" cx="26" cy="26" r="24" fill="none" stroke="#22c55e" strokeWidth="3" />
          <path className="jl-done-p" fill="none" stroke="#fff" strokeWidth="4" strokeLinecap="round" strokeLinejoin="round" d="M15 27l7 7 15-16" />
        </svg>
        <div>
          <div className="text-lg font-bold">{bn ? 'সার্ভার স্ক্যান শেষ' : 'Server scan complete'}</div>
          <div className="text-sm text-white/60">
            {bn ? `${n(done.servers)}টা সার্ভার · ${n(done.titles)}টা টাইটেল তৈরি` : `${n(done.servers)} servers · ${n(done.titles)} titles ready`}
          </div>
        </div>
      </div>
    </div>
  );
}
