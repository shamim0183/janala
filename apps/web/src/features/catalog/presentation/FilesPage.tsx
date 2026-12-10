import { fileFormat, type DirEntry } from '@janala/core';
import { ArrowLeft, ChevronRight, Film, Folder, FolderUp } from 'lucide-react';
import { useEffect, useMemo, useState } from 'react';
import { useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { Button, Empty, F, PageLoader, Zone } from '../../../components/ui';
import { listFolder } from '../../../lib/engine';
import { useLang } from '../../../lib/i18n';
import { useStore } from '../../../lib/store';
import { setPlayback } from '../../playback/presentation/PlayerPage';

const VIDEO = /\.(mkv|mp4|m4v|avi|webm|mov|ts|m2ts|wmv|flv)$/i;
const fmtSize = (b?: number) => (!b ? '' : b > 1e9 ? (b / 1e9).toFixed(1) + ' GB' : Math.round(b / 1e6) + ' MB');
// year folders newest first, everything else A→Z (numbers compared as numbers)
const byName = (a: DirEntry, b: DirEntry) => {
  const ya = a.name.match(/^\(?((19|20)\d{2})\)?$/)?.[1];
  const yb = b.name.match(/^\(?((19|20)\d{2})\)?$/)?.[1];
  if (ya && yb) return Number(yb) - Number(ya);
  return a.name.localeCompare(b.name, undefined, { numeric: true, sensitivity: 'base' });
};

/** A server's own folders, as its owners arranged them (years, "IMDb Top 250", …). */
export function Files() {
  const bn = useLang() === 'bn';
  const nav = useNavigate();
  const { id = '' } = useParams();
  const [q] = useSearchParams();
  const server = useStore((s) => s.servers.find((x) => x.id === id));
  const root = server ? new URL(server.roots?.[0] ? encodeURI(server.roots[0]) : '', server.url).toString() : '';
  const dir = q.get('u') || root;
  const [entries, setEntries] = useState<DirEntry[] | null>(null);
  const [error, setError] = useState(false);

  useEffect(() => {
    if (!server || !dir) return;
    setEntries(null);
    setError(false);
    listFolder(server, dir)
      .then(setEntries)
      .catch(() => setError(true));
  }, [server, dir]);

  const shown = useMemo(() => {
    const e = entries ?? [];
    return [...e.filter((x) => x.isDir).sort(byName), ...e.filter((x) => !x.isDir && VIDEO.test(x.name)).sort(byName)];
  }, [entries]);

  if (!server) return <Empty icon={<Folder className="h-8 w-8" />} title={bn ? 'সার্ভার পাওয়া যায়নি' : 'Server not found'} />;
  const open = (u: string) => nav(`/files/${encodeURIComponent(id)}?u=${encodeURIComponent(u)}`);
  const up = dir !== root && dir.length > root.length ? new URL('..', dir).toString() : null;
  const path = decodeURIComponent(new URL(dir).pathname);

  const play = (f: DirEntry) => {
    const file = { url: f.url, name: f.name, size: f.size, format: fileFormat(f.url) };
    setPlayback({ file, alternatives: [], title: f.name.replace(/\.[^.]+$/, ''), label: f.name, progressKey: 'file|' + f.url });
    nav('/play');
  };

  return (
    <div className="px-4 pb-12 pt-5 md:px-12 md:pt-8">
      <Button variant="ghost" icon={<ArrowLeft className="h-5 w-5" />} onPress={() => nav(-1)} className="-ml-3 px-3">
        {server.name}
      </Button>
      <p className="mt-1 truncate text-sm text-white/45">{path}</p>
      <Zone className="mt-4 space-y-1.5">
        {up && (
          <F autoFocus onPress={() => open(up)} className="flex w-full items-center gap-3 rounded-xl bg-white/5 px-4 py-3 hover:bg-white/10 [&.is-focused]:bg-white [&.is-focused]:text-black">
            <FolderUp className="h-5 w-5 shrink-0" />
            <span className="flex-1">{bn ? 'আগের ফোল্ডার' : 'Up'}</span>
          </F>
        )}
        {shown.map((e, i) => (
          <F
            key={e.url}
            autoFocus={!up && i === 0}
            onPress={() => (e.isDir ? open(e.url) : play(e))}
            className="flex w-full items-center gap-3 rounded-xl bg-white/5 px-4 py-3 hover:bg-white/10 [&.is-focused]:bg-white [&.is-focused]:text-black"
          >
            {e.isDir ? <Folder className="h-5 w-5 shrink-0 text-amber-400" /> : <Film className="h-5 w-5 shrink-0" />}
            <span className="min-w-0 flex-1 truncate">{e.name.replace(/\/$/, '')}</span>
            {e.isDir ? <ChevronRight className="h-4 w-4 shrink-0 opacity-50" /> : <span className="shrink-0 text-xs opacity-60">{fmtSize(e.size)}</span>}
          </F>
        ))}
      </Zone>
      {!entries && !error && <PageLoader />}
      {error && <p className="mt-6 text-white/60">{bn ? 'এই ফোল্ডার খোলা যাচ্ছে না।' : "This folder couldn't be opened."}</p>}
      {entries && !error && !shown.length && <p className="mt-6 text-white/60">{bn ? 'এখানে কোনো ভিডিও বা ফোল্ডার নেই।' : 'No videos or folders here.'}</p>}
    </div>
  );
}
