/**
 * Subtitle position (#120): how far the subtitles sit above their normal place, as a share of the picture
 * height (0 = normal bottom). Kept for every video. Moved by pressing and holding the subtitles and dragging,
 * or with ▲ / ▼ in the Subtitles menu (TV remote). Same numbers as the Android player and Janala Next.
 * (ES5-safe: runs on old Samsung / LG TVs.)
 */
export const SUB_LIFT_MAX = 0.7;
export const SUB_LIFT_STEP = 0.05;
const KEY = 'janala:sub-lift';

export const clampLift = (v: number) => Math.max(0, Math.min(SUB_LIFT_MAX, isFinite(v) ? v : 0));

export function loadLift(): number {
  try {
    return clampLift(Number(localStorage.getItem(KEY) || 0));
  } catch {
    return 0;
  }
}

export function saveLift(v: number) {
  try {
    localStorage.setItem(KEY, String(clampLift(v)));
  } catch {
    /* private mode: just not remembered */
  }
}

/** one step up or down (remote) */
export const stepLift = (v: number, up: boolean) => Math.round(clampLift(v + (up ? SUB_LIFT_STEP : -SUB_LIFT_STEP)) * 100) / 100;

/** a press at y (from the top of a picture h tall) lands on the subtitles */
export function onSubtitles(y: number, h: number, lift: number): boolean {
  if (h <= 0) return false;
  const bottom = h - (0.1 + clampLift(lift)) * h;
  return y >= bottom - h * 0.25 && y <= bottom + h * 0.1;
}

/** the position after dragging from y0 to y: up = higher */
export const liftAfterDrag = (start: number, y0: number, y: number, h: number) => (h <= 0 ? start : clampLift(start + (y0 - y) / h));
