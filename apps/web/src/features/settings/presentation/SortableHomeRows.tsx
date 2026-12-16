/**
 * Home rows in "Customize Home": drag ⠿ to reorder (mouse and touch), or on a TV remote:
 * focus ⠿ → OK picks the row up → ↑ ↓ moves it live → OK / Back puts it down. Same as Janala Next.
 * No drag library: plain pointer events + transforms, light enough for old Samsung / LG TVs.
 */
import { setFocus } from '@noriginmedia/norigin-spatial-navigation';
import { GripVertical } from 'lucide-react';
import { useEffect, useRef, useState, type ReactNode } from 'react';
import { F } from '../../../components/ui';
import { isTV } from '../../../lib/platform';
import { backGuard } from '../../../lib/native';
import { moveHome, setHomeOrder } from '../../../lib/viewPrefs';

const TV = isTV();

interface Drag {
  id: string;
  from: number;
  over: number;
  startY: number; // pointer y + scroll at the start
  dy: number;
  tops: number[]; // row tops (document coordinates) at the start
  heights: number[];
}

function scrollBox(el: HTMLElement | null): HTMLElement | null {
  for (let p = el?.parentElement; p; p = p.parentElement) {
    const o = getComputedStyle(p).overflowY;
    if ((o === 'auto' || o === 'scroll') && p.scrollHeight > p.clientHeight) return p;
  }
  return null;
}

export function SortableHomeRows({ rows, render, hint }: { rows: string[]; render: (id: string, moving: boolean) => ReactNode; hint: (moving: boolean) => string }) {
  const [drag, setDrag] = useState<Drag | null>(null);
  const [moving, setMoving] = useState<string | null>(null); // TV: the row picked up with OK
  const refs = useRef(new Map<string, HTMLDivElement>());
  const box = useRef<HTMLElement | null>(null);
  const lastY = useRef(0);
  const raf = useRef(0);
  const rowsRef = useRef(rows);
  rowsRef.current = rows;

  const scrollTop = () => (box.current ? box.current.scrollTop : window.scrollY);

  // ── mouse / touch ───────────────────────────────────────────────────────
  const start = (e: React.PointerEvent, id: string, from: number) => {
    if (e.button !== 0) return;
    e.preventDefault();
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
    const els = rowsRef.current.map((r) => refs.current.get(r)!);
    box.current = scrollBox(els[0] ?? null);
    const st = scrollTop();
    lastY.current = e.clientY;
    setDrag({
      id,
      from,
      over: from,
      startY: e.clientY + st,
      dy: 0,
      tops: els.map((el) => el.getBoundingClientRect().top + st),
      heights: els.map((el) => el.offsetHeight),
    });
  };

  const update = (clientY: number) =>
    setDrag((d) => {
      if (!d) return d;
      const dy = clientY + scrollTop() - d.startY;
      const mid = d.tops[d.from] + dy + d.heights[d.from] / 2;
      // new place = how many of the other rows have their middle above the dragged row's middle
      let over = 0;
      for (let i = 0; i < d.tops.length; i++) if (i !== d.from && d.tops[i] + d.heights[i] / 2 < mid) over++;
      return { ...d, dy, over };
    });

  // while dragging near the top / bottom edge, scroll the page
  useEffect(() => {
    if (!drag) return;
    const tick = () => {
      const h = box.current ? box.current.getBoundingClientRect() : { top: 0, bottom: window.innerHeight };
      const y = lastY.current;
      const edge = 70;
      const v = y < h.top + edge ? -Math.ceil((h.top + edge - y) / 6) : y > h.bottom - edge ? Math.ceil((y - (h.bottom - edge)) / 6) : 0;
      if (v) {
        if (box.current) box.current.scrollTop += v;
        else window.scrollBy(0, v);
        update(y);
      }
      raf.current = requestAnimationFrame(tick);
    };
    raf.current = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf.current);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [!!drag]);

  const move = (e: React.PointerEvent) => {
    if (!drag) return;
    lastY.current = e.clientY;
    update(e.clientY);
  };

  const end = () => {
    if (!drag) return;
    const { from, over } = drag;
    setDrag(null);
    if (from === over) return;
    const next = [...rowsRef.current];
    const [id] = next.splice(from, 1);
    next.splice(over, 0, id);
    setHomeOrder(next);
  };

  // ── TV remote: OK picks up, ↑ ↓ moves, OK / Back drops ─────────────────────
  useEffect(() => {
    if (!moving) return;
    const onKey = (e: KeyboardEvent) => {
      const k = e.keyCode || 0;
      const up = e.key === 'ArrowUp' || k === 38;
      const down = e.key === 'ArrowDown' || k === 40;
      const drop = e.key === 'Enter' || k === 13 || e.key === 'Escape' || e.key === 'Backspace' || k === 10009 || k === 461 || k === 27 || k === 8;
      if (!up && !down && !drop && e.key !== 'ArrowLeft' && e.key !== 'ArrowRight') return;
      // handled here: the spatial navigation must not move the focus meanwhile
      e.preventDefault();
      e.stopPropagation();
      if (drop) return setMoving(null);
      if (!up && !down) return;
      moveHome(rowsRef.current, moving, up ? -1 : 1);
      window.setTimeout(() => refs.current.get(moving)?.scrollIntoView({ block: 'center', behavior: 'smooth' }), 0);
    };
    window.addEventListener('keydown', onKey, true); // capture: runs before the spatial navigation
    // Android TV's Back comes as a system event, not a key: while a row is picked up it only puts it down
    const prevGuard = backGuard.fn;
    backGuard.fn = () => {
      setMoving(null);
      return true;
    };
    return () => {
      window.removeEventListener('keydown', onKey, true);
      backGuard.fn = prevGuard;
    };
  }, [moving]);

  // keep the remote's focus on the moved row's handle
  useEffect(() => {
    if (moving) setFocus('CUST-MOVE-' + moving);
  }, [moving, rows]);

  return (
    <div onPointerMove={move} onPointerUp={end} onPointerCancel={end} className="space-y-1">
      {rows.map((id, i) => {
        let shift = 0;
        if (drag && id !== drag.id) {
          const h = drag.heights[drag.from] + 4;
          if (drag.from < drag.over && i > drag.from && i <= drag.over) shift = -h;
          if (drag.from > drag.over && i < drag.from && i >= drag.over) shift = h;
        }
        const dragging = drag?.id === id;
        const picked = moving === id;
        return (
          <div
            key={id}
            ref={(el) => {
              if (el) refs.current.set(id, el);
              else refs.current.delete(id);
            }}
            style={{
              transform: dragging ? `translateY(${drag!.dy}px) scale(1.02)` : shift ? `translateY(${shift}px)` : undefined,
              transition: dragging ? 'none' : 'transform 160ms ease',
              zIndex: dragging ? 20 : undefined,
              position: 'relative',
            }}
            className={`flex items-center gap-1 rounded-2xl ${dragging ? 'bg-ink-800 shadow-2xl ring-2 ring-white/30' : ''} ${picked ? 'bg-amber-400/10 ring-2 ring-amber-400' : ''}`}
          >
            <div
              onPointerDown={TV ? undefined : (e) => start(e, id, i)}
              style={{ touchAction: 'none' }}
              className={`shrink-0 ${drag ? 'cursor-grabbing' : 'cursor-grab'}`}
            >
              <F
                focusKey={'CUST-MOVE-' + id}
                onPress={() => setMoving((m) => (m === id ? null : id))}
                title={hint(false)}
                className={`grid h-12 w-11 place-items-center rounded-xl ${picked ? 'bg-amber-400 text-black' : 'text-white/60 hover:bg-white/10'} [&.is-focused]:ring-[3px] [&.is-focused]:ring-white`}
              >
                <GripVertical className="h-6 w-6" />
              </F>
            </div>
            <div className="min-w-0 flex-1">{render(id, picked)}</div>
          </div>
        );
      })}
    </div>
  );
}
