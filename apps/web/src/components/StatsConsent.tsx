/**
 * One-time question (Bangladesh PDPO 2025: explicit consent): may Janala send anonymous statistics
 * (watch minutes per hour, device model) that are only ever shown as totals (e.g. "40 % watch on TV")?
 * Until the viewer says yes, only the daily random device count is sent (needed to run the service).
 * Same question and storage meaning as Janala Next. Changeable in Settings.
 */
import { useEffect, useState } from 'react';
import { useSyncExternalStore } from 'react';
import { openUrl } from '../lib/native';
import { settings } from '../lib/settings';
import { Button, Zone } from './ui';

export const PRIVACY_URL = 'https://janalabd.cv/privacy.html';

export function StatsConsent({ hidden }: { hidden?: boolean }) {
  const s = useSyncExternalStore(settings.subscribe, settings.get);
  const [free, setFree] = useState(false);
  // wait until no other pop-up (What's new, posts) is open and the player isn't showing
  useEffect(() => {
    if (s.shareStats !== undefined) return;
    const t = setInterval(() => setFree(!document.querySelector('.jl-modal:not(.jl-consent)') && !/#\/(play|live)/.test(location.hash)), 2500);
    return () => clearInterval(t);
  }, [s.shareStats]);
  if (hidden || s.shareStats !== undefined || !free) return null;
  const bn = s.lang === 'bn';
  const L = (en: string, b: string) => (bn ? b : en);
  return (
    <div className="fixed inset-0 z-[90] grid place-items-center bg-black/70 p-4">
      <Zone trap className="jl-modal jl-consent w-full max-w-lg rounded-3xl bg-[#121218] p-6 shadow-2xl ring-1 ring-white/10">
        <p className="text-lg font-extrabold">{L('Help make Janala better?', 'জানালাকে আরও ভালো করতে সাহায্য করবেন?')}</p>
        <p className="mt-2 text-sm leading-relaxed text-white/70">
          {L(
            'Janala can send anonymous statistics: how long and at what hour videos are watched, and the device model. They are only ever used as totals (e.g. “40 % watch on TV”) to improve Janala and in summary reports for partners. Never your name, phone, IP or which videos you watched.',
            'জানালা কিছু নাম-পরিচয়হীন পরিসংখ্যান পাঠাতে পারে: কতক্ষণ আর কোন ঘণ্টায় দেখা হয়, আর ডিভাইসের মডেল। এগুলো শুধু মোট হিসাবে ব্যবহার হয় (যেমন “৪০% TV-তে দেখে”) — জানালা উন্নত করতে আর পার্টনারদের সারাংশ রিপোর্টে। আপনার নাম, ফোন, IP বা কোন ভিডিও দেখেছেন — কখনো না।',
          )}
        </p>
        <div className="mt-5 flex flex-wrap gap-3">
          <Button autoFocus onPress={() => settings.set({ shareStats: true })}>{L('Yes, allow', 'হ্যাঁ, দিন')}</Button>
          <Button variant="glass" onPress={() => settings.set({ shareStats: false })}>{L('No thanks', 'না, ধন্যবাদ')}</Button>
          <Button variant="ghost" onPress={() => void openUrl(PRIVACY_URL)}>{L('Privacy policy', 'গোপনীয়তা নীতি')}</Button>
        </div>
        <p className="mt-3 text-xs text-white/40">{L('You can change this any time in Settings.', 'যেকোনো সময় Settings-এ বদলাতে পারবেন।')}</p>
      </Zone>
    </div>
  );
}
