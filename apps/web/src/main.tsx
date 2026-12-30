// must stay first: polyfill fetch/closest/NodeList.forEach for Chrome < 42 (LG webOS 3.x),
// then patch fetch with AbortController for Chrome < 66 (2019 Samsung / older Android WebViews).
import './lib/polyfills';
import 'abortcontroller-polyfill/dist/polyfill-patch-fetch';
import '@fontsource-variable/inter';
import '@fontsource/hind-siliguri/400.css';
import '@fontsource/hind-siliguri/600.css';
import './styles.css';
import { init as initSpatial } from '@noriginmedia/norigin-spatial-navigation';
import { netPolicy } from '@janala/core';
import { createRoot } from 'react-dom/client';
import { App } from './App';
import { isOldEngine, isTV } from './lib/platform';
import { sayHello } from './lib/directory';
import { startLivePresence } from './lib/livePresence';
import { startProblems } from './lib/problems';
import { startUsageClock } from './lib/usage';

// Prevent React 18 NotFoundError ('removeChild' / 'insertBefore' on detached nodes) on Samsung Tizen / LG webOS / older WebViews
if (typeof Node === 'function' && Node.prototype) {
  const origRemove = Node.prototype.removeChild;
  Node.prototype.removeChild = function <T extends Node>(child: T): T {
    if (child && child.parentNode !== this) return child;
    return origRemove.call(this, child) as T;
  };
  const origInsert = Node.prototype.insertBefore;
  Node.prototype.insertBefore = function <T extends Node>(newNode: T, refNode: Node | null): T {
    if (refNode && refNode.parentNode !== this) return newNode;
    return origInsert.call(this, newNode, refNode) as T;
  };
}

// developers only: lets the app reach mock servers on 127.0.0.1 (localStorage janala:dev = 1)
try {
  if (import.meta.env.DEV || localStorage.getItem('janala:dev') === '1') netPolicy.allowLoopback = true;
} catch {
  /* no storage */
}

// throttle: a held-down remote key moves one step at a time instead of queueing up presses
// (on a slow TV box a queue made the remote feel dead, then jump several cards at once)
initSpatial({ debug: false, visualDebug: false, shouldFocusDOMNode: true, useGetBoundingClientRect: true, throttle: isOldEngine() ? 140 : 60, throttleKeypresses: true });
if (isTV()) document.documentElement.classList.add('tv');
if (isOldEngine()) document.documentElement.classList.add('lite');
// flex `gap` came in Chromium 84: older TV engines (2019–2020 Samsung / LG) need margins instead (styles.css .nogap)
try {
  const t = document.createElement('div');
  t.style.cssText = 'display:flex;flex-direction:column;row-gap:1px;position:absolute;visibility:hidden';
  t.appendChild(document.createElement('div'));
  t.appendChild(document.createElement('div'));
  document.body.appendChild(t);
  if (t.scrollHeight !== 1) document.documentElement.classList.add('nogap');
  t.remove();
} catch {
  /* keep the normal layout */
}
const hasCssVars = !!(window.CSS && CSS.supports && CSS.supports('color', 'var(--a)'));
if (!hasCssVars) document.documentElement.classList.add('no-cssvars');
// Samsung (Tizen): the remote's play/pause/stop/⏩/⏪ and CH+/CH− keys reach the app only after registering them
try {
  const input = (window.tizen as { tvinputdevice?: { registerKey(k: string): void } } | undefined)?.tvinputdevice;
  if (input)
    for (const k of ['MediaPlayPause', 'MediaPlay', 'MediaPause', 'MediaStop', 'MediaFastForward', 'MediaRewind', 'ChannelUp', 'ChannelDown'])
      try {
        input.registerKey(k);
      } catch {
        /* this TV has no such key */
      }
} catch {
  /* not a Samsung TV */
}
// old TV engines (Chrome < 84) ignore `gap` inside flex rows → postcss.config.js adds margins under this class
(function flexGap() {
  const d = document.createElement('div');
  d.style.cssText = 'display:flex;flex-direction:column;gap:1px;position:absolute;visibility:hidden';
  d.appendChild(document.createElement('div'));
  d.appendChild(document.createElement('div'));
  document.body.appendChild(d);
  if (d.scrollHeight !== 1) document.documentElement.classList.add('no-flexgap');
  d.remove();
})();

// 1 rem grows with the screen: a 4K TV looks like a 1080p one, just sharper.
function setScale() {
  const w = window.innerWidth;
  const s = w >= 1600 ? Math.min(2.6, w / 1600) : isTV() ? 1.15 : 1;
  document.documentElement.style.setProperty('--ui-scale', s.toFixed(3));
  if (!hasCssVars) document.documentElement.style.fontSize = (16 * s).toFixed(2) + 'px';
}
setScale();
window.addEventListener('resize', setScale);

startProblems(); // before the first screen, so a problem there is caught too
createRoot(document.getElementById('root')!).render(<App />);
(window as unknown as { __janalaReady?: boolean }).__janalaReady = true;

// anonymous daily-active count (one random id, once a day)
startUsageClock();
startLivePresence();
setTimeout(sayHello, 8000);
// an app left open for days, or offline at the start, says it later
setInterval(() => document.visibilityState === 'visible' && sayHello(), 5 * 60_000);
document.addEventListener('visibilitychange', () => document.visibilityState === 'visible' && setTimeout(sayHello, 8000));
