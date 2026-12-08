import { useEffect } from 'react';
import { playIntroSound } from '../lib/sound';
import { settings } from '../lib/settings';
/**
 * The Janala window logo, alive: the green shutters swing open, the red sun rises,
 * and the play button pops in. Used on the splash screen and in onboarding.
 */
export function AnimatedLogo({ size = 160, play = true }: { size?: number; play?: boolean }) {
  return (
    <svg width={size} height={size} viewBox="0 0 512 512" role="img" aria-label="Janala" className={play ? 'jl-anim' : ''}>
      <defs>
        <linearGradient id="jl-sky" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#FFE29A" />
          <stop offset=".55" stopColor="#FFB25B" />
          <stop offset="1" stopColor="#F7774A" />
        </linearGradient>
        <linearGradient id="jl-shL" x1="0" y1="0" x2="1" y2="0">
          <stop offset="0" stopColor="#007A4E" />
          <stop offset="1" stopColor="#00A86B" />
        </linearGradient>
        <linearGradient id="jl-shR" x1="1" y1="0" x2="0" y2="0">
          <stop offset="0" stopColor="#007A4E" />
          <stop offset="1" stopColor="#00A86B" />
        </linearGradient>
        <radialGradient id="jl-glow" cx=".5" cy=".55" r=".5">
          <stop offset="0" stopColor="#FFD58A" stopOpacity=".55" />
          <stop offset="1" stopColor="#FFD58A" stopOpacity="0" />
        </radialGradient>
        <clipPath id="jl-win">
          <path d="M176 392V214a80 80 0 0 1 160 0v178z" />
        </clipPath>
      </defs>
      <g transform="translate(256 262) scale(1.16) translate(-256 -262)">
        <circle className="jl-glow" cx="256" cy="268" r="210" fill="url(#jl-glow)" />
        <g className="jl-rays" fill="#FFD58A">
          {Array.from({ length: 10 }).map((_, i) => (
            <path key={i} d="M256 270 L246 40 L266 40 Z" opacity={i % 2 ? 0.07 : 0.12} transform={`rotate(${i * 36} 256 270)`} />
          ))}
        </g>
        <path d="M176 392V214a80 80 0 0 1 160 0v178z" fill="url(#jl-sky)" />
        <g clipPath="url(#jl-win)">
          <circle className="jl-sun" cx="256" cy="286" r="62" fill="#F42A41" />
          <path d="M176 360c40-18 120-18 160 0v40H176z" fill="#006A4E" />
        </g>
        <path className="jl-play" d="M241 258v56l46-28z" fill="#fff" />
        <path d="M176 392V214a80 80 0 0 1 160 0v178" fill="none" stroke="#FFF6E5" strokeWidth="16" strokeLinejoin="round" />
        <rect x="150" y="388" width="212" height="22" rx="11" fill="#FFF6E5" />
        <g className="jl-shutter-l">
          <path d="M168 142 104 116v300l64-16z" fill="url(#jl-shL)" />
          <path d="M118 150l38 12v84l-38-10zM118 268l38 8v88l-38 10z" fill="#000" opacity=".18" />
        </g>
        <g className="jl-shutter-r">
          <path d="M344 142l64-26v300l-64-16z" fill="url(#jl-shR)" />
          <path d="M394 150l-38 12v84l38-10zM394 268l-38 8v88l38 10z" fill="#000" opacity=".18" />
        </g>
      </g>
    </svg>
  );
}

export function Splash({ leaving }: { leaving?: boolean }) {
  useEffect(() => {
    playIntroSound(); // works in the Android/TV apps; browsers play it on the first tap instead
  }, []);
  return (
    <div className={`fixed inset-0 z-[100] grid place-items-center bg-ink-950 transition-opacity duration-500 ${leaving ? 'pointer-events-none opacity-0' : 'opacity-100'}`}>
      <div className="flex flex-col items-center gap-6">
        <AnimatedLogo size={176} />
        <div className="jl-word text-center">
          {settings.get().lang === 'bn' ? (
            <>
              <div className="font-bn text-5xl font-semibold leading-none">জানালা</div>
              <div className="mt-2 text-xs font-semibold tracking-[.5em] text-amber-400">JANALA</div>
            </>
          ) : (
            <div className="text-5xl font-black leading-none tracking-tight">Janala</div>
          )}
        </div>
      </div>
    </div>
  );
}
