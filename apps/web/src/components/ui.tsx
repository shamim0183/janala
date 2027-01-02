/**
 * Focus-aware building blocks. Every interactive element works with:
 * touch, mouse, keyboard and TV remote (arrow keys + OK) via Norigin spatial navigation.
 */
import { doesFocusableExist, FocusContext, getCurrentFocusKey, setFocus, useFocusable } from '@noriginmedia/norigin-spatial-navigation';
import { Loader2 } from 'lucide-react';
import React, { useEffect, useRef, type ReactNode } from 'react';
import { isOldEngine, isTV } from '../lib/platform';

// ── Smooth focus scrolling (our own: old TV browsers ignore scrollIntoView's options and jump the
// card to the top-left corner) ────────────────────────────────────────────────────────────────
const anims = new WeakMap<Element, number>();
function glide(box: Element, axis: 'x' | 'y', to: number) {
  const prev = anims.get(box);
  if (prev) cancelAnimationFrame(prev);
  const key = axis === 'x' ? 'scrollLeft' : 'scrollTop';
  const max = axis === 'x' ? box.scrollWidth - box.clientWidth : box.scrollHeight - box.clientHeight;
  const from = box[key];
  const end = Math.max(0, Math.min(max, Math.round(to)));
  if (Math.abs(end - from) < 2) return;
  if (isOldEngine()) {
    box[key] = end;
    return;
  }
  const t0 = performance.now();
  const DUR = 220;
  const step = (now: number) => {
    const p = Math.min(1, (now - t0) / DUR);
    box[key] = from + (end - from) * (1 - Math.pow(1 - p, 3)); // ease-out
    if (p < 1) anims.set(box, requestAnimationFrame(step));
    else anims.delete(box);
  };
  anims.set(box, requestAnimationFrame(step));
}
function scrollParent(el: HTMLElement, axis: 'x' | 'y'): Element | null {
  for (let p = el.parentElement; p; p = p.parentElement) {
    const s = getComputedStyle(p);
    const o = axis === 'x' ? s.overflowX : s.overflowY;
    if ((o === 'auto' || o === 'scroll') && (axis === 'x' ? p.scrollWidth > p.clientWidth : p.scrollHeight > p.clientHeight)) return p;
  }
  return null;
}

function scrollIntoViewSoft(el: HTMLElement | null) {
  if (!el || el.closest('nav')) return; // the side menu is fixed, never scroll the page for it
  const r = el.getBoundingClientRect();
  // across: on a TV the focused card stays put and the row slides under it (Netflix); elsewhere
  // the row only moves when the card would be cut off
  const row = scrollParent(el, 'x');
  if (row) {
    const rr = row.getBoundingClientRect();
    const pad = parseFloat(getComputedStyle(row).paddingLeft) || 0;
    // a row marked data-center (live TV channels) keeps the focused item in the middle instead
    if ((row as HTMLElement).dataset.center !== undefined) glide(row, 'x', row.scrollLeft + (r.left - rr.left) - (rr.width - r.width) / 2);
    else if (isTV()) glide(row, 'x', row.scrollLeft + (r.left - rr.left - pad));
    else if (r.left < rr.left + pad) glide(row, 'x', row.scrollLeft - (rr.left + pad - r.left));
    else if (r.right > rr.right - pad) glide(row, 'x', row.scrollLeft + (r.right - rr.right + pad));
  }
  // up/down: keep the focused row in the middle of the screen
  const block = (el.closest('.row-section') as HTMLElement | null) ?? el;
  const b = block.getBoundingClientRect();
  // inside a pop-up that fits the screen: the page behind it stays where it is
  if (el.closest('.jl-modal') && !el.closest('.jl-modal')!.contains(scrollParent(el, 'y'))) return;
  const page = scrollParent(el, 'y') ?? document.scrollingElement ?? document.documentElement;
  const view = page === document.scrollingElement || page === document.documentElement ? window.innerHeight : page.clientHeight;
  const top = page === document.scrollingElement || page === document.documentElement ? 0 : page.getBoundingClientRect().top;
  const off = b.top - top + b.height / 2 - view / 2;
  if (Math.abs(off) > 8) glide(page, 'y', page.scrollTop + off);
}

export function F({
  onPress,
  children,
  className = '',
  focusKey,
  autoFocus,
  title,
  disabled,
  onFocused,
  style,
  onLongPress,
}: {
  style?: React.CSSProperties;
  onPress?: () => void;
  /** press and hold (touch / mouse right-click / holding the remote's OK) */
  onLongPress?: () => void;
  children: ReactNode;
  className?: string;
  focusKey?: string;
  autoFocus?: boolean;
  title?: string;
  disabled?: boolean;
  onFocused?: () => void;
}) {
  // the remote's OK must always run the latest onPress (e.g. Play once the files have loaded),
  // not the one from when the button first appeared
  const press = useRef(onPress);
  press.current = onPress;
  const focusedCb = useRef(onFocused);
  focusedCb.current = onFocused;
  const long = useRef(onLongPress);
  long.current = onLongPress;
  const okDown = useRef(0);
  const okAt = useRef(0); // OK from the remote just ran onPress: the browser's own click for that key is a duplicate
  // Touch long-press timer (#238): Android WebView sometimes drops native contextmenu right after a toast/re-render
  const touchT = useRef<number>(0);
  const touchStart = useRef<{ x: number; y: number } | null>(null);
  const longFiredAt = useRef(0);
  const clearTouch = () => {
    if (touchT.current) {
      window.clearTimeout(touchT.current);
      touchT.current = 0;
    }
    touchStart.current = null;
  };
  useEffect(() => clearTouch, []);
  const { ref, focused, focusSelf } = useFocusable({
    focusKey,
    focusable: !disabled,
    // with a hold action: OK runs on release, held ≥ 0.6 s = the hold action (key repeats are ignored)
    onEnterPress: () => {
      okAt.current = Date.now();
      if (!long.current) return press.current?.();
      if (!okDown.current) okDown.current = Date.now();
    },
    onEnterRelease: () => {
      if (!long.current || !okDown.current) return;
      const held = Date.now() - okDown.current;
      okDown.current = 0;
      if (held >= 600) long.current();
      else press.current?.();
    },
    onFocus: () => {
      scrollIntoViewSoft(ref.current);
      focusedCb.current?.();
    },
  });
  useEffect(() => {
    // the remote is browsing the side menu (pages open as you move over it): don't pull it away
    // …and not out of an open pop-up (e.g. "what's new") when the page behind it finishes loading
    const inModal = !!(ref.current as HTMLElement | null)?.closest('.jl-modal');
    if (!inModal && document.querySelector('.jl-modal')) return;
    // a pop-up opened from the side menu (❤️ Support) does take the cursor out of the menu
    if (autoFocus && (inModal || !(document.activeElement as HTMLElement | null)?.closest?.('nav'))) focusSelf();
  }, [autoFocus, focusSelf]);
  // a button that was greyed out (e.g. Play while the files load) and already had the remote's
  // cursor: take the focus properly once it's usable, so OK works straight away
  useEffect(() => {
    if (!disabled && focused) focusSelf();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [disabled]);
  return (
    <button
      ref={ref}
      type="button"
      title={title}
      aria-label={title}
      disabled={disabled}
      data-focused={focused || undefined}
      style={style}
      onPointerDown={
        onLongPress
          ? (e) => {
              if (e.pointerType !== 'touch') return;
              clearTouch();
              touchStart.current = { x: e.clientX, y: e.clientY };
              touchT.current = window.setTimeout(() => {
                touchT.current = 0;
                touchStart.current = null;
                longFiredAt.current = Date.now();
                long.current?.();
              }, 500);
            }
          : undefined
      }
      onPointerMove={
        onLongPress
          ? (e) => {
              if (!touchStart.current) return;
              if (Math.hypot(e.clientX - touchStart.current.x, e.clientY - touchStart.current.y) > 10) clearTouch();
            }
          : undefined
      }
      onPointerUp={onLongPress ? clearTouch : undefined}
      onPointerCancel={onLongPress ? clearTouch : undefined}
      onClick={() => {
        // some TV engines send both the remote's OK and a click: run once (a toggle pressed twice did nothing)
        if (Date.now() - okAt.current < 450 || Date.now() - longFiredAt.current < 600) return;
        onPress?.();
      }}
      onContextMenu={
        onLongPress
          ? (e) => {
              e.preventDefault();
              // touch pointer timer already fired onLongPress: suppress duplicate browser contextmenu
              if (Date.now() - longFiredAt.current < 800) return;
              clearTouch();
              longFiredAt.current = Date.now();
              onLongPress();
            }
          : undefined
      }
      className={`cursor-pointer outline-none transition duration-200 disabled:cursor-default ${focused ? 'is-focused' : ''} ${className}`}
    >
      {children}
    </button>
  );
}

/**
 * A text box the remote can reach: ← → ↑ ↓ land on it (white ring), OK opens the keyboard.
 * A bare <input> is invisible to the remote's navigation, so it was skipped over.
 */
export function FocusWrap({ children, className = '', focusKey }: { children: ReactNode; className?: string; focusKey?: string }) {
  const { ref, focused } = useFocusable({
    focusKey,
    onEnterPress: () => {
      const el = (ref.current as HTMLElement | null)?.querySelector<HTMLElement>('input, textarea');
      el?.focus();
    },
    onFocus: () => scrollIntoViewSoft(ref.current),
  });
  return (
    <div
      ref={ref}
      // a box being typed in never keeps the remote: ↑ ↓ and RETURN (Samsung 10009 / LG 461) close it and move on
      onKeyDownCapture={(e) => {
        const t = e.target as HTMLElement;
        if (t.tagName === 'INPUT' && (e.key === 'ArrowUp' || e.key === 'ArrowDown' || e.keyCode === 10009 || e.keyCode === 461)) t.blur();
      }}
      className={`${className} ${focused ? 'is-focused ring-4 ring-white' : ''}`}
    >
      {children}
    </div>
  );
}

/** Groups children so the remote remembers where you were inside a row. */
export function Zone({
  children,
  className = '',
  focusKey,
  as = 'div',
  trapVertical = false,
  trap = false,
  menu = false,
  preferred,
}: {
  children: ReactNode;
  className?: string;
  focusKey?: string;
  as?: 'div' | 'section' | 'nav';
  /** keep ↑/↓ inside this zone (side menu) */
  trapVertical?: boolean;
  /** keep the remote inside this zone in every direction (full-screen overlays) */
  trap?: boolean;
  /** the side menu: ↑ ↓ ← stay inside (only → leaves it) */
  menu?: boolean;
  /** coming into this zone, land on this child (e.g. the menu item of the page you are on) */
  preferred?: string;
}) {
  const {
    ref,
    focusKey: key,
    hasFocusedChild,
  } = useFocusable({
    focusKey,
    trackChildren: true,
    saveLastFocusedChild: !preferred,
    preferredChildFocusKey: preferred,
    isFocusBoundary: trap || trapVertical || menu,
    focusBoundaryDirections: trap ? undefined : menu ? ['up', 'down', 'left'] : trapVertical ? ['up', 'down'] : undefined,
  });
  // TV pop-ups: the cursor always goes into the pop-up (left behind it, the remote moved the page underneath),
  // and back to the button that opened it when it closes
  const before = useRef(getCurrentFocusKey());
  useEffect(() => {
    const el = ref.current as HTMLElement | null;
    if (!trap || !isTV() || !el?.classList.contains('jl-modal')) return;
    const from = before.current;
    const id = window.setTimeout(() => {
      if (!el.querySelector('.is-focused')) setFocus(key);
    }, 60);
    return () => {
      clearTimeout(id);
      window.setTimeout(() => {
        if (from && !document.querySelector('.is-focused') && doesFocusableExist(from)) setFocus(from);
      }, 60);
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  const Tag = as as 'div';
  return (
    <FocusContext.Provider value={key}>
      <Tag ref={ref} className={`${className}${hasFocusedChild ? ' has-focus' : ''}`}>
        {children}
      </Tag>
    </FocusContext.Provider>
  );
}

export function Button({
  children,
  onPress,
  variant = 'primary',
  icon,
  autoFocus,
  className = '',
  focusKey,
  disabled,
  style,
}: {
  children?: ReactNode;
  onPress?: () => void;
  variant?: 'primary' | 'glass' | 'ghost' | 'danger';
  icon?: ReactNode;
  autoFocus?: boolean;
  className?: string;
  focusKey?: string;
  disabled?: boolean;
  style?: React.CSSProperties;
}) {
  const styles = {
    // Play etc.: always Janala red (never flips to white); remote focus = white ring + red glow
    primary: 'bg-brand text-white hover:bg-brand-400 [&.is-focused]:bg-brand-400 [&.is-focused]:shadow-focus',
    // Watch later / Favourite / Trailer …: calm glass; hover = a bit brighter, remote focus = glass + white ring
    glass: 'bg-white/10 text-white ring-1 ring-inset ring-white/20 backdrop-blur hover:bg-white/[.16] hover:ring-white/40 [&.is-focused]:bg-white/20 [&.is-focused]:ring-[3px] [&.is-focused]:ring-white',
    ghost: 'text-white/80 hover:bg-white/10 [&.is-focused]:bg-white/15 [&.is-focused]:text-white [&.is-focused]:ring-2 [&.is-focused]:ring-inset [&.is-focused]:ring-white',
    danger: 'bg-brand text-white hover:bg-brand-400 [&.is-focused]:shadow-focus',
  }[variant];
  return (
    <F
      onPress={onPress}
      autoFocus={autoFocus}
      focusKey={focusKey}
      disabled={disabled}
      style={style}
      className={`inline-flex items-center justify-center gap-2 rounded-xl px-5 py-3 text-[15px] font-semibold disabled:opacity-40 [&.is-focused]:scale-105 ${styles} ${className}`}
    >
      {icon}
      {children}
    </F>
  );
}

/** Janala's loader: the logo inside a turning red→gold ring. Plain borders + rotate only, so it
 *  stays smooth on old TV browsers (no conic gradients, masks or blur). */
export function LoaderRing({ size = 84 }: { size?: number }) {
  return (
    <div className="relative" style={{ width: size, height: size }}>
      <div className="absolute inset-0 rounded-full border-4 border-white/10" />
      <div className="absolute inset-0 animate-spin rounded-full border-4 border-transparent border-r-amber-400 border-t-brand" style={{ animationDuration: '0.9s' }} />
      <img src="./icon.svg" alt="" className="absolute rounded-xl" style={{ top: size * 0.22, left: size * 0.22, width: size * 0.56, height: size * 0.56 }} />
    </div>
  );
}

/** a whole page loading: always dead centre of the screen, whatever page it is */
export function PageLoader({ label }: { label?: string }) {
  return (
    <div className="pointer-events-none fixed inset-0 z-30 grid place-items-center">
      <div className="flex flex-col items-center gap-4">
        <LoaderRing />
        {label && <p className="text-sm font-medium text-white/60">{label}</p>}
      </div>
    </div>
  );
}

export function Spinner({ className = 'h-6 w-6' }: { className?: string }) {
  // a colour passed in (text-black on the white pairing card) replaces the default one
  return <Loader2 className={`animate-spin ${/\btext-/.test(className) ? '' : 'text-white/70'} ${className}`} />;
}

export function Chip({
  active,
  children,
  onPress,
  big,
  className = '',
  onFocused,
}: {
  active?: boolean;
  children: ReactNode;
  onPress: () => void;
  /** TV: large, bold, high contrast (read from the sofa) */ big?: boolean;
  className?: string;
  /** the remote moved onto it */
  onFocused?: () => void;
}) {
  return (
    <F
      onPress={onPress}
      onFocused={onFocused}
      className={`whitespace-nowrap rounded-full ${big ? 'px-6 py-2.5 text-xl font-bold' : 'px-4 py-2 text-sm font-medium max-md:py-[0.7rem]'} ${
        active ? 'bg-white text-black' : big ? 'bg-black/70 text-white ring-1 ring-white/30' : 'bg-white/10 text-white/80 hover:bg-white/20'
      } jl-chip ${className}`}
    >
      {children}
    </F>
  );
}

export function Empty({ icon, title, sub, action }: { icon: ReactNode; title: string; sub?: string; action?: ReactNode }) {
  return (
    <div className="mx-auto flex max-w-md flex-col items-center gap-3 px-6 py-24 text-center animate-fadeUp">
      <div className="grid h-16 w-16 animate-float place-items-center rounded-2xl bg-white/5 text-white/70">{icon}</div>
      <h2 className="text-xl font-semibold">{title}</h2>
      {sub && <p className="text-white/60">{sub}</p>}
      {action}
    </div>
  );
}
