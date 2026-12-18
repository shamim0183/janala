/**
 * "My videos" on Home, so people actually find it (same as Janala Next):
 *  • before they ever used it: a small "New" card (once; ✕ hides it for good)
 *  • after: a row of their own videos with where they stopped, + "Open / all" → /myvideos
 * Hidden where files can't be picked (Samsung / LG) and when switched off in Customize ("my-videos").
 */
import { FileVideo, FolderOpen, Play, Plus, X } from 'lucide-react';
import { useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { F, Zone } from '../../../components/ui';
import { useLang } from '../../../lib/i18n';
import { canPickFiles, mediaFileOf, niceName, pickSameFile, pickVideo, progressKeyOf, sizeLabel, useLocalVideos, type LocalVideo } from '../../../lib/localVideos';
import { toast, useStore } from '../../../lib/store';
import { setPlayback } from '../../playback/presentation/PlayerPage';

const TIP = 'janala:my-videos-tip-done';

function fmt(s: number) {
  const h = Math.floor(s / 3600),
    m = Math.floor((s % 3600) / 60),
    x = Math.floor(s % 60);
  return (h ? h + ':' + String(m).padStart(2, '0') : String(m)) + ':' + String(x).padStart(2, '0');
}

/** open-and-play helpers shared by the Home card and the website welcome screen */
export function useLocalPlay() {
  const nav = useNavigate();
  const bn = useLang() === 'bn';
  const L = (en: string, b: string) => (bn ? b : en);
  const play = async (v: LocalVideo, file?: File) => {
    const mf = await mediaFileOf(v, file);
    if (!mf.url) return;
    setPlayback({ file: mf, alternatives: [], title: niceName(v.name), label: niceName(v.name), progressKey: progressKeyOf(v.id) });
    nav('/play');
  };
  const again = async (v: LocalVideo) => {
    if (v.uri) return play(v);
    toast(L(`Choose “${v.name}” again`, `“${v.name}” ফাইলটা আবার বেছে নিন`));
    const f = await pickSameFile(v);
    if (f === 'cancel') return;
    if (f === 'other') return toast(L('That is a different file.', 'এটা অন্য ফাইল।'), 'err');
    await play(v, f);
  };
  const open = async () => {
    const r = await pickVideo();
    if (r === 'cancel') return;
    if (r === 'unsupported') return toast(L('This device has no file picker.', 'এই ডিভাইসে ফাইল বাছাইয়ের ব্যবস্থা নেই।'), 'err');
    if (r === 'notVideo') return toast(L('That is not a video file (mp4, mkv, avi …)', 'এটা ভিডিও ফাইল নয় (mp4, mkv, avi …)'), 'err');
    await play(r.video, r.file);
  };
  return { play, again, open };
}

export function MyVideosHome() {
  const nav = useNavigate();
  const bn = useLang() === 'bn';
  const L = (en: string, b: string) => (bn ? b : en);
  const list = useLocalVideos();
  const progress = useStore((s) => s.progress);
  const [tipDone, setTipDone] = useState(() => {
    try {
      return localStorage.getItem(TIP) === '1';
    } catch {
      return false;
    }
  });
  const { again, open } = useLocalPlay();
  if (!canPickFiles()) return null;

  if (list.length) {
    return (
      <section className="row-section mb-6 md:mb-9">
        <div className="mb-2 flex items-center gap-2 px-4 md:px-12">
          <FileVideo className="h-5 w-5 text-amber-400" />
          <h2 className="flex-1 text-lg font-bold text-white md:text-xl">{L('My videos', 'আমার ভিডিও')}</h2>
          <F
            onPress={() => nav('/myvideos')}
            className="inline-flex cursor-pointer items-center gap-1 rounded-full px-3 py-1.5 text-sm font-semibold text-white/80 hover:bg-white/10 [&.is-focused]:bg-white/15 [&.is-focused]:ring-2 [&.is-focused]:ring-white"
          >
            <Plus className="h-4 w-4" />
            {L('Open / all', 'খুলুন / সব')}
          </F>
        </div>
        <Zone className="no-scrollbar flex gap-3 overflow-x-auto px-4 pb-2 md:px-12">
          {list.slice(0, 12).map((v) => {
            const p = progress[progressKeyOf(v.id)];
            const frac = p && p.dur > 0 && p.pos > 0 ? Math.min(1, p.pos / p.dur) : 0;
            return (
              <F
                key={v.id}
                onPress={() => again(v)}
                className="flex h-24 w-56 shrink-0 cursor-pointer flex-col rounded-2xl bg-[#101016] p-3 text-left hover:bg-white/[0.06] [&.is-focused]:bg-white/[0.1] [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
              >
                <span className="flex items-start gap-2">
                  <Play className="mt-0.5 h-5 w-5 shrink-0 text-white/70" />
                  <span className="line-clamp-2 text-sm font-semibold leading-snug text-white">{v.name}</span>
                </span>
                <span className="mt-auto block text-xs text-white/50">{p?.pos ? L(`stopped at ${fmt(p.pos)}`, `${fmt(p.pos)}-এ থেমেছিলেন`) : sizeLabel(v.size)}</span>
                {frac > 0 && (
                  <span className="mt-1.5 block h-1 overflow-hidden rounded bg-white/10">
                    <span className="block h-full bg-brand" style={{ width: `${Math.round(frac * 100)}%` }} />
                  </span>
                )}
              </F>
            );
          })}
        </Zone>
      </section>
    );
  }

  if (tipDone) return null;
  const hide = () => {
    try {
      localStorage.setItem(TIP, '1');
    } catch {
      /* private mode */
    }
    setTipDone(true);
  };
  return (
    <Zone className="mb-6 px-4 md:mb-9 md:px-12">
      <div className="flex items-start gap-3 rounded-2xl border border-brand/40 bg-gradient-to-r from-brand/20 to-[#16161d] p-4">
        <FileVideo className="mt-0.5 h-7 w-7 shrink-0 text-amber-400" />
        <div className="min-w-0 flex-1">
          <div className="flex items-center gap-2">
            <span className="rounded bg-amber-400 px-1.5 text-[0.625rem] font-black text-black">{L('NEW', 'নতুন')}</span>
            <span className="truncate font-extrabold text-white">{L('Watch your own videos in Janala', 'ফোনের যেকোনো ভিডিও জানালায় দেখুন')}</span>
          </div>
          <p className="mt-1 text-sm leading-snug text-white/70">
            {L('Downloaded movies, camera or WhatsApp videos — with your own subtitles. No BDIX needed.', 'নামানো সিনেমা, ক্যামেরা বা WhatsApp-এর ভিডিও — নিজের সাবটাইটেলসহ। BDIX লাগবে না।')}
          </p>
          <div className="mt-3 flex flex-wrap gap-2">
            <F
              onPress={open}
              className="inline-flex cursor-pointer items-center gap-2 rounded-xl bg-brand px-4 py-2 text-sm font-bold text-white [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
            >
              <FolderOpen className="h-4 w-4" />
              {L('Open a video', 'ভিডিও খুলুন')}
            </F>
            <F
              onPress={() => nav('/myvideos')}
              className="inline-flex cursor-pointer items-center rounded-xl px-3 py-2 text-sm font-semibold text-white/80 hover:bg-white/10 [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
            >
              {L('My videos', 'আমার ভিডিও')}
            </F>
          </div>
        </div>
        <F
          onPress={hide}
          title={L('Hide this', 'এটা লুকান')}
          className="grid h-9 w-9 shrink-0 cursor-pointer place-items-center rounded-lg text-white/40 hover:bg-white/10 [&.is-focused]:ring-2 [&.is-focused]:ring-white"
        >
          <X className="h-5 w-5" />
        </F>
      </div>
    </Zone>
  );
}
