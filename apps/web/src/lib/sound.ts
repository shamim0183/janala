/**
 * Janala's signature intro sound, synthesised live with the Web Audio API
 * (no audio files, no copyright): a soft "whoosh" as the shutters swing open,
 * then a warm two-note chime as the play button appears.
 */
import { settings } from './settings';

let ctx: AudioContext | null = null;
function audio(): AudioContext | null {
  try {
    const C = window.AudioContext || (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
    if (!C) return null;
    ctx ??= new C();
    return ctx;
  } catch {
    return null;
  }
}

function whoosh(a: AudioContext, at: number) {
  const len = 0.7;
  const buf = a.createBuffer(1, Math.floor(a.sampleRate * len), a.sampleRate);
  const d = buf.getChannelData(0);
  for (let i = 0; i < d.length; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / d.length);
  const src = a.createBufferSource();
  src.buffer = buf;
  const bp = a.createBiquadFilter();
  bp.type = 'bandpass';
  bp.Q.value = 0.9;
  bp.frequency.setValueAtTime(350, at);
  bp.frequency.exponentialRampToValueAtTime(2600, at + len * 0.8);
  const g = a.createGain();
  g.gain.setValueAtTime(0.0001, at);
  g.gain.exponentialRampToValueAtTime(0.16, at + 0.18);
  g.gain.exponentialRampToValueAtTime(0.0001, at + len);
  src.connect(bp).connect(g).connect(a.destination);
  src.start(at);
  src.stop(at + len);
}

/** a bell-like note: a few slightly detuned partials with a soft attack and long decay */
function bell(a: AudioContext, freq: number, at: number, vol: number, decay = 1.8) {
  const master = a.createGain();
  master.gain.setValueAtTime(0.0001, at);
  master.gain.exponentialRampToValueAtTime(vol, at + 0.02);
  master.gain.exponentialRampToValueAtTime(0.0001, at + decay);
  master.connect(a.destination);
  for (const [mult, amp, type] of [
    [1, 1, 'sine'],
    [2, 0.35, 'sine'],
    [3.01, 0.12, 'sine'],
    [0.5, 0.25, 'triangle'],
  ] as const) {
    const o = a.createOscillator();
    o.type = type;
    o.frequency.setValueAtTime(freq * mult, at);
    const g = a.createGain();
    g.gain.value = amp;
    o.connect(g).connect(master);
    o.start(at);
    o.stop(at + decay);
  }
}

/** Plays the intro. Safe to call anywhere: silently does nothing if sound is off or blocked. */
export function playIntroSound(delay = 0) {
  if (!settings.get().introSound) return;
  const a = audio();
  if (!a) return;
  const go = () => {
    const t = a.currentTime + delay;
    whoosh(a, t + 0.12); // shutters swing open
    bell(a, 523.25, t + 0.95, 0.22); // C5 — play button pops
    bell(a, 783.99, t + 1.13, 0.18, 2.2); // G5 — warm, open fifth
    bell(a, 1046.5, t + 1.13, 0.05, 2.4); // soft sparkle on top
  };
  if (a.state === 'suspended') a.resume().then(go).catch(() => {});
  else go();
}

/** Browsers only allow sound after a tap/click: call this from the first interaction. */
export function unlockAudio() {
  const a = audio();
  if (a && a.state === 'suspended') a.resume().catch(() => {});
}
