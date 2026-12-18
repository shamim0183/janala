/**
 * "My videos" (same as Janala Next): open a movie from this phone / PC, add your own subtitle, pick it
 * up again later. One big "Open a video" button first (focused first on a TV remote), then Recent.
 */
import { ArrowLeft, Captions, FileVideo, Play, X } from 'lucide-react';
import { useEffect } from 'react';
import { useNavigate } from 'react-router-dom';
import { setFocus } from '@noriginmedia/norigin-spatial-navigation';
import { F, Zone } from '../../../components/ui';
import { useLang } from '../../../lib/i18n';
import {
  canPickFiles,
  forget,
  mediaFileOf,
  niceName,
  pickSameFile,
  pickSubtitle,
  pickVideo,
  progressKeyOf,
  removeSubtitle,
  sizeLabel,
  useLocalVideos,
  type LocalVideo,
} from '../../../lib/localVideos';
import { isAndroid } from '../../../lib/platform';
import { toast, useStore } from '../../../lib/store';
import { setPlayback } from '../../playback/presentation/PlayerPage';

function fmt(s: number) {
  const h = Math.floor(s / 3600),
    m = Math.floor((s % 3600) / 60),
    x = Math.floor(s % 60);
  return (h ? h + ':' + String(m).padStart(2, '0') : String(m)) + ':' + String(x).padStart(2, '0');
}

export function MyVideosPage() {
  const nav = useNavigate();
  const bn = useLang() === 'bn';
  const L = (en: string, b: string) => (bn ? b : en);
  const list = useLocalVideos();
  const progress = useStore((s) => s.progress);

  useEffect(() => {
    const id = window.setTimeout(() => setFocus('MYV-OPEN'), 60);
    return () => clearTimeout(id);
  }, []);

  const play = async (v: LocalVideo, file?: File) => {
    const mf = await mediaFileOf(v, file);
    if (!mf.url) return;
    setPlayback({ file: mf, alternatives: [], title: niceName(v.name), label: niceName(v.name), progressKey: progressKeyOf(v.id) });
    nav('/play');
  };

  const open = async () => {
    const r = await pickVideo();
    if (r === 'cancel') return;
    if (r === 'unsupported') return toast(L('This device has no file picker. Open the video on a phone or PC.', 'এই ডিভাইসে ফাইল বাছাইয়ের ব্যবস্থা নেই। ভিডিওটা ফোন বা PC-তে খুলুন।'), 'err');
    if (r === 'notVideo') return toast(L('That is not a video file (mp4, mkv, avi …)', 'এটা ভিডিও ফাইল নয় (mp4, mkv, avi …)'), 'err');
    await play(r.video, r.file);
  };

  const again = async (v: LocalVideo) => {
    if (v.uri) return play(v); // Android: the lasting grant still opens it
    // PC / web: the browser needs the file once more (same name + size → same place, same subtitle)
    toast(L(`Choose “${v.name}” again`, `“${v.name}” ফাইলটা আবার বেছে নিন`));
    const f = await pickSameFile(v);
    if (f === 'cancel') return;
    if (f === 'other') return toast(L('That is a different file. Open it with the big button above.', 'এটা অন্য ফাইল। উপরের বড় বোতাম দিয়ে খুলুন।'), 'err');
    await play(v, f);
  };

  const addSub = async (v: LocalVideo) => {
    const r = await pickSubtitle(v);
    if (r === 'cancel') return;
    if (r === 'unsupported') return toast(L('Could not open a file picker', 'ফাইল বাছাই খোলা গেল না'), 'err');
    if (r === 'notSub') return toast(L('Choose a .srt, .ass or .vtt file', '.srt, .ass বা .vtt ফাইল বেছে নিন'), 'err');
    toast(L(`Subtitle added: ${r.ok}`, `সাবটাইটেল যোগ হয়েছে: ${r.ok}`), 'ok');
  };

  return (
    <Zone className="mx-auto max-w-3xl px-4 pb-24 pt-6 sm:px-8">
      <div className="mb-6 flex items-center gap-3">
        <F
          onPress={() => nav(-1)}
          className="inline-flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-white/15 bg-white/[0.06] text-white hover:bg-white/15 [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
        >
          <ArrowLeft className="h-5 w-5" />
        </F>
        <h1 className="text-2xl font-black tracking-tight text-white">{L('My videos', 'আমার ভিডিও')}</h1>
      </div>

      {canPickFiles() ? (
        <F
          focusKey="MYV-OPEN"
          onPress={open}
          className="flex w-full cursor-pointer items-center gap-4 rounded-2xl border border-brand/50 bg-gradient-to-br from-brand/25 to-[#16161d] p-5 text-left transition hover:border-brand [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
        >
          <span className="grid h-14 w-14 shrink-0 place-items-center rounded-2xl bg-brand text-white">
            <FileVideo className="h-8 w-8" />
          </span>
          <span className="min-w-0 flex-1">
            <span className="block text-lg font-black text-white">{L('Open a video from this device', 'এই ডিভাইস থেকে ভিডিও খুলুন')}</span>
            <span className="mt-1 block text-sm leading-snug text-white/70">
              {L(
                'mp4, mkv, avi, mov … downloaded anywhere. Plays in Janala with your own subtitles. Nothing is uploaded. Tall videos play upright.',
                'mp4, mkv, avi, mov … যেখান থেকেই নামানো হোক। জানালাতেই চলবে, নিজের সাবটাইটেলসহ। কোথাও আপলোড হয় না। খাড়া ভিডিও খাড়াভাবেই চলবে।',
              )}
            </span>
          </span>
        </F>
      ) : (
        <p className="rounded-2xl bg-white/[0.06] p-5 text-white/70">
          {L('This TV can’t open files. Open your video on a phone or PC with Janala.', 'এই TV-তে ফাইল খোলা যায় না। ফোন বা PC-তে জানালা দিয়ে ভিডিওটা খুলুন।')}
        </p>
      )}

      {list.length > 0 ? (
        <>
          <h2 className="mb-2 mt-7 text-sm font-bold tracking-wide text-amber-400">{L('Recently opened', 'সম্প্রতি খোলা')}</h2>
          <div className="space-y-2">
            {list.map((v) => {
              const p = progress[progressKeyOf(v.id)];
              const frac = p && p.dur > 0 && p.pos > 0 ? Math.min(1, p.pos / p.dur) : 0;
              const meta = [sizeLabel(v.size), p?.pos ? L(`stopped at ${fmt(p.pos)}`, `${fmt(p.pos)}-এ থেমেছিলেন`) : '', v.subName ? '💬 ' + v.subName : '']
                .filter(Boolean)
                .join(' · ');
              return (
                <div key={v.id} className="flex items-center gap-1 rounded-2xl bg-[#101016] pr-1">
                  <F
                    onPress={() => again(v)}
                    className="flex min-w-0 flex-1 cursor-pointer items-center gap-3 rounded-2xl p-3 text-left hover:bg-white/[0.05] [&.is-focused]:bg-white/[0.1] [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
                  >
                    <Play className="h-8 w-8 shrink-0 text-white/70" />
                    <span className="min-w-0 flex-1">
                      <span className="line-clamp-2 block font-semibold text-white">{v.name}</span>
                      {meta && <span className="mt-0.5 block truncate text-xs text-white/50">{meta}</span>}
                      {frac > 0 && (
                        <span className="mt-2 block h-1 overflow-hidden rounded bg-white/10">
                          <span className="block h-full bg-brand" style={{ width: `${Math.round(frac * 100)}%` }} />
                        </span>
                      )}
                    </span>
                  </F>
                  {(isAndroid() || canPickFiles()) && (
                    <F
                      onPress={() => {
                        if (!v.subName) return addSub(v);
                        removeSubtitle(v);
                        toast(L('Subtitle removed', 'সাবটাইটেল সরানো হয়েছে'));
                      }}
                      title={v.subName ? L('Remove my subtitle', 'আমার সাবটাইটেল সরান') : L('Add my subtitle (.srt .ass .vtt)', 'নিজের সাবটাইটেল যোগ করুন (.srt .ass .vtt)')}
                      className={`grid h-11 w-11 shrink-0 cursor-pointer place-items-center rounded-xl hover:bg-white/10 [&.is-focused]:bg-white/20 [&.is-focused]:ring-[3px] [&.is-focused]:ring-white ${v.subName ? 'text-emerald-400' : 'text-white/60'}`}
                    >
                      <Captions className="h-5 w-5" />
                    </F>
                  )}
                  <F
                    onPress={() => forget(v.id)}
                    title={L('Remove from this list (the file stays)', 'তালিকা থেকে সরান (ফাইল মুছবে না)')}
                    className="grid h-11 w-11 shrink-0 cursor-pointer place-items-center rounded-xl text-white/40 hover:bg-white/10 [&.is-focused]:bg-white/20 [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
                  >
                    <X className="h-5 w-5" />
                  </F>
                </div>
              );
            })}
          </div>
          <p className="mt-3 text-xs text-white/40">
            {L('💬 adds your own subtitle to a video. × only takes it off this list.', '💬 দিয়ে ভিডিওতে নিজের সাবটাইটেল যোগ করুন। × শুধু তালিকা থেকে সরায়, ফাইল মোছে না।')}
          </p>
        </>
      ) : (
        <p className="mt-6 text-center text-sm text-white/40">{L('Videos you open show up here, with where you stopped.', 'যে ভিডিও খুলবেন, সেটা এখানে থাকবে, কোথায় থেমেছিলেন সহ।')}</p>
      )}
    </Zone>
  );
}
