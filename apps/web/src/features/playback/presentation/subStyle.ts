/**
 * Subtitle size and colour (#127), kept for every video. Same choices as the Android players and Janala Next.
 * Written as one small style sheet, so the browser's subtitles (::cue) and Samsung's own subtitle line follow at once.
 */
const KEY = 'janala:subStyle';
export const SUB_SIZES = [0.7, 0.85, 1, 1.25, 1.5];
export const SUB_COLORS = ['#ffffff', '#ffe14d', '#7cfc9a', '#7fdbff', '#ffb3d9'];
export const SUB_SIZE_NAMES = { bn: ['খুব ছোট', 'ছোট', 'স্বাভাবিক', 'বড়', 'খুব বড়'], en: ['Smallest', 'Small', 'Normal', 'Large', 'Largest'] };
export const SUB_COLOR_NAMES = { bn: ['সাদা', 'হলুদ', 'সবুজ', 'আকাশি', 'গোলাপি'], en: ['White', 'Yellow', 'Green', 'Sky blue', 'Pink'] };

export interface SubStyle { size: number; color: number }
const ok = (v: unknown, n: number, d: number) => (typeof v === 'number' && v >= 0 && v < n ? v : d);

export function loadSubStyle(): SubStyle {
  try {
    const r = JSON.parse(localStorage.getItem(KEY) || '{}');
    return { size: ok(r.size, SUB_SIZES.length, 2), color: ok(r.color, SUB_COLORS.length, 0) };
  } catch {
    return { size: 2, color: 0 };
  }
}

export function applySubStyle(s: SubStyle = loadSubStyle()) {
  if (typeof document === 'undefined') return;
  let el = document.getElementById('jl-sub-style');
  if (!el) {
    el = document.createElement('style');
    el.id = 'jl-sub-style';
    document.head.appendChild(el);
  }
  const k = SUB_SIZES[s.size], c = SUB_COLORS[s.color];
  el.textContent = `video::cue{font-size:${Math.round(k * 100)}%;color:${c}}.jl-sub-line{font-size:${(1.875 * k).toFixed(3)}rem!important;color:${c}!important}`;
}

export function saveSubStyle(s: SubStyle) {
  try {
    localStorage.setItem(KEY, JSON.stringify(s));
  } catch {
    /* private mode: just not remembered */
  }
  applySubStyle(s);
}
