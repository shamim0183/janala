import '@fontsource-variable/inter';
import '@fontsource/hind-siliguri/400.css';
import '@fontsource/hind-siliguri/600.css';
import './styles.css';
import { init as initSpatial } from '@noriginmedia/norigin-spatial-navigation';
import { createRoot } from 'react-dom/client';
import { App } from './App';
import { isTV } from './lib/platform';

initSpatial({ debug: false, visualDebug: false, shouldFocusDOMNode: true, useGetBoundingClientRect: true });
if (isTV()) document.documentElement.classList.add('tv');

// 1 rem grows with the screen: a 4K TV looks like a 1080p one, just sharper.
function setScale() {
  const w = window.innerWidth;
  const s = w >= 1600 ? Math.min(2.6, w / 1600) : isTV() ? 1.15 : 1;
  document.documentElement.style.setProperty('--ui-scale', s.toFixed(3));
}
setScale();
window.addEventListener('resize', setScale);

createRoot(document.getElementById('root')!).render(<App />);
