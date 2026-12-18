/**
 * The owner's announcements (written in the admin page): one popup per post, once per device.
 * Phones: the button opens the link, a "Copy" box for numbers (e.g. bKash). TVs can't open links,
 * so the link shows as a QR code for the phone camera. Never over the player or live TV.
 */
import { ExternalLink, Copy, Megaphone } from 'lucide-react';
import { getCurrentFocusKey, setFocus } from '@noriginmedia/norigin-spatial-navigation';
import QRCode from 'qrcode';
import { useEffect, useState } from 'react';
import { directory, type Post } from '../lib/directory';
import { backGuard, openUrl } from '../lib/native';
import { isTV } from '../lib/platform';
import { useLang } from '../lib/i18n';
import { settings } from '../lib/settings';
import { toast } from '../lib/store';
import { usagePlatform } from '../lib/usage';
import { Button, F, Zone } from './ui';

const SEEN = 'janala:posts-seen';
const CHECK_EVERY = 6 * 3600_000;

const seen = (): number[] => {
  try {
    return JSON.parse(localStorage.getItem(SEEN) ?? '[]') as number[];
  } catch {
    return [];
  }
};
const audienceOf = () => {
  const p = usagePlatform();
  return p === 'android' ? 'phone' : p === 'android-tv' || p === 'tizen' || p === 'webos' ? 'tv' : 'pc';
};
const forMe = (p: Post) => {
  const now = Date.now();
  const a = p.audience.split(',');
  return p.starts <= now && p.ends > now && (a.includes('all') || a.includes(audienceOf())) && !seen().includes(p.id);
};

export function PostPopup({ hidden }: { hidden?: boolean }) {
  const [post, setPost] = useState<Post | null>(null);
  const [qr, setQr] = useState('');
  const tv = isTV();
  const bn = useLang() === 'bn';

  // fetch a few seconds after start (after What's new), then every 6 hours while the app is open
  useEffect(() => {
    let alive = true;
    const check = async () => {
      const busy = () => !!document.querySelector('.jl-modal') || /#\/(play|live)/.test(location.hash);
      const list = (await directory.posts().catch(() => [] as Post[])).filter(forMe);
      if (!alive || !list.length) return;
      // wait until no other popup / player is on screen
      const show = () => (busy() ? setTimeout(show, 4000) : alive && setPost(list[list.length - 1]));
      show();
    };
    const first = setTimeout(check, 6000);
    const every = setInterval(check, CHECK_EVERY);
    return () => {
      alive = false;
      clearTimeout(first);
      clearInterval(every);
    };
  }, []);

  useEffect(() => {
    if (!post) return;
    // count it as seen the moment it shows (once per device)
    try {
      localStorage.setItem(SEEN, JSON.stringify([...seen(), post.id].slice(-200)));
    } catch {
      /* no storage */
    }
    directory.postEvent(post.id, 'seen');
    if (tv && post.link) QRCode.toDataURL(post.link, { margin: 1, width: 220 }).then(setQr).catch(() => setQr(''));
    const before = getCurrentFocusKey();
    setTimeout(() => {
      try {
        setFocus('POST_OK');
      } catch {
        /* ignore */
      }
    }, 60);
    const prev = backGuard.fn;
    backGuard.fn = () => (close(), true);
    return () => {
      backGuard.fn = prev;
      setTimeout(() => {
        try {
          setFocus(before && before !== 'POST_OK' ? before : tv ? 'NAV' : before);
        } catch {
          /* ignore */
        }
      }, 30);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [post?.id]);

  function close() {
    setPost(null);
    setQr('');
  }
  if (!post || hidden) return null;
  // the buttons speak the post's language: a post written in Bangla gets “পরে”, not “Later”
  const pbn = bn || /[\u0980-\u09FF]/.test(`${post.title ?? ''} ${post.body ?? ''}`);
  const go = () => {
    directory.postEvent(post.id, 'click');
    if (post.link) openUrl(post.link);
    close();
  };
  const copy = async () => {
    try {
      await navigator.clipboard.writeText(post.copy ?? '');
      toast(pbn ? 'কপি হয়েছে' : 'Copied');
    } catch {
      /* ignore */
    }
  };

  return (
    <div className="jl-news-bg fixed left-0 top-0 z-[96] grid h-full w-full place-items-center bg-black/80 p-4" onClick={close}>
      <Zone trap className="jl-news jl-modal relative max-h-[94vh] w-full max-w-xl overflow-auto rounded-3xl bg-ink-900 shadow-2xl ring-1 ring-white/10">
        <div onClick={(e) => e.stopPropagation()}>
          <div className="h-1.5 w-full bg-gradient-to-r from-brand via-amber-400 to-bd-green" />
          {!!post.img && (
            // the whole picture, never cut: full width so any writing in it stays readable; a very tall
            // picture is fitted to the height cap with its own blurred colours filling the sides
            <div className="relative overflow-hidden bg-black">
              {!tv && <img src={directory.postImage(post.id)} alt="" aria-hidden className="absolute inset-0 h-full w-full scale-110 object-cover opacity-50 blur-xl" />}
              <img src={directory.postImage(post.id)} alt="" className={(tv ? "max-h-[42vh]" : "max-h-[55vh]") + " relative mx-auto block h-auto w-full object-contain"} />
            </div>
          )}
          <div className={tv ? "p-5" : "p-5 md:p-7"}>
            <div className="flex items-center justify-between gap-2">
              <div className="flex items-center text-xs font-bold uppercase tracking-[0.2em] text-amber-400">
                <Megaphone className="mr-2 h-4 w-4" />
                {bn ? 'জানালা থেকে' : 'From Janala'}
              </div>
              <F
                onPress={() => settings.set({ lang: bn ? 'en' : 'bn' })}
                className="flex items-center gap-1 rounded-full border border-white/15 bg-white/5 px-2.5 py-1 text-[11px] font-extrabold text-white/80 hover:bg-white/15 [&.is-focused]:bg-white [&.is-focused]:text-black"
              >
                <span className={bn ? 'opacity-50' : 'text-amber-300 [.is-focused>&]:text-black'}>EN</span>
                <span className="opacity-35">|</span>
                <span className={bn ? 'text-amber-300 [.is-focused>&]:text-black' : 'opacity-50'}>বাংলা</span>
              </F>
            </div>
            {(bn && post.title_bn ? post.title_bn : post.title) && (
              <h2 className="mt-2 text-2xl font-black leading-snug">{bn && post.title_bn ? post.title_bn : post.title}</h2>
            )}
            {(bn && post.body_bn ? post.body_bn : post.body) && (
              <p className="mt-2 max-h-[30vh] overflow-auto whitespace-pre-line text-[0.98rem] leading-relaxed text-white/80">
                {bn && post.body_bn ? post.body_bn : post.body}
              </p>
            )}
            {post.copy && (
              <div className="mt-4 flex items-center justify-between rounded-2xl border border-white/10 bg-white/5 px-4 py-3">
                <span className="select-all text-xl font-black tracking-wide">{post.copy}</span>
                {!tv && (
                  <button type="button" onClick={copy} className="ml-3 flex items-center rounded-xl bg-white/10 px-3 py-2 text-sm font-semibold active:scale-95">
                    <Copy className="mr-1.5 h-4 w-4" />
                    {pbn ? 'কপি' : 'Copy'}
                  </button>
                )}
              </div>
            )}
            {tv && qr && (
              <div className="mt-4 flex items-center rounded-2xl bg-white/5 p-3">
                <img src={qr} alt="QR" width={96} height={96} className="rounded-xl bg-white p-1" />
                <p className="ml-4 text-sm text-white/70">{bn ? 'ফোনের ক্যামেরা দিয়ে স্ক্যান করুন' : "Scan with your phone's camera"}</p>
              </div>
            )}
            <Reactions id={post.id} bn={bn} />
            <div className="mt-5 border-t border-white/10 pt-4">
              {post.link && !tv ? (
                <>
                  <Button autoFocus focusKey="POST_OK" variant="danger" icon={<ExternalLink className="h-5 w-5" />} onPress={go} className="w-full justify-center text-base font-bold">
                    {post.button || (pbn ? 'খুলুন' : 'Open')}
                  </Button>
                  <button type="button" onClick={close} className="mt-3 w-full py-2 text-sm font-semibold text-white/60">
                    {pbn ? 'পরে' : 'Later'}
                  </button>
                </>
              ) : (
                <div className="flex justify-center">
                  <Button autoFocus focusKey="POST_OK" variant="danger" onPress={close} className={(tv ? 'min-w-[12rem] px-10' : 'w-full') + ' justify-center text-base font-bold'}>
                    {pbn ? 'ঠিক আছে' : 'OK'}
                  </Button>
                </div>
              )}
            </div>
          </div>
        </div>
      </Zone>
    </div>
  );
}

/** 👍 ❤️ 😐 👎: one tap, once per device per announcement (counted in admin) */
const REACTS = [
  ['like', '👍'],
  ['love', '❤️'],
  ['meh', '😐'],
  ['dislike', '👎'],
] as const;
function Reactions({ id, bn }: { id: number; bn: boolean }) {
  const key = 'janala:post-react-' + id;
  const [mine, setMine] = useState<string | null>(() => {
    try {
      return localStorage.getItem(key);
    } catch {
      return null;
    }
  });
  const pick = (r: (typeof REACTS)[number][0]) => {
    if (mine) return;
    setMine(r);
    try {
      localStorage.setItem(key, r);
    } catch {
      /* private mode */
    }
    directory.postEvent(id, r);
  };
  return (
    <div className="mt-4 flex items-center gap-2">
      <span className="mr-1 text-sm text-white/60">{mine ? (bn ? 'ধন্যবাদ!' : 'Thanks!') : bn ? 'কেমন লাগল?' : 'Your feedback'}</span>
      {REACTS.map(([r, e]) => (
        <button
          key={r}
          type="button"
          aria-label={r}
          disabled={!!mine}
          onClick={() => pick(r)}
          className={`grid h-11 w-11 place-items-center rounded-full text-xl transition active:scale-90 ${mine === r ? 'bg-white/25 ring-2 ring-white' : 'bg-white/10'} ${mine && mine !== r ? 'opacity-40' : ''}`}
        >
          {e}
        </button>
      ))}
    </div>
  );
}
