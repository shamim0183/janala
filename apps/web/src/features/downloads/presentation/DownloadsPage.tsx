/**
 * The Downloads page: what is downloading, paused or done, and opening a finished file. The work itself is in
 * ../data (hubDownloads.ts for PC, phoneDownloads.ts for Android).
 * এখানে শুধু চেহারা আর বাটন।
 */
import { ArrowLeft, CheckCircle2, Download, ExternalLink, FileVideo, Folder, FolderOpen, Pause, Play, RotateCcw, Trash2 } from 'lucide-react';
import { useEffect, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { useLang } from '../../../lib/i18n';
import { canPickFiles } from '../../../lib/localVideos';
import { toast } from '../../../lib/store';
import { setPlayback } from '../../playback/presentation/PlayerPage';
import {
  deleteHubDownload,
  hubStreamUrl,
  itemPercent,
  onPhone,
  openHubDownloadDir,
  pauseHubDownload,
  pickHubDownloadDir,
  playKeyOf,
  refreshHubDownloads,
  resumeHubDownload,
  setHubDownloadDir,
  useHubDownloads,
  type HubDownloadItem,
} from '../data/hubDownloads';

function fmtBytes(bytes: number): string {
  if (!bytes || bytes <= 0) return '0 B';
  const u = ['B', 'KB', 'MB', 'GB', 'TB'];
  let v = bytes;
  let i = 0;
  while (v >= 1024 && i < u.length - 1) {
    v /= 1024;
    i++;
  }
  return `${v.toFixed(v >= 100 || i < 2 ? 0 : 1)} ${u[i]}`;
}

function fmtSpeed(bps: number): string {
  if (bps <= 0) return '';
  const mb = bps / (1024 * 1024);
  if (mb >= 1) return `${mb.toFixed(1)} MB/s`;
  return `${Math.round(bps / 1024)} KB/s`;
}

export function DownloadsPage() {
  const nav = useNavigate();
  const lang = useLang();
  const hub = useHubDownloads();
  const phone = onPhone();
  // a file may have been deleted outside Janala since
  useEffect(() => {
    if (phone) void refreshHubDownloads();
  }, [phone]);
  const [picking, setPicking] = useState(false);
  const [dirMsg, setDirMsg] = useState<string | null>(null);

  const totalBytes = hub.items.reduce((sum, x) => sum + (x.receivedBytes || 0), 0);

  const handleChangeFolder = async () => {
    setPicking(true);
    setDirMsg(null);
    const res = await pickHubDownloadDir();
    setPicking(false);
    if (res.error) {
      setDirMsg(res.error);
    } else if (!res.cancelled && res.dir) {
      setDirMsg(lang === 'bn' ? 'ডাউনলোড ফোল্ডার পরিবর্তন হয়েছে ✓' : 'Download folder updated ✓');
      setTimeout(() => setDirMsg(null), 3500);
    }
  };

  const handleResetFolder = async () => {
    setDirMsg(null);
    const res = await setHubDownloadDir(null);
    if (res.error) setDirMsg(res.error);
    else {
      setDirMsg(lang === 'bn' ? 'ডিফল্ট ফোল্ডারে রিসেট হয়েছে ✓' : 'Reset to default folder ✓');
      setTimeout(() => setDirMsg(null), 3000);
    }
  };

  const playOffline = (d: HubDownloadItem) => {
    const url = phone ? d.filePath : hubStreamUrl(d.id);
    if (!url) {
      toast(lang === 'bn' ? 'ফাইলটি ফোনে পাওয়া যাচ্ছে না' : 'Downloaded file not found on device', 'err');
      if (phone) void refreshHubDownloads();
      return;
    }
    setPlayback({
      title: d.title,
      label: d.subtitle || (lang === 'bn' ? 'অফলাইন' : 'Offline'),
      progressKey: playKeyOf(d),
      poster: d.poster,
      file: {
        url,
        name: d.title,
        size: d.totalBytes || d.receivedBytes,
      },
      alternatives: [],
    });
    nav('/play');
  };

  return (
    <div className="mx-auto max-w-4xl px-4 pb-24 pt-6 sm:px-8">
      <style>{`@keyframes janalaCardSheen{0%{transform:translateX(-120%) skewX(-18deg)}100%{transform:translateX(240%) skewX(-18deg)}}`}</style>

      {/* Header */}
      <div className="mb-6 flex items-center gap-3">
        <button
          type="button"
          onClick={() => nav(-1)}
          className="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-white/15 bg-white/[0.06] text-white transition hover:bg-white/15"
        >
          <ArrowLeft className="h-5 w-5" />
        </button>
        <div className="min-w-0 flex-1">
          <h1 className="text-2xl font-black tracking-tight text-white">
            {lang === 'bn' ? 'অফলাইন ডাউনলোডস' : 'Offline Downloads'}
          </h1>
          <p className="text-xs text-white/55">
            {phone
              ? lang === 'bn'
                ? 'ফোনেই সেভ হয়, ইন্টারনেট ছাড়াই দেখুন। জানালা বন্ধ করলেও ডাউনলোড চলতে থাকে'
                : 'Saved on your phone, watch without internet. Downloads go on when you close Janala'
              : lang === 'bn'
              ? 'সরাসরি আপনার পিসিতে সেভ হয় — ইন্টারনেট ছাড়াই দেখুন'
              : 'Saved directly to your PC — watch offline anytime'}
          </p>
        </div>
        {/* movies downloaded elsewhere (another app, abroad): open them here too */}
        {canPickFiles() && (
          <button
            type="button"
            onClick={() => nav('/myvideos')}
            title={lang === 'bn' ? 'এই ডিভাইস থেকে ভিডিও খুলুন' : 'Open a video from this device'}
            className="inline-flex h-10 shrink-0 items-center gap-2 rounded-xl border border-white/15 bg-white/[0.06] px-3 text-sm font-semibold text-white transition hover:bg-white/15"
          >
            <FileVideo className="h-5 w-5" />
            <span className="hidden sm:inline">{lang === 'bn' ? 'আমার ভিডিও' : 'My videos'}</span>
          </button>
        )}
        {totalBytes > 0 && (
          <span className="rounded-full border border-white/15 bg-white/[0.08] px-3 py-1 text-xs font-extrabold text-white/80">
            {fmtBytes(totalBytes)}
          </span>
        )}
      </div>

      {/* Save Location Bar */}
      {hub.available && !phone && (
        <div className="mb-6 rounded-2xl border border-white/12 bg-white/[0.04] p-4">
          <div className="flex flex-wrap items-center gap-3">
            <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-amber-500/15 text-amber-300">
              <Folder className="h-5 w-5" />
            </div>
            <div className="min-w-0 flex-1">
              <div className="text-[11px] font-bold uppercase tracking-wider text-white/45">
                {lang === 'bn' ? 'ডাউনলোড লোকেশন (ড্রাইভ / ফোল্ডার)' : 'Save Location (Drive / Folder)'}
              </div>
              <div className="truncate text-sm font-semibold text-white">{hub.dir || '…'}</div>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <button
                type="button"
                onClick={() => void openHubDownloadDir()}
                className="inline-flex items-center gap-1.5 rounded-xl border border-white/15 bg-white/[0.06] px-3 py-2 text-xs font-bold text-white/90 transition hover:bg-white/15"
              >
                <ExternalLink className="h-3.5 w-3.5" />
                {lang === 'bn' ? 'ফোল্ডার খুলুন' : 'Open'}
              </button>
              <button
                type="button"
                disabled={picking}
                onClick={handleChangeFolder}
                className="inline-flex items-center gap-1.5 rounded-xl border border-amber-400/40 bg-amber-500/15 px-3 py-2 text-xs font-bold text-amber-200 transition hover:bg-amber-500/25 disabled:opacity-50"
              >
                <FolderOpen className="h-3.5 w-3.5" />
                {picking
                  ? lang === 'bn'
                    ? 'খুলছে…'
                    : 'Opening…'
                  : lang === 'bn'
                    ? 'ফোল্ডার বদলান'
                    : 'Change Folder'}
              </button>
              {hub.dir && hub.defaultDir && hub.dir !== hub.defaultDir && (
                <button
                  type="button"
                  onClick={handleResetFolder}
                  title={lang === 'bn' ? 'ডিফল্ট ফোল্ডারে ফিরুন' : 'Reset to default folder'}
                  className="inline-flex items-center gap-1 rounded-xl border border-white/10 bg-white/[0.04] px-2.5 py-2 text-xs font-semibold text-white/65 transition hover:bg-white/10 hover:text-white"
                >
                  <RotateCcw className="h-3.5 w-3.5" />
                </button>
              )}
            </div>
          </div>
          {dirMsg && <p className="mt-2 text-xs font-semibold text-emerald-300">{dirMsg}</p>}
        </div>
      )}

      {/* Downloads List */}
      {!hub.available ? (
        <div className="rounded-2xl border border-white/10 bg-white/[0.03] p-8 text-center">
          <Download className="mx-auto mb-3 h-10 w-10 text-white/40" />
          <h2 className="text-lg font-extrabold text-white">
            {phone ? (lang === 'bn' ? 'অ্যাপ আপডেট প্রয়োজন' : 'App Update Needed') : lang === 'bn' ? 'পিসি অ্যাপ আপডেট প্রয়োজন' : 'PC App Update Needed'}
          </h2>
          <p className="mx-auto mt-2 max-w-md text-sm text-white/60">
            {phone
              ? lang === 'bn'
                ? 'জানালার নতুন ভার্সন (0.43) ইনস্টল করলে অ্যাপের ভেতরেই ডাউনলোড হবে।'
                : 'Install the new Janala (0.43) to download inside the app.'
              : lang === 'bn'
              ? 'ইন-অ্যাপ অফলাইন ডাউনলোড ও কাস্টম ড্রাইভ সিলেক্ট করতে সর্বশেষ Normal Janala PC অ্যাপটি ওয়েবসাইট থেকে নামিয়ে চালু করুন।'
              : 'Download the latest Normal Janala PC app from the website to use native in-app offline downloads and custom drive selection.'}
          </p>
        </div>
      ) : hub.items.length === 0 ? (
        <div className="rounded-2xl border border-white/10 bg-white/[0.03] p-10 text-center">
          <div className="mx-auto mb-4 flex h-16 w-16 items-center justify-center rounded-full border border-white/15 bg-white/[0.06]">
            <Download className="h-7 w-7 text-white/55" />
          </div>
          <h2 className="text-lg font-extrabold text-white">
            {lang === 'bn' ? 'এখনো কিছু ডাউনলোড করা হয়নি' : 'No offline downloads yet'}
          </h2>
          <p className="mx-auto mt-2 max-w-md text-sm text-white/60">
            {phone
              ? lang === 'bn'
                ? 'যেকোনো মুভি বা এপিসোডে ঢুকে ডাউনলোড চাপলেই ফোনে সেভ হয়ে যাবে।'
                : 'Open any movie or episode and tap Download to save it on your phone.'
              : lang === 'bn'
              ? 'যেকোনো মুভি বা এপিসোডে ঢুকে Download চাপলেই সরাসরি আপনার পছন্দের ফোল্ডারে সেভ হয়ে যাবে।'
              : 'Open any movie or episode and click Download to save it directly to your chosen folder.'}
          </p>
        </div>
      ) : (
        <div className="space-y-3">
          {hub.items.map((d) => {
            const isDone = d.status === 'completed';
            const isDown = d.status === 'downloading' || d.status === 'queued';
            const isPaused = d.status === 'paused';
            const isFail = d.status === 'failed';
            const pct = itemPercent(d);
            const speedStr = fmtSpeed(d.speedBps);

            const fillBg = isDone
              ? 'linear-gradient(90deg, rgba(6,95,70,0.16), rgba(5,150,105,0.26))'
              : isPaused
                ? 'linear-gradient(90deg, rgba(120,53,15,0.15), rgba(180,83,9,0.22))'
                : isFail
                  ? 'linear-gradient(90deg, rgba(127,29,29,0.16), rgba(185,28,28,0.24))'
                  : pct >= 75
                    ? 'linear-gradient(90deg, rgba(15,118,110,0.18), rgba(16,185,129,0.30))'
                    : 'linear-gradient(90deg, rgba(30,58,95,0.18), rgba(14,116,144,0.30))';

            const edgeColor = pct >= 75 ? '#34d399' : '#38bdf8';

            return (
              <div
                key={d.id}
                style={{
                  borderColor: isDone ? 'rgba(16,185,129,0.42)' : isDown ? `${edgeColor}55` : 'rgba(255,255,255,0.1)',
                  boxShadow: isDown && pct >= 75 ? '0 0 14px rgba(16,185,129,0.14)' : undefined,
                }}
                className="relative overflow-hidden rounded-2xl border bg-[#121218] p-3.5 transition-all"
              >
                {/* 100% height eye-comfort liquid progress fill behind the card */}
                {(isDown || isPaused || isDone || isFail) && (
                  <div
                    aria-hidden="true"
                    style={{
                      width: `${isDone ? 100 : Math.max(isDown ? 3 : 0, pct)}%`,
                      background: fillBg,
                      transition: 'width 400ms cubic-bezier(0.22, 1, 0.36, 1), background 400ms ease',
                    }}
                    className="pointer-events-none absolute inset-y-0 left-0 z-0 overflow-hidden"
                  >
                    {isDown && (
                      <div
                        style={{
                          background: 'linear-gradient(90deg, transparent, rgba(255,255,255,0.09), transparent)',
                          animation: 'janalaCardSheen 1.9s linear infinite',
                        }}
                        className="absolute inset-y-0 left-0 w-1/2"
                      />
                    )}
                    {isDown && pct < 99 && (
                      <div
                        style={{
                          background: edgeColor,
                          boxShadow: `0 0 6px ${edgeColor}`,
                        }}
                        className="absolute inset-y-0 right-0 w-[2px] opacity-75"
                      />
                    )}
                  </div>
                )}

                {/* Card content */}
                <div className="relative z-10 flex items-center gap-3.5">
                  {d.poster ? (
                    <img src={d.poster} alt="" className="h-20 w-14 shrink-0 rounded-xl object-cover shadow" />
                  ) : (
                    <div className="flex h-20 w-14 shrink-0 items-center justify-center rounded-xl bg-white/10 text-white/40">
                      <Download className="h-5 w-5" />
                    </div>
                  )}

                  <div className="min-w-0 flex-1">
                    <div className="truncate text-base font-extrabold text-white">{d.title}</div>
                    {d.subtitle && <div className="truncate text-xs text-white/60">{d.subtitle}</div>}
                    <div className="mt-1.5">
                      {isDone ? (
                        <div className="inline-flex items-center gap-1.5 text-xs font-bold text-emerald-400">
                          <CheckCircle2 className="h-3.5 w-3.5" />
                          <span>
                            {lang === 'bn' ? 'অফলাইনে দেখার জন্য তৈরি' : 'Ready offline'} · {fmtBytes(d.totalBytes || d.receivedBytes)}
                          </span>
                        </div>
                      ) : (
                        <div className={`${phone ? '' : 'truncate '}text-xs font-semibold ${isFail ? 'text-red-400' : 'text-white/80'}`}>
                          {isFail
                            ? `${lang === 'bn' ? 'ব্যর্থ' : 'Failed'} · ${d.error || ''}`
                            : isDown && d.waiting
                              ? `${lang === 'bn' ? 'ইন্টারনেটের অপেক্ষায়' : 'Waiting for the internet'} · ${pct}%`
                              : isDown
                              ? `${pct}% · ${fmtBytes(d.receivedBytes)}${d.totalBytes > 0 ? ` / ${fmtBytes(d.totalBytes)}` : ''}${speedStr ? ` · ${speedStr}` : ''}`
                              : `${lang === 'bn' ? 'পজ করা' : 'Paused'} · ${pct}% (${fmtBytes(d.receivedBytes)})`}
                        </div>
                      )}
                    </div>
                  </div>

                  <div className="flex shrink-0 items-center gap-1.5">
                    {isDone ? (
                      <>
                        {!phone && <button
                          type="button"
                          onClick={() => void openHubDownloadDir(d.id)}
                          title={lang === 'bn' ? 'ফোল্ডারে দেখুন' : 'Show in folder'}
                          className="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-white/15 bg-white/[0.08] text-white/85 transition hover:bg-white/20"
                        >
                          <FolderOpen className="h-4 w-4" />
                        </button>}
                        <button
                          type="button"
                          onClick={() => playOffline(d)}
                          title={lang === 'bn' ? 'অফলাইনে চালান' : 'Play offline'}
                          className="inline-flex h-10 w-10 items-center justify-center rounded-full bg-emerald-500 text-black shadow-lg transition hover:bg-emerald-400"
                        >
                          <Play className="h-5 w-5 fill-current" />
                        </button>
                      </>
                    ) : isDown ? (
                      !phone && <button
                        type="button"
                        onClick={() => void pauseHubDownload(d.id)}
                        title={lang === 'bn' ? 'পজ' : 'Pause'}
                        className="inline-flex h-10 w-10 items-center justify-center rounded-full border border-white/20 bg-white/10 text-white transition hover:bg-white/20"
                      >
                        <Pause className="h-4 w-4" />
                      </button>
                    ) : (
                      <button
                        type="button"
                        onClick={() => void resumeHubDownload(d.id)}
                        title={phone ? (lang === 'bn' ? 'আবার চেষ্টা' : 'Try again') : lang === 'bn' ? 'চালু করুন' : 'Resume'}
                        className="inline-flex h-10 w-10 items-center justify-center rounded-full border border-white/20 bg-white/10 text-white transition hover:bg-white/20"
                      >
                        {phone ? <RotateCcw className="h-4 w-4" /> : <Play className="h-4 w-4 fill-current" />}
                      </button>
                    )}

                    <button
                      type="button"
                      onClick={() => void deleteHubDownload(d.id)}
                      title={lang === 'bn' ? 'মুছুন' : 'Delete'}
                      className="inline-flex h-10 w-10 items-center justify-center rounded-xl border border-white/10 bg-white/[0.04] text-white/60 transition hover:bg-red-500/20 hover:text-red-300"
                    >
                      <Trash2 className="h-4 w-4" />
                    </button>
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
