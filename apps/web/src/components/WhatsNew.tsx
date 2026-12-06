/**
 * "What's new" card, in Bangla, shown once after each update. Ends with where to report a
 * problem: the Telegram group (a button on phones, a QR code on TVs — point the phone camera at it).
 * To show a new list after the next update, change NEWS_ID and the points below (newest first;
 * keep the biggest older ones too, for people who skipped an update).
 */
import { Send, Sparkles } from 'lucide-react';
import { getCurrentFocusKey, ROOT_FOCUS_KEY, setFocus } from '@noriginmedia/norigin-spatial-navigation';
import { useEffect, useState } from 'react';
import { backGuard, openUrl } from '../lib/native';
import { isTV } from '../lib/platform';
import { settings } from '../lib/settings';
import { Button, Zone } from './ui';

const NEWS_ID = '2026-12-07b';
const TELEGRAM = 'https://t.me/+81JRX2cBNJFhNWM1';
const SEEN = 'janala:news-seen';

const POINTS = [
  'নতুন "আমার তালিকা" — টিভির মেনুতে Watch later আর Favourite এক জায়গায়',
  'লাইভ টিভি নতুন করে সাজানো: ক্যাটাগরিতে গেলেই খোলে, সব চ্যানেল সমান মাপে, যেটা চলছে তাতে LIVE লেখা',
  'টিভিতে রিমোট একবারে একটা করে কার্ডে যায়, বাছাই করা কার্ডে লাল বর্ডার — ক্যাটাগরি আর সালেও একই রং',
  'মুভির পেজে লেখা আর পোস্টারের মাঝে সুন্দর ফাঁকা জায়গা (পুরনো Samsung টিভিতেও)',
  'মেনু আর রিমোট কখনো আটকে যাবে না — লাইভ টিভিতে মেনু নিজে নড়বে না',
  'Samsung টিভিতে মুভি ও লাইভ টিভি টিভির নিজস্ব প্লেয়ারে — MKV, HEVC আটকাবে না',
  'সার্ভার একবার খুঁজে আপনার ইন্টারনেটের (ISP) নামে সেভ থাকে — বারবার স্ক্যান নেই',
];

export function WhatsNew({ hidden }: { hidden?: boolean }) {
  const [open, setOpen] = useState(false);
  useEffect(() => {
    let seen = '';
    try {
      seen = localStorage.getItem(SEEN) ?? '';
    } catch {
      /* no storage */
    }
    if (seen === NEWS_ID) return;
    // a brand-new install has nothing "new" to read about: just remember this version
    if (!settings.get().onboarded) {
      close();
      return;
    }
    const id = window.setTimeout(() => setOpen(true), 2500); // after the intro, once the home screen is up
    return () => clearTimeout(id);
  }, []);
  useEffect(() => {
    if (!open) return;
    // the remote's cursor goes onto "ঠিক আছে" even if it was in the side menu (Android TV / Samsung)
    const before = getCurrentFocusKey();
    const grab = () => {
      try {
        setFocus('NEWS_OK');
      } catch {
        /* not mounted yet */
      }
    };
    const t1 = window.setTimeout(grab, 30);
    const t2 = window.setTimeout(grab, 400);
    const prev = backGuard.fn;
    backGuard.fn = () => (close(), true);
    return () => {
      clearTimeout(t1);
      clearTimeout(t2);
      backGuard.fn = prev;
      // closed: the cursor goes back where it was (or onto the page), never left on a vanished button
      window.setTimeout(() => {
        try {
          setFocus(before && before !== 'NEWS_OK' ? before : ROOT_FOCUS_KEY);
        } catch {
          /* ignore */
        }
        // nothing focused before (or it's gone): the side menu, on the page you are on
        if (!document.querySelector('.is-focused'))
          try {
            setFocus(isTV() ? 'NAV' : ROOT_FOCUS_KEY);
          } catch {
            /* ignore */
          }
      }, 30);
    };
  }, [open]);
  function close() {
    setOpen(false);
    try {
      localStorage.setItem(SEEN, NEWS_ID);
    } catch {
      /* no storage */
    }
  }
  if (!open || hidden) return null;
  const tv = isTV();
  return (
    <div className="jl-news-bg fixed inset-0 z-[95] grid place-items-center bg-black/80 p-4" onClick={close}>
      <Zone trap className="jl-news jl-modal relative max-h-[94vh] w-full max-w-3xl overflow-auto rounded-3xl bg-ink-900 shadow-2xl ring-1 ring-white/10">
        <div onClick={(e) => e.stopPropagation()}>
          {/* brand stripe + soft glow */}
          <div className="h-1.5 w-full bg-gradient-to-r from-brand via-amber-400 to-bd-green" />
          <div className="pointer-events-none absolute -top-24 left-1/2 h-48 w-[28rem] -translate-x-1/2 rounded-full bg-brand/25 blur-3xl" />
          <div className="relative p-5 md:px-8 md:py-6">
            <div className="flex items-center gap-4">
              <div className="jl-news-icon grid h-12 w-12 shrink-0 place-items-center rounded-2xl bg-gradient-to-br from-brand to-amber-400 text-white shadow-lg shadow-brand/30">
                <Sparkles className="h-6 w-6" />
              </div>
              <div>
                <div className="text-xs font-bold uppercase tracking-[0.2em] text-amber-400">নতুন আপডেট</div>
                <h2 className="bg-gradient-to-r from-white to-white/80 bg-clip-text text-2xl font-black text-transparent">জানালায় নতুন যা এসেছে</h2>
                <p className="text-sm text-white/55">আপনাদের মতামত থেকেই এই আপডেট ❤️</p>
              </div>
            </div>
            <ul className="mt-3 space-y-1">
              {POINTS.map((p, i) => (
                <li key={p} className="jl-news-li flex gap-3 rounded-xl px-3 py-1 text-[0.95rem] leading-snug text-white/90 odd:bg-white/[0.03]" style={{ animationDelay: `${250 + i * 90}ms` }}>
                  <span className="mt-[0.45rem] h-2 w-2 shrink-0 rounded-full bg-gradient-to-br from-brand to-amber-400 shadow-[0_0_8px] shadow-brand/70" />
                  <span>{p}</span>
                </li>
              ))}
            </ul>
            <div className="mt-3">
              <div
                className="jl-news-li flex min-w-0 items-center gap-4 rounded-2xl border border-sky-400/25 bg-gradient-to-r from-sky-500/15 to-sky-500/5 p-3"
                style={{ animationDelay: `${300 + POINTS.length * 90}ms` }}
              >
                <img src="telegram-qr.png" alt="Telegram QR" width={tv ? 88 : 84} height={tv ? 88 : 84} className="shrink-0 rounded-xl bg-white p-1.5 shadow-lg" />
                <div className="min-w-0">
                  <div className="flex items-center gap-2 font-bold text-white">
                    <Send className="h-4 w-4 shrink-0 text-sky-400" />
                    কোনো সমস্যা হলে Telegram গ্রুপে জানান
                  </div>
                  <p className="mt-1 text-sm text-white/60">{tv ? 'ফোনের ক্যামেরা দিয়ে QR কোডটা স্ক্যান করুন' : 'নিচের বাটনে চাপুন, অথবা QR কোড স্ক্যান করুন'}</p>
                  <p className="mt-1 truncate text-sm font-semibold text-sky-400">t.me/+81JRX2cBNJFhNWM1</p>
                </div>
              </div>
              {/* the buttons get their own row under the Telegram box (they touched it before) */}
              <div className="mt-4 flex flex-wrap items-center justify-center border-t border-white/10 pt-4">
                <Button autoFocus focusKey="NEWS_OK" variant="danger" onPress={close} className="mx-1.5 min-w-[11rem] justify-center px-10 text-base font-bold">
                  ঠিক আছে
                </Button>
                {!tv && (
                  <Button variant="glass" icon={<Send className="h-4 w-4" />} onPress={() => (openUrl(TELEGRAM), close())} className="mx-1.5">
                    Telegram গ্রুপে যান
                  </Button>
                )}
              </div>
            </div>
          </div>
        </div>
      </Zone>
    </div>
  );
}
