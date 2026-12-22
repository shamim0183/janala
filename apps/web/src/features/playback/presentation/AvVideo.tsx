/**
 * Samsung TVs: plays through the TV's own hardware player (AVPlay) instead of the browser —
 * no hls.js, nothing heavy on the page's one thread, and MKV / HEVC / AC3 play too.
 * The picture is drawn on a layer *behind* the web page, so while it plays everything else
 * on the page is hidden (html.avplay-on, see styles.css) and only `.avplay-host` stays visible.
 */
import { useEffect, useState } from 'react';
import { LoaderRing } from '../../../components/ui';

// eslint-disable-next-line @typescript-eslint/no-explicit-any
type AvPlay = any;
export const avplay = (): AvPlay | null => {
  try {
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    return (window as any).webapis?.avplay ?? null;
  } catch {
    return null;
  }
};

function start(
  url: string,
  cb: {
    playing: () => void;
    buffering: (b: boolean) => void;
    error: (m: string) => void;
  },
) {
  const av = avplay();
  if (!av) {
    cb.error('no avplay');
    return () => {};
  }
  try {
    av.stop();
    av.close();
  } catch {
    /* nothing was open */
  }
  document.documentElement.classList.add('avplay-on');
  let done = false;
  try {
    av.open(url);
    // AVPlay counts in a 1920×1080 screen whatever the page's size
    const k = 1920 / window.innerWidth;
    av.setDisplayRect(0, 0, Math.round(window.innerWidth * k), Math.round(window.innerHeight * k));
    try {
      av.setDisplayMethod('PLAYER_DISPLAY_MODE_LETTER_BOX'); // whole picture, never cut
    } catch {
      /* older firmware */
    }
    av.setListener({
      onbufferingstart: () => !done && cb.buffering(true),
      onbufferingprogress: () => {},
      onbufferingcomplete: () => !done && cb.buffering(false),
      oncurrentplaytime: () => {},
      onstreamcompleted: () => {},
      onevent: () => {},
      onerror: (e: unknown) => !done && cb.error(String(e)),
    });
    av.prepareAsync(
      () => {
        if (done) return;
        try {
          av.play();
          cb.playing();
        } catch (e) {
          cb.error(String(e));
        }
      },
      (e: unknown) => !done && cb.error(String(e)),
    );
  } catch (e) {
    cb.error(String(e));
  }
  return () => {
    done = true;
    try {
      av.stop();
    } catch {
      /* already stopped */
    }
    try {
      av.close();
    } catch {
      /* already closed */
    }
    document.documentElement.classList.remove('avplay-on');
  };
}

export function AvVideo({ src, onError, onBuffering }: { src: string; onError?: (m: string) => void; onBuffering?: (on: boolean) => void }) {
  const [buffering, setBuffering] = useState(true);
  useEffect(
    () =>
      start(src, {
        playing: () => (setBuffering(false), onBuffering?.(false)),
        buffering: (b) => (setBuffering(b), onBuffering?.(b)),
        error: (m) => onError?.(m),
      }),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [src],
  );
  return (
    <>
      <object
        type="application/avplayer"
        style={{
          position: 'absolute',
          left: 0,
          top: 0,
          width: '100%',
          height: '100%',
        }}
      />
      {buffering && (
        <div className="absolute inset-0 grid place-items-center">
          <LoaderRing />
        </div>
      )}
    </>
  );
}
