import { RotateCcw } from 'lucide-react';
import { useEffect, useRef, useState } from 'react';
import { Button } from '../../../components/ui';

/** The YouTube trailer. When it ends, our own "watch again" takes its place instead of YouTube's list of other videos (#173). */
export function TrailerFrame({ id, picture, bn }: { id: string; picture?: string; bn: boolean }) {
  const [ended, setEnded] = useState(false);
  const frame = useRef<HTMLIFrameElement>(null);
  const ask = useRef<number>();
  // the player tells its state only to a page that says it listens; asked until it answers, like YouTube's own script
  const listen = () => {
    clearInterval(ask.current);
    let n = 0;
    ask.current = window.setInterval(() => {
      if (++n > 40) clearInterval(ask.current);
      frame.current?.contentWindow?.postMessage(JSON.stringify({ event: 'listening', id: 1 }), '*');
    }, 250);
  };

  useEffect(() => {
    const onMessage = (e: MessageEvent) => {
      if (!frame.current || e.source !== frame.current.contentWindow || typeof e.data !== 'string') return;
      clearInterval(ask.current);
      try {
        const m = JSON.parse(e.data);
        if ((m.event === 'onStateChange' ? m.info : m.info?.playerState) === 0) setEnded(true);
      } catch {
        /* not the player's */
      }
    };
    window.addEventListener('message', onMessage);
    return () => {
      clearInterval(ask.current);
      window.removeEventListener('message', onMessage);
    };
  }, []);

  if (ended)
    return (
      <div className="relative flex h-full w-full items-center justify-center bg-black">
        {picture && <img src={picture} alt="" className="absolute inset-0 h-full w-full object-cover opacity-40" />}
        <div className="relative">
          <Button autoFocus icon={<RotateCcw className="h-5 w-5" />} onPress={() => setEnded(false)}>
            {bn ? 'আবার দেখুন' : 'Watch again'}
          </Button>
        </div>
      </div>
    );
  return (
    <iframe
      ref={frame}
      src={`https://www.youtube-nocookie.com/embed/${encodeURIComponent(id)}?autoplay=1&rel=0&iv_load_policy=3&playsinline=1&enablejsapi=1&origin=${encodeURIComponent(location.origin)}`}
      onLoad={listen}
      title="Trailer"
      allow="autoplay; encrypted-media; fullscreen"
      allowFullScreen
      className="h-full w-full border-0"
    />
  );
}
