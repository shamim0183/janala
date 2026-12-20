import { Share2, Copy, Check } from 'lucide-react';
import { useState } from 'react';
import { Button } from './ui';
import { useLang } from '../lib/i18n';
import { openUrl } from '../lib/native';

import { siteLink } from '../lib/siteLink';

/** janalabd.cv, or Cloudflare's workers.dev address if the domain ever stops answering (see lib/siteLink) */
export const shareUrl = (): string => siteLink();

export function buildShareText(bn: boolean): string {
  return bn
    ? `🎬 জানালা (Janala) — বাংলাদেশের সব BDIX মুভি, সিরিজ আর লাইভ টিভি একদম ফ্রি ও বিজ্ঞাপনমুক্ত! (মোবাইল, পিসি, টিভি ও iPhone)\nডাউনলোড লিংক: ${shareUrl()}`
    : `🎬 Janala — Free & ad-free BDIX movies, series & Live TV for Android, PC, Samsung/LG TV & iPhone!\nDownload: ${shareUrl()}`;
}

export async function triggerNativeShare(bn: boolean): Promise<boolean> {
  const text = buildShareText(bn);
  if (typeof navigator !== 'undefined' && typeof navigator.share === 'function') {
    try {
      await navigator.share({ title: 'Janala — Free BDIX Movies & Live TV', text, url: shareUrl() });
      return true;
    } catch {
      return false;
    }
  }
  return false;
}

export function ShareJanalaModal({ open, onClose }: { open: boolean; onClose: () => void }) {
  const bn = useLang() === 'bn';
  const [copied, setCopied] = useState(false);
  if (!open) return null;

  const text = buildShareText(bn);
  const encodedText = encodeURIComponent(text);
  const encodedUrl = encodeURIComponent(shareUrl());

  const copyLink = () => {
    navigator.clipboard?.writeText(text).catch(() => {});
    setCopied(true);
    setTimeout(() => setCopied(false), 1800);
  };

  return (
    <div
      className="fixed inset-0 z-[120] flex items-center justify-center bg-black/80 p-4 backdrop-blur-sm"
      onClick={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div className="w-full max-w-md overflow-hidden rounded-3xl bg-ink-900 shadow-2xl ring-1 ring-white/15">
        <div className="h-1.5 w-full bg-gradient-to-r from-emerald-500 via-sky-500 to-brand" />
        <div className="space-y-4 p-5">
          <div className="flex items-start justify-between gap-3">
            <div>
              <h3 className="text-lg font-black text-white">
                {bn ? 'বন্ধুদের সাথে জানালা শেয়ার করুন' : 'Share Janala with Friends'}
              </h3>
              <p className="mt-0.5 text-xs text-white/65">
                {bn
                  ? 'ভালো লাগলে হোয়াটসঅ্যাপ, টেলিগ্রাম বা ফেসবুকে শেয়ার করে সবাইকে জানান ❤️'
                  : 'Love Janala? Share it on WhatsApp, Telegram, or Facebook ❤️'}
              </p>
            </div>
            <button
              type="button"
              onClick={onClose}
              className="rounded-full bg-white/10 px-2.5 py-1 text-xs font-bold text-white/75 hover:bg-white/20"
            >
              ✕
            </button>
          </div>

          <div className="rounded-xl bg-black/45 p-3 text-xs leading-relaxed text-white/80 ring-1 ring-white/10">
            {text}
          </div>

          <div className="grid grid-cols-2 gap-2">
            <button
              type="button"
              onClick={() => openUrl(`https://wa.me/?text=${encodedText}`)}
              className="flex items-center justify-center gap-2 rounded-xl bg-[#25D366]/20 px-3 py-2.5 text-xs font-extrabold text-[#4ade80] ring-1 ring-[#25D366]/45 transition hover:bg-[#25D366]/30"
            >
              💬 WhatsApp
            </button>
            <button
              type="button"
              onClick={() => openUrl(`https://t.me/share/url?url=${encodedUrl}&text=${encodeURIComponent(bn ? '🎬 জানালা — সব BDIX মুভি, সিরিজ ও লাইভ টিভি একদম ফ্রি!' : '🎬 Janala — Free & ad-free BDIX movies & Live TV!')}`)}
              className="flex items-center justify-center gap-2 rounded-xl bg-[#229ED9]/20 px-3 py-2.5 text-xs font-extrabold text-[#38bdf8] ring-1 ring-[#38bdf8]/45 transition hover:bg-[#229ED9]/30"
            >
              ✈️ Telegram
            </button>
            <button
              type="button"
              onClick={() => openUrl(`https://www.facebook.com/sharer/sharer.php?u=${encodedUrl}`)}
              className="flex items-center justify-center gap-2 rounded-xl bg-[#1877F2]/20 px-3 py-2.5 text-xs font-extrabold text-[#60a5fa] ring-1 ring-[#1877F2]/45 transition hover:bg-[#1877F2]/30"
            >
              📘 Facebook
            </button>
            <button
              type="button"
              onClick={copyLink}
              className="flex items-center justify-center gap-1.5 rounded-xl bg-white/10 px-3 py-2.5 text-xs font-extrabold text-white ring-1 ring-white/20 transition hover:bg-white/20"
            >
              {copied ? <Check className="h-3.5 w-3.5 text-emerald-400" /> : <Copy className="h-3.5 w-3.5" />}
              {copied ? (bn ? 'কপি হয়েছে ✓' : 'Copied ✓') : bn ? 'লিংক কপি' : 'Copy Link'}
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}

export function ShareJanalaCard() {
  const bn = useLang() === 'bn';
  const [open, setOpen] = useState(false);

  const onShare = async () => {
    const shared = await triggerNativeShare(bn);
    if (!shared) setOpen(true);
  };

  return (
    <>
      <div className="space-y-4 rounded-3xl bg-ink-900 p-5 ring-1 ring-white/10">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h3 className="text-base font-extrabold text-white">
              {bn ? 'বন্ধুদের সাথে জানালা শেয়ার করুন' : 'Share Janala with Friends'}
            </h3>
            <p className="mt-0.5 text-xs text-white/60">
              {bn
                ? 'WhatsApp, Telegram, Facebook বা লিংক কপি করে সহজেই শেয়ার করুন'
                : 'Share in 1 tap via WhatsApp, Telegram, Facebook, or Copy Link'}
            </p>
          </div>
          <Button variant="primary" icon={<Share2 className="h-4 w-4" />} onPress={onShare}>
            {bn ? 'শেয়ার করুন' : 'Share'}
          </Button>
        </div>
      </div>
      <ShareJanalaModal open={open} onClose={() => setOpen(false)} />
    </>
  );
}

export function ShareCornerButton() {
  const bn = useLang() === 'bn';
  const [open, setOpen] = useState(false);

  const onShare = async () => {
    const shared = await triggerNativeShare(bn);
    if (!shared) setOpen(true);
  };

  return (
    <>
      <button
        type="button"
        onClick={onShare}
        title={bn ? 'জানালা শেয়ার করুন' : 'Share Janala'}
        aria-label={bn ? 'জানালা শেয়ার করুন' : 'Share Janala'}
        className="inline-flex h-9 w-9 shrink-0 items-center justify-center gap-1.5 rounded-full bg-white/10 text-xs font-bold text-white/90 ring-1 ring-white/20 backdrop-blur-md transition hover:bg-white/20 active:scale-95 sm:w-auto sm:px-3"
      >
        <Share2 className="h-4 w-4 sm:h-3.5 sm:w-3.5" />
        <span className="hidden sm:inline">{bn ? 'শেয়ার' : 'Share'}</span>
      </button>
      <ShareJanalaModal open={open} onClose={() => setOpen(false)} />
    </>
  );
}
