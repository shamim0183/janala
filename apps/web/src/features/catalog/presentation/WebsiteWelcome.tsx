/**
 * The website opened without Janala Hub: a browser can't reach BDIX servers, so instead of an empty
 * Home it shows two clear ways in:
 *  • In Bangladesh → get the app / PC Hub (all BDIX movies, series, live TV)
 *  • Abroad / no BDIX → play your own video right here, with your own subtitles
 */
import { Download, FileVideo, FolderOpen, Globe2, Wifi } from 'lucide-react';
import { useNavigate } from 'react-router-dom';
import { Logo } from '../../../components/Nav';
import { F, Zone } from '../../../components/ui';
import { useLang } from '../../../lib/i18n';
import { useLocalVideos } from '../../../lib/localVideos';
import { useLocalPlay } from '../../local/presentation/MyVideosHome';

const RELEASES = 'https://github.com/shamim0183/janala/releases/latest';

export function WebsiteWelcome() {
  const nav = useNavigate();
  const bn = useLang() === 'bn';
  const L = (en: string, b: string) => (bn ? b : en);
  const { open } = useLocalPlay();
  const recent = useLocalVideos();

  const card = 'flex flex-col rounded-3xl border p-6 text-left sm:p-7';
  return (
    <Zone className="mx-auto flex min-h-[80vh] max-w-4xl flex-col justify-center px-4 py-10 sm:px-8">
      <div className="mb-8 flex flex-col items-center text-center">
        <div className="scale-110">
          <Logo />
        </div>
        <p className="mt-4 max-w-xl text-base text-white/60">
          {L('Movies, series and live TV from BDIX servers — free. Or your own videos, from anywhere.', 'BDIX সার্ভারের মুভি, সিরিজ আর লাইভ টিভি — ফ্রি। অথবা যেকোনো জায়গা থেকে নিজের ভিডিও।')}
        </p>
      </div>

      <div className="grid gap-4 md:grid-cols-2">
        {/* in Bangladesh: the app / hub reaches the servers */}
        <div className={`${card} border-white/10 bg-[#101016]`}>
          <span className="grid h-12 w-12 place-items-center rounded-2xl bg-emerald-500/15 text-emerald-400">
            <Wifi className="h-6 w-6" />
          </span>
          <h2 className="mt-4 text-xl font-black text-white">{L('In Bangladesh?', 'বাংলাদেশে আছেন?')}</h2>
          <p className="mt-2 flex-1 text-sm leading-relaxed text-white/65">
            {L(
              'A browser can’t open BDIX servers by itself. Get the free app (phone, Android TV, Samsung / LG TV) or Janala Hub for your PC, and every BDIX movie, series and live channel shows up.',
              'Browser নিজে BDIX সার্ভার খুলতে পারে না। ফ্রি app (ফোন, Android TV, Samsung / LG TV) বা PC-র জন্য Janala Hub নামান — BDIX-এর সব মুভি, সিরিজ আর লাইভ চ্যানেল চলে আসবে।',
            )}
          </p>
          <a
            href={RELEASES}
            target="_blank"
            rel="noreferrer"
            className="mt-5 inline-flex items-center justify-center gap-2 rounded-xl bg-white px-5 py-3 font-bold text-black transition hover:bg-white/90"
          >
            <Download className="h-5 w-5" />
            {L('Download Janala', 'জানালা ডাউনলোড করুন')}
          </a>
        </div>

        {/* abroad / no BDIX: the viewer's own videos work right here */}
        <div className={`${card} border-brand/40 bg-gradient-to-br from-brand/20 to-[#16161d]`}>
          <span className="grid h-12 w-12 place-items-center rounded-2xl bg-brand text-white">
            <Globe2 className="h-6 w-6" />
          </span>
          <h2 className="mt-4 text-xl font-black text-white">{L('Abroad, or no BDIX here?', 'বিদেশে আছেন, বা এখানে BDIX নেই?')}</h2>
          <p className="mt-2 flex-1 text-sm leading-relaxed text-white/70">
            {L(
              'Watch any video on this phone or PC right here — downloaded movies, camera or WhatsApp videos — with your own subtitles. Nothing is uploaded.',
              'এই ফোন বা PC-র যেকোনো ভিডিও এখানেই দেখুন — নামানো সিনেমা, ক্যামেরা বা WhatsApp-এর ভিডিও — নিজের সাবটাইটেলসহ। কিছুই আপলোড হয় না।',
            )}
          </p>
          <div className="mt-5 flex flex-wrap gap-2">
            <F
              focusKey="WELCOME-OPEN"
              onPress={open}
              className="inline-flex flex-1 cursor-pointer items-center justify-center gap-2 rounded-xl bg-brand px-5 py-3 font-bold text-white [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
            >
              <FolderOpen className="h-5 w-5" />
              {L('Open a video', 'ভিডিও খুলুন')}
            </F>
            {recent.length > 0 && (
              <F
                onPress={() => nav('/myvideos')}
                className="inline-flex cursor-pointer items-center justify-center gap-2 rounded-xl border border-white/20 px-4 py-3 font-semibold text-white hover:bg-white/10 [&.is-focused]:ring-[3px] [&.is-focused]:ring-white"
              >
                <FileVideo className="h-5 w-5" />
                {L(`My videos (${recent.length})`, `আমার ভিডিও (${recent.length})`)}
              </F>
            )}
          </div>
        </div>
      </div>
    </Zone>
  );
}
