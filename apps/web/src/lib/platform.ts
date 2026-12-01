/** Where are we running? Decides how we fetch BDIX servers and play video. */
declare global {
  interface Window {
    __BDIX_HUB__?: boolean;
    Capacitor?: { isNativePlatform?: () => boolean; getPlatform?: () => string };
    tizen?: unknown;
    webOS?: unknown;
    PalmSystem?: unknown;
  }
}

export type Platform = 'android' | 'hub' | 'tizen' | 'webos' | 'web';

export function platform(): Platform {
  if (window.Capacitor?.isNativePlatform?.()) return 'android';
  if (window.tizen) return 'tizen';
  if (window.webOS || window.PalmSystem) return 'webos';
  if (window.__BDIX_HUB__ || import.meta.env.DEV) return 'hub';
  return 'web';
}

/** TV = remote control, no touch, 10-foot UI. */
export function isTV(): boolean {
  const p = platform();
  if (p === 'tizen' || p === 'webos') return true;
  const ua = navigator.userAgent;
  return /Android TV|AFT|BRAVIA|SMART-TV|SmartTV|Tizen|Web0S|webOS|GoogleTV|HbbTV|NetCast|Viera|MiTV|leanback/i.test(ua) || new URLSearchParams(location.search).has('tv');
}

export const isAndroid = () => platform() === 'android';
