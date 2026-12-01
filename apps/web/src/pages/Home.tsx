import type { Title } from '@bdixflix/core';
import { Info, Laptop, Play, Plus } from 'lucide-react';
import { useMemo } from 'react';
import { useNavigate } from 'react-router-dom';
import { Logo } from '../components/Nav';
import { Row } from '../components/Row';
import { Poster } from '../components/TitleCard';
import { Button, Empty, Zone } from '../components/ui';
import { canBrowseServers } from '../lib/http';
import { t, useLang } from '../lib/i18n';
import { useStore } from '../lib/store';

function Hero({ title }: { title: Title }) {
  const nav = useNavigate();
  const m = title.meta;
  const go = () => nav('/title/' + encodeURIComponent(title.key));
  return (
    <Zone className="relative h-[64vh] min-h-[27.5rem] w-full overflow-hidden md:h-[82vh]">
      {m?.backdrop ? (
        <img src={m.backdrop} alt="" className="absolute inset-0 h-full w-full object-cover" />
      ) : (
        <>
          <Poster title={title} className="absolute inset-0 h-full w-full scale-125 opacity-50 blur-3xl" />
          <div className="absolute bottom-[24%] right-[8%] hidden aspect-[2/3] h-[62%] rotate-[4deg] overflow-hidden rounded-3xl shadow-2xl ring-1 ring-white/20 md:block">
            <Poster title={title} className="h-full w-full" />
          </div>
        </>
      )}
      <div className="absolute inset-0 bg-gradient-to-r from-ink-950 via-ink-950/60 to-transparent" />
      <div className="absolute inset-0 bg-gradient-to-t from-ink-950 via-transparent to-ink-950/40" />
      <div className="absolute left-4 top-4 md:hidden">
        <Logo />
      </div>
      <div className="absolute bottom-[6%] left-4 right-4 md:bottom-[22%] max-w-2xl animate-fadeUp md:left-12">
        <div className="mb-3 flex items-center gap-2 text-xs font-semibold uppercase tracking-[.2em] text-white/70">
          <span className="h-1.5 w-1.5 rounded-full bg-brand" /> {title.type === 'series' ? 'Series' : 'Film'}
          {title.quality && <span className="rounded border border-white/30 px-1.5 py-0.5 tracking-normal">{title.quality}</span>}
        </div>
        <h1 className="text-4xl font-black leading-[1.05] drop-shadow-2xl md:text-6xl">{m?.title ?? title.title}</h1>
        <div className="mt-3 flex flex-wrap items-center gap-3 text-sm text-white/80">
          {title.year && <span>{title.year}</span>}
          {m?.rating && <span className="font-semibold text-amber-400">★ {m.rating}</span>}
          {m?.genres?.slice(0, 3).map((g) => (
            <span key={g} className="text-white/60">
              {g}
            </span>
          ))}
        </div>
        {m?.overview && <p className="mt-4 line-clamp-3 max-w-xl text-[15px] leading-relaxed text-white/80 md:text-base">{m.overview}</p>}
        <div className="mt-6 flex gap-3">
          <Button autoFocus icon={<Play className="h-5 w-5 fill-current" />} onPress={go} className="px-7 text-base">
            {t('play')}
          </Button>
          <Button variant="glass" icon={<Info className="h-5 w-5" />} onPress={go} className="text-base">
            {t('moreInfo')}
          </Button>
        </div>
      </div>
    </Zone>
  );
}

function Skeleton() {
  return (
    <div className="space-y-10 px-4 pt-[50vh] md:px-12">
      {[0, 1, 2].map((r) => (
        <div key={r}>
          <div className="mb-3 h-6 w-48 rounded bg-white/5" />
          <div className="flex gap-3 overflow-hidden">
            {Array.from({ length: 8 }).map((_, i) => (
              <div key={i} className="relative aspect-[2/3] w-[10rem] shrink-0 overflow-hidden rounded-xl bg-white/5">
                <div className="absolute inset-0 -translate-x-full animate-shimmer bg-gradient-to-r from-transparent via-white/5 to-transparent" />
              </div>
            ))}
          </div>
        </div>
      ))}
    </div>
  );
}

export function Home() {
  useLang();
  const nav = useNavigate();
  const rows = useStore((s) => s.rows);
  const ready = useStore((s) => s.ready);
  const scanning = useStore((s) => s.scan.active || s.servers.some((x) => x.enabled !== false && x.reachable === undefined));
  const hero = useMemo(() => {
    const pool = (rows.find((r) => r.id === 'trending')?.items ?? rows.find((r) => r.id === 'new')?.items ?? []).filter((x) => x.meta?.backdrop);
    return pool[0] ?? rows[0]?.items[0];
  }, [rows]);

  if (!canBrowseServers())
    return (
      <Empty
        icon={<Laptop className="h-8 w-8" />}
        title={t('needApp')}
        sub={t('needAppSub')}
        action={
          <a className="mt-2 rounded-xl bg-white px-5 py-3 font-semibold text-black" href="https://github.com/shamim0183/bdixflix/releases/latest">
            Download
          </a>
        }
      />
    );
  if (!rows.length) return !ready || scanning ? <Skeleton /> : <Empty icon={<Plus className="h-8 w-8" />} title={t('emptyTitle')} sub={t('emptySub')} action={<Button autoFocus onPress={() => nav('/servers')}>{t('addServer')}</Button>} />;

  return (
    <div className="pb-10">
      {hero && <Hero title={hero} />}
      <div className="relative z-10 mt-2 md:-mt-32">
        {rows.map((r) => (
          <Row key={r.id} row={r} />
        ))}
      </div>
    </div>
  );
}
