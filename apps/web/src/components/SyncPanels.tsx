import { Camera, RefreshCw, X } from 'lucide-react';
import { useEffect, useMemo, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { Button } from './ui';
import { encodeQrMatrix } from '../lib/qr';
import { openUrl, scanQrNative } from '../lib/native';
import { isAndroid, isTV, platform } from '../lib/platform';
import { settings } from '../lib/settings';
import { useLang } from '../lib/i18n';
import { toast } from '../lib/store';
import {
  createPairPin,
  ensureSyncRoom,
  fetchSupportInfo,
  formatPairCode,
  getSyncKey,
  JANALA_THEMES,
  markSupportPopupShown,
  pairWithInputResult,
  pullSync,
  pushSyncNow,
  qrPayloadFor,
  redeemSupporterCode,
  setAppTheme,
  shouldShowSupportPopup,
  startThemePreview,
  stopThemePreview,
  submitSupportRequest,
  supporterDaysLeft,
  supportQrUrl,
  unlinkSync,
  useSyncState,
} from '../lib/sync';

function QrSvg({ data, size = 180 }: { data: string; size?: number }) {
  const matrix = useMemo(() => {
    try {
      return encodeQrMatrix(data);
    } catch {
      return null;
    }
  }, [data]);
  if (!matrix) return null;
  const n = matrix.length;
  const pad = 4;
  const vb = n + pad * 2;
  return (
    <svg
      viewBox={`0 0 ${vb} ${vb}`}
      width={size}
      height={size}
      className="shrink-0 rounded-2xl bg-white p-1 shadow-lg"
      aria-label="Janala Pairing QR Code"
    >
      <rect width={vb} height={vb} fill="#ffffff" />
      {matrix.map((row, r) =>
        row.map((dark, c) => (dark ? <rect key={`${r}-${c}`} x={c + pad} y={r + pad} width={1.06} height={1.06} fill="#000000" /> : null)),
      )}
    </svg>
  );
}

function copyText(text: string, label: string, bn: boolean) {
  try {
    if (navigator.clipboard?.writeText) {
      navigator.clipboard.writeText(text);
    } else {
      const ta = document.createElement('textarea');
      ta.value = text;
      ta.style.position = 'fixed';
      ta.style.opacity = '0';
      document.body.appendChild(ta);
      ta.select();
      document.execCommand('copy');
      document.body.removeChild(ta);
    }
    toast(bn ? `${label} কপি হয়েছে ✓` : `${label} copied ✓`);
  } catch {
    toast(bn ? 'কপি করা যায়নি' : 'Could not copy', 'err');
  }
}

function SyncQrScanModal({
  onResult,
  onClose,
  bn,
}: {
  onResult: (v: string) => void;
  onClose: () => void;
  bn: boolean;
}) {
  const video = useRef<HTMLVideoElement>(null);
  const [noCam, setNoCam] = useState(() => !window.isSecureContext || !navigator.mediaDevices?.getUserMedia);

  useEffect(() => {
    if (noCam) return;
    let scanner: { start(): Promise<void>; destroy(): void } | null = null;
    let alive = true;
    import('qr-scanner').then(({ default: QrScanner }) => {
      if (!video.current || !alive) return;
      scanner = new QrScanner(
        video.current,
        (r: { data: string }) => {
          scanner?.destroy();
          onResult(r.data);
        },
        { highlightScanRegion: true, returnDetailedScanResult: true },
      ) as unknown as { start(): Promise<void>; destroy(): void };
      scanner.start().catch(() => alive && setNoCam(true));
    });
    return () => {
      alive = false;
      scanner?.destroy();
    };
  }, [onResult, noCam]);

  return (
    <div className="fixed inset-0 z-[98] grid place-items-center bg-black/90 p-5" onClick={onClose}>
      <div className="w-full max-w-sm space-y-3 rounded-3xl bg-ink-900 p-5 text-center ring-1 ring-white/15" onClick={(e) => e.stopPropagation()}>
        <div className="flex items-center justify-between">
          <h4 className="text-base font-extrabold text-white">{bn ? 'QR কোড স্ক্যান করুন' : 'Scan Sync QR Code'}</h4>
          <button type="button" onClick={onClose} className="rounded-full bg-white/10 p-1.5 text-white/75 hover:bg-white/20">
            <X className="h-4 w-4" />
          </button>
        </div>
        {noCam ? (
          <div className="space-y-3 rounded-2xl bg-white/5 p-5">
            <Camera className="mx-auto h-11 w-11 text-amber-400" />
            <p className="text-xs leading-relaxed text-white/75">
              {bn
                ? 'এই ব্রাউজারে লাইভ ক্যামেরা পাওয়া যায়নি। অন্য ডিভাইস থেকে পাওয়া ৪ ডিজিটের কোডটি "৪ ডিজিটের কোড দিন" বক্সে লিখুন অথবা ফোন অ্যাপ দিয়ে স্ক্যান করুন।'
                : 'No live camera detected in this browser. Tap "Enter 4-Digit Code" and type the 4 digits shown on your other device, or scan with the Android app.'}
            </p>
            <Button variant="primary" className="w-full" onPress={onClose}>
              {bn ? 'ঠিক আছে' : 'Got it'}
            </Button>
          </div>
        ) : (
          <div className="space-y-2">
            <video ref={video} className="aspect-square w-full rounded-2xl bg-black object-cover" />
            <p className="text-xs text-white/60">
              {bn ? 'PC বা TV-র QR কোডের দিকে ক্যামেরা ধরুন' : 'Point your camera at the QR code on PC or TV'}
            </p>
          </div>
        )}
      </div>
    </div>
  );
}

export function LinkDevicesCard() {
  const lang = useLang();
  const bn = lang === 'bn';
  const st = useSyncState();
  const [roomKey, setRoomKey] = useState<string>(() => getSyncKey());
  const [showCode, setShowCode] = useState(false);
  const [showInput, setShowInput] = useState(false);
  const [scanOpen, setScanOpen] = useState(false);
  const [inputVal, setInputVal] = useState('');
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    const k = getSyncKey();
    if (k) {
      if (!roomKey) setRoomKey(k);
      if (!st.pairPin) createPairPin();
    } else if (isTV() || platform() === 'hub' || platform() === 'web') {
      ensureSyncRoom().then((created) => {
        setRoomKey(created);
        createPairPin();
      });
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [st.paired]);

  const onShowQr = async () => {
    const k = await ensureSyncRoom();
    setRoomKey(k);
    createPairPin();
  };

  const onPair = async (override?: string) => {
    const val = (override ?? inputVal).trim();
    if (!val) return;
    setBusy(true);
    const res = await pairWithInputResult(val);
    setBusy(false);
    toast(res.msg, res.ok ? 'ok' : 'err');
    if (res.ok) {
      setRoomKey(getSyncKey());
      setInputVal('');
      setShowInput(false);
      setScanOpen(false);
      createPairPin();
    }
  };

  const onScanClick = async () => {
    if (isAndroid()) {
      const native = await scanQrNative();
      if (native) {
        if (native.denied) {
          toast(bn ? 'QR স্ক্যান করতে ক্যামেরা পারমিশন দিন' : 'Please allow camera permission to scan QR', 'err');
          return;
        }
        if (native.value) onPair(native.value);
        return;
      }
    }
    setScanOpen(true);
  };

  const onSyncNow = async () => {
    const ok = await pushSyncNow();
    toast(ok ? (bn ? 'এইমাত্র সিংক হয়েছে ✓' : 'Synced just now ✓') : bn ? 'এখন সিংক করা যায়নি' : 'Could not sync right now', ok ? 'ok' : 'err');
  };

  const onUnlink = () => {
    unlinkSync();
    setRoomKey('');
    setShowCode(false);
    toast(bn ? 'ডিভাইস আনলিংক হয়েছে (লোকাল হিস্ট্রি নিরাপদ আছে)' : 'Unlinked device (local watch history kept)');
  };

  return (
    <div className="space-y-4 rounded-2xl bg-ink-900 p-5 ring-1 ring-white/10">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h3 className="text-sm font-semibold uppercase tracking-widest text-amber-400">
          {bn ? 'ডিভাইস লিংক (ক্রস-ডিভাইস QR সিংক)' : 'Link Devices (Cross-Device QR Sync)'}
        </h3>
        <span
          className={
            st.paired
              ? 'inline-flex items-center gap-1.5 rounded-full bg-emerald-500/15 px-3 py-1 text-xs font-bold text-emerald-300 ring-1 ring-emerald-500/30'
              : 'inline-flex items-center gap-1.5 rounded-full bg-white/5 px-3 py-1 text-xs font-semibold text-white/60 ring-1 ring-white/10'
          }
        >
          <span>{st.syncing ? '↻' : '●'}</span>
          <span>
            {st.paired
              ? st.devices.length > 1
                ? bn
                  ? `সিংকড · ${st.devices.length}টি ডিভাইস`
                  : `Synced · ${st.devices.length} devices`
                : bn
                  ? 'সিংক চালু'
                  : 'Sync active'
              : bn
                ? 'শুধু এই ডিভাইসে'
                : 'Local only'}
          </span>
        </span>
      </div>

      <p className="text-sm text-white/65">
        {bn
          ? 'কোনো অ্যাকাউন্ট বা লগইন ছাড়াই! QR স্ক্যান করুন অথবা ৪ ডিজিটের পেয়ার কোড দিন — PC, Android ফোন ও টিভিতে Continue Watching, ঠিক যেখানে থেমেছিলেন আর Watchlist সিংক থাকবে।'
          : 'No account or login needed. Scan the QR code or enter the 4-digit Pair Code to sync Continue Watching, exact playback position & Watchlist across PC, Android & TV.'}
      </p>

      <div className="flex flex-col gap-5 sm:flex-row sm:items-center">
        {roomKey ? (
          <div className="flex flex-col items-center gap-2.5">
            <QrSvg data={qrPayloadFor(roomKey)} size={180} />
            <div className="flex items-center gap-2 rounded-xl bg-black/50 px-3 py-1.5 ring-1 ring-white/15">
              <div>
                <p className="text-[10px] font-bold uppercase tracking-wider text-white/50">
                  {bn ? '৪ ডিজিটের পেয়ার কোড' : '4-DIGIT PAIR CODE'}
                </p>
                <p className="font-mono text-lg font-black tracking-[0.22em] text-white">
                  {st.pairPin ? st.pairPin.split('').join(' ') : '• • • •'}
                </p>
              </div>
              {st.pairPin ? (
                <button
                  type="button"
                  onClick={() => copyText(st.pairPin, bn ? '৪ ডিজিট কোড' : '4-digit code', bn)}
                  className="rounded-lg bg-white/10 px-2 py-1 text-xs font-bold text-white hover:bg-white/20"
                >
                  {bn ? 'কপি' : 'Copy'}
                </button>
              ) : null}
              <button
                type="button"
                aria-label="Refresh code"
                onClick={() => createPairPin(true)}
                className="rounded-lg bg-white/10 p-1.5 text-white/80 hover:bg-white/20"
              >
                <RefreshCw className="h-3.5 w-3.5" />
              </button>
            </div>
          </div>
        ) : null}

        <div className="flex-1 space-y-3">
          <div className="flex flex-wrap gap-2">
            {!isTV() ? (
              <Button variant="primary" icon={<Camera className="h-4 w-4" />} onPress={onScanClick}>
                {bn ? 'QR কোড স্ক্যান' : 'Scan QR Code'}
              </Button>
            ) : null}
            {!roomKey ? (
              <Button variant="glass" onPress={onShowQr}>
                {bn ? 'আমার QR ও কোড দেখুন' : 'Show My QR & Code'}
              </Button>
            ) : null}
            <Button variant="glass" onPress={() => setShowInput((v) => !v)}>
              {bn ? '৪ ডিজিটের কোড দিন' : 'Enter 4-Digit Code'}
            </Button>
            {roomKey ? (
              <Button variant="glass" onPress={onSyncNow}>
                {st.syncing ? (bn ? 'সিংক হচ্ছে…' : 'Syncing…') : bn ? 'এখন সিংক করুন' : 'Sync now'}
              </Button>
            ) : null}
            {roomKey ? (
              <Button variant="glass" onPress={() => setShowCode((v) => !v)}>
                {showCode ? (bn ? 'ব্যাকআপ লুকান' : 'Hide Backup') : bn ? 'ব্যাকআপ কী' : 'Backup Key'}
              </Button>
            ) : null}
            {st.paired ? (
              <Button variant="glass" className="text-red-300" onPress={onUnlink}>
                {bn ? 'আনলিংক' : 'Unlink'}
              </Button>
            ) : null}
          </div>

          {showCode && roomKey ? (
            <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl bg-black/40 p-3 ring-1 ring-white/10">
              <div className="min-w-0">
                <p className="text-xs text-white/50">{bn ? 'স্থায়ী ব্যাকআপ কী (ভবিষ্যতে রিস্টোরের জন্য):' : 'Permanent Backup Key (for future restore):'}</p>
                <p className="mt-0.5 break-all font-mono text-xs font-bold tracking-wider text-white">{formatPairCode(roomKey)}</p>
              </div>
              <Button variant="glass" className="text-xs" onPress={() => copyText(formatPairCode(roomKey), bn ? 'ব্যাকআপ কী' : 'Backup key', bn)}>
                {bn ? 'কপি' : 'Copy'}
              </Button>
            </div>
          ) : null}

          {showInput ? (
            <div className="flex flex-wrap gap-2">
              <input
                value={inputVal}
                onChange={(e) => setInputVal(e.target.value)}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') onPair();
                }}
                placeholder={bn ? '৪ ডিজিট কোড (যেমন 4829) বা ব্যাকআপ কী' : 'Enter 4-digit code (e.g. 4829) or backup key'}
                className="min-w-0 flex-1 rounded-xl bg-ink-800 px-3 py-2 font-mono text-sm font-bold tracking-wider text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
              />
              <Button variant="primary" onPress={() => onPair()}>
                {busy ? '…' : bn ? 'লিংক করুন' : 'Link'}
              </Button>
            </div>
          ) : null}
        </div>
      </div>

      {st.paired && st.devices.length > 0 ? (
        <div className="space-y-2 border-t border-white/10 pt-3">
          <p className="text-xs font-bold uppercase tracking-wider text-white/50">
            {bn ? `সংযুক্ত ডিভাইস (${st.devices.length})` : `Linked devices (${st.devices.length})`}
          </p>
          <div className="grid gap-2 sm:grid-cols-2">
            {st.devices.map((d) => (
              <div key={d.id} className="flex items-center justify-between gap-2 rounded-xl bg-white/5 px-3 py-2 text-xs">
                <div className="min-w-0">
                  <p className="truncate font-bold text-white">{d.name}</p>
                  <p className="text-white/50">{d.plat.toUpperCase()}</p>
                </div>
                <span className="font-bold text-emerald-400">✓</span>
              </div>
            ))}
          </div>
        </div>
      ) : null}

      {scanOpen ? (
        <SyncQrScanModal
          bn={bn}
          onClose={() => setScanOpen(false)}
          onResult={(val) => {
            onPair(val);
          }}
        />
      ) : null}
    </div>
  );
}

function SupportSubmitBox({ compact = false, onSubmitted }: { compact?: boolean; onSubmitted?: () => void }) {
  const bn = useLang() === 'bn';
  const st = useSyncState();
  const [method, setMethod] = useState<'bkash' | 'nagad' | 'bmac'>('bkash');
  const [trxId, setTrxId] = useState('');
  const [amount, setAmount] = useState('');
  const [wallName, setWallName] = useState('');
  const [busy, setBusy] = useState(false);
  const [checking, setChecking] = useState(false);
  const [forceForm, setForceForm] = useState(false);

  const onSubmit = async () => {
    setBusy(true);
    const res = await submitSupportRequest({ method, trxId, amount, wallName });
    setBusy(false);
    toast(res.msg, res.ok ? 'ok' : 'err');
    if (res.ok) {
      setTrxId('');
      setAmount('');
      setForceForm(false);
      onSubmitted?.();
    }
  };

  const onCheck = async () => {
    setChecking(true);
    await pullSync(true);
    setChecking(false);
    toast(
      bn ? 'স্ট্যাটাস চেক করা হয়েছে ✓' : 'Checked status ✓',
      'ok',
    );
  };

  if (st.pendingRequest && !forceForm) {
    return (
      <div className={`space-y-2 rounded-xl bg-emerald-500/10 ring-1 ring-emerald-500/35 ${compact ? 'p-3' : 'p-4'}`}>
        <p className="text-sm font-bold text-emerald-300">
          ⏳ {bn ? 'ভেরিফিকেশন অপেক্ষায় আছে ✓' : 'Verification pending ✓'}
        </p>
        <p className="text-xs leading-relaxed text-white/75">
          {bn
            ? 'আপনার TrxID পৌঁছে গেছে! অ্যাপ্রুভ হলেই ৩০ দিন কোনো পপআপ আসবে না এবং সব লিংকড ডিভাইসে ৫টি থিম অটো আনলক হবে।'
            : 'Your TrxID was received! Once approved, this popup stays hidden for 30 days & all 5 themes unlock automatically across your linked devices.'}
        </p>
        <div className="flex flex-wrap gap-2">
          <Button variant="glass" className="text-xs" onPress={onCheck}>
            {checking ? '…' : bn ? 'স্ট্যাটাস চেক করুন' : 'Check status'}
          </Button>
          <Button variant="glass" className="text-xs text-white/60" onPress={() => setForceForm(true)}>
            {bn ? 'আরেকটি দিন' : 'Submit another'}
          </Button>
        </div>
      </div>
    );
  }

  return (
    <div className={`space-y-2.5 rounded-xl bg-white/5 ring-1 ring-white/15 ${compact ? 'p-3' : 'p-4'}`}>
      <div>
        <p className="text-sm font-bold text-white">
          {bn ? 'সাপোর্ট ভেরিফাই করুন (অটো-আনলক)' : 'Verify Your Support (Auto-Unlock)'}
        </p>
        <p className="mt-0.5 text-xs text-white/60">
          {bn
            ? 'bKash/Nagad-এ পাঠিয়ে থাকলে TrxID বা শেষ ৪ ডিজিট দিন — অ্যাপ্রুভ করলেই পুরো মাস পপআপ বন্ধ থাকবে ও ৫টি থিম অটো আনলক হবে।'
            : 'Sent via bKash/Nagad? Submit your TrxID or last 4 digits — once approved, popup hides for 30 days & all 5 themes unlock automatically.'}
        </p>
      </div>
      <div className="flex flex-wrap gap-1.5">
        {(
          [
            ['bkash', 'bKash', '#e2136e'],
            ['nagad', 'Nagad', '#f97316'],
          ] as const
        ).map(([id, label, color]) => (
          <button
            key={id}
            type="button"
            onClick={() => setMethod(id)}
            style={method === id ? { backgroundColor: color, color: '#ffffff' } : undefined}
            className={`rounded-full px-3 py-1 text-xs font-bold transition ${
              method === id ? '' : 'bg-ink-800 text-white/70 ring-1 ring-white/15'
            }`}
          >
            {label}
          </button>
        ))}
      </div>
      <input
        value={trxId}
        onChange={(e) => setTrxId(e.target.value)}
        placeholder={bn ? 'TrxID অথবা শেষ ৪ ডিজিট (যেমন 9A8B7C বা 4821)' : 'TrxID or last 4 digits (e.g. 9A8B7C or 4821)'}
        className="w-full rounded-xl bg-ink-800 px-3 py-2 font-mono text-sm text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
      />
      <div className="grid gap-2 sm:grid-cols-2">
        <input
          value={amount}
          onChange={(e) => setAmount(e.target.value)}
          placeholder={bn ? 'টাকা ৳ (ঐচ্ছিক)' : 'Amount ৳ (optional)'}
          className="rounded-xl bg-ink-800 px-3 py-2 text-sm text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
        />
        <input
          value={wallName}
          onChange={(e) => setWallName(e.target.value)}
          placeholder={bn ? 'Supporters Wall নাম (ঐচ্ছিক)' : 'Wall name (optional)'}
          className="rounded-xl bg-ink-800 px-3 py-2 text-sm text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
        />
      </div>
      <Button variant="primary" className="w-full" onPress={onSubmit}>
        {busy ? '…' : bn ? 'ভেরিফিকেশনের জন্য পাঠান' : 'Submit for Verification'}
      </Button>
    </div>
  );
}

let openPopupListeners = new Set<() => void>();
export function triggerSupportPopupPreview() {
  openPopupListeners.forEach((f) => f());
}

export function SupportPopupModal({ hidden = false }: { hidden?: boolean }) {
  const bn = useLang() === 'bn';
  const nav = useNavigate();
  const st = useSyncState();
  const [open, setOpen] = useState(false);
  const [showForm, setShowForm] = useState(false);

  useEffect(() => {
    const fn = () => {
      fetchSupportInfo();
      setShowForm(false);
      setOpen(true);
    };
    openPopupListeners.add(fn);
    return () => {
      openPopupListeners.delete(fn);
    };
  }, []);

  useEffect(() => {
    if (hidden) return;
    if (!shouldShowSupportPopup()) return;
    const t = setTimeout(async () => {
      const info = await fetchSupportInfo();
      const hasPay = !!(info.bkash || info.nagad || info.bmac || info.hasQr);
      if (hasPay && shouldShowSupportPopup()) {
        markSupportPopupShown();
        setOpen(true);
      }
    }, 3500);
    return () => clearTimeout(t);
  }, [hidden]);

  if (hidden || !open) return null;
  const info = st.supportInfo;

  return (
    <div className="fixed inset-0 z-[95] flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm">
      <div className="max-h-[90vh] w-full max-w-md overflow-y-auto rounded-2xl bg-ink-900 shadow-2xl ring-1 ring-amber-400/35">
        <div className="h-1.5 w-full" style={{ background: 'linear-gradient(90deg,#e50914,#f59e0b,#22c55e)' }} />
        <div className="space-y-3.5 p-5">
          <div className="flex items-start justify-between gap-2">
            <div>
              <h3 className="text-base font-extrabold text-white">
                ❤️ {bn ? 'জানালা ১০০% ফ্রি ও বিজ্ঞাপনমুক্ত রাখুন' : 'Keep Janala 100% Free & Ad-Free'}
              </h3>
              <p className="text-xs text-white/55">
                {bn ? 'স্বেচ্ছায় সাপোর্ট · পুরো মাস পপআপ বন্ধ থাকবে' : 'Voluntary support · hides popup for 30 days'}
              </p>
            </div>
            <button
              type="button"
              onClick={() => setOpen(false)}
              className="rounded-lg px-2 py-1 text-sm text-white/60 hover:bg-white/10 hover:text-white"
              aria-label="Close"
            >
              ✕
            </button>
          </div>

          <p className="text-xs leading-relaxed text-white/75">
            {bn
              ? 'জানালায় কোনো বিজ্ঞাপন বা সাবস্ক্রিপশন নেই। স্বেচ্ছায় সাপোর্ট করলে সার্ভার খরচ চালানো সহজ হয় — ভেরিফাই হলেই পুরো ৩০ দিন এই পপআপ আর আসবে না, আর সব ডিভাইসে ৫টি থিম ও Supporter ব্যাজ আনলক হবে।'
              : 'Janala has zero ads & zero subscriptions. Voluntary support helps cover server costs — once verified, this popup stays hidden for 30 days and unlocks 5 extra themes + Supporter badge on all linked devices.'}
          </p>

          {info?.hasQr ? (
            <div className="flex flex-col items-center gap-1.5">
              <img src={supportQrUrl()} alt="bKash / Nagad QR" className="h-36 w-36 rounded-xl bg-white object-contain p-1.5" />
              <span className="text-[11px] text-white/55">{bn ? 'bKash / Nagad অ্যাপ দিয়ে স্ক্যান করুন' : 'Scan with bKash / Nagad app'}</span>
            </div>
          ) : null}

          <div className="space-y-2">
            {info?.bkash ? (
              <div className="flex items-center justify-between gap-2 rounded-xl bg-white/5 px-3 py-2">
                <div>
                  <p className="text-[11px] font-bold text-pink-400">bKash (Personal)</p>
                  <p className="font-mono text-sm font-bold text-white">{info.bkash}</p>
                </div>
                <Button variant="glass" className="text-xs" onPress={() => copyText(info.bkash, 'bKash', bn)}>
                  {bn ? 'কপি' : 'Copy'}
                </Button>
              </div>
            ) : null}
            {info?.nagad ? (
              <div className="flex items-center justify-between gap-2 rounded-xl bg-white/5 px-3 py-2">
                <div>
                  <p className="text-[11px] font-bold text-orange-400">Nagad (Personal)</p>
                  <p className="font-mono text-sm font-bold text-white">{info.nagad}</p>
                </div>
                <Button variant="glass" className="text-xs" onPress={() => copyText(info.nagad, 'Nagad', bn)}>
                  {bn ? 'কপি' : 'Copy'}
                </Button>
              </div>
            ) : null}
          </div>

          {st.pendingRequest || showForm ? (
            <SupportSubmitBox compact onSubmitted={() => setShowForm(false)} />
          ) : (
            <Button variant="primary" className="w-full" onPress={() => setShowForm(true)}>
              {bn ? 'সাপোর্ট করেছি — TrxID দিয়ে ভেরিফাই করুন' : 'I Supported — Submit TrxID to Verify'}
            </Button>
          )}

          <div className="flex items-center justify-between gap-2 pt-1">
            <Button
              variant="glass"
              className="flex-1 text-xs"
              onPress={() => {
                setOpen(false);
                nav('/settings');
              }}
            >
              🎨 {bn ? 'থিম প্রিভিউ দেখুন' : 'Preview Themes'}
            </Button>
            <Button variant="glass" className="text-xs text-white/65" onPress={() => setOpen(false)}>
              {bn ? 'পরে' : 'Later'}
            </Button>
          </div>
        </div>
      </div>
    </div>
  );
}

export function ThemePreviewBar() {
  const bn = useLang() === 'bn';
  const nav = useNavigate();
  const st = useSyncState();
  if (st.previewLeft <= 0) return null;
  const th = JANALA_THEMES.find((x) => x.id === st.theme) || JANALA_THEMES[0];
  return (
    <div className="fixed bottom-20 left-1/2 z-[96] flex max-w-[92vw] -translate-x-1/2 items-center gap-2.5 rounded-2xl bg-ink-900/95 px-3.5 py-2 shadow-2xl md:bottom-5" style={{ border: `1.5px solid ${th.accent}` }}>
      <span className="truncate text-xs font-extrabold text-white">
        👁 {bn ? `প্রিভিউ: ${th.bn} · ${st.previewLeft} সে` : `Previewing ${th.en} · ${st.previewLeft}s`}
      </span>
      <button
        type="button"
        onClick={() => nav('/settings')}
        style={{ backgroundColor: th.accent }}
        className="rounded-lg px-2.5 py-1 text-xs font-extrabold text-white"
      >
        {bn ? 'আনলক' : 'Unlock'}
      </button>
      <button
        type="button"
        onClick={stopThemePreview}
        className="rounded-lg px-2 py-1 text-xs font-semibold text-white/75 hover:bg-white/10"
      >
        {bn ? 'বাদ দিন' : 'Exit'}
      </button>
    </div>
  );
}

export function SupportThemesCard() {
  const lang = useLang();
  const bn = lang === 'bn';
  const st = useSyncState();
  const [code, setCode] = useState('');
  const [wallName, setWallName] = useState('');
  const [busy, setBusy] = useState(false);
  const [showCodeBox, setShowCodeBox] = useState(false);

  useEffect(() => {
    fetchSupportInfo();
    if (getSyncKey()) pullSync(true);
  }, []);

  const info = st.supportInfo;
  const daysLeft = supporterDaysLeft();

  const onRedeem = async () => {
    if (!code.trim()) return;
    setBusy(true);
    const res = await redeemSupporterCode(code, wallName);
    setBusy(false);
    toast(res.msg, res.ok ? 'ok' : 'err');
    if (res.ok) {
      setCode('');
      setWallName('');
    }
  };

  return (
    <div className="space-y-4 rounded-2xl bg-ink-900 p-5 ring-1 ring-white/10">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="flex flex-wrap items-center gap-2">
          <h3 className="text-sm font-semibold uppercase tracking-widest text-amber-400">
            {bn ? 'জানালা সাপোর্ট ও থিম ❤️' : 'Support Janala & Themes ❤️'}
          </h3>
          {st.supporter ? (
            <span className="inline-flex items-center gap-1 rounded-full bg-amber-400/15 px-2.5 py-0.5 text-xs font-bold text-amber-300 ring-1 ring-amber-400/35">
              ✨ {daysLeft === null ? (bn ? 'সাপোর্টার · Lifetime' : 'Supporter · Lifetime') : bn ? `সাপোর্টার · ${daysLeft} দিন বাকি` : `Supporter · ${daysLeft}d left`}
            </span>
          ) : null}
        </div>
        <Button variant="glass" className="text-xs" onPress={triggerSupportPopupPreview}>
          👁 {bn ? 'সাপোর্ট পপআপ প্রিভিউ' : 'Preview Support Popup'}
        </Button>
      </div>

      <p className="text-sm text-white/65">
        {bn
          ? info?.noteBn || 'সব মুভি, লাইভ টিভি ও ক্রস-ডিভাইস সিংক ১০০% ফ্রি। স্বেচ্ছায় সাপোর্ট করলে পুরো ৩০ দিন রিমাইন্ডার পপআপ বন্ধ থাকে এবং সব পেয়ার্ড ডিভাইসে Supporter ব্যাজ ও ৫টি এক্সট্রা থিম আনলক হয়।'
          : info?.noteEn || 'All movies, Live TV & Cross-Device Sync are 100% free forever. Voluntary support hides reminders for 30 days and unlocks the Supporter badge + 5 extra themes across all linked devices.'}
      </p>

      <div className="flex flex-wrap items-center justify-between gap-2 text-xs text-white/55">
        <span>{bn ? 'অ্যাপ থিম' : 'App Themes'}</span>
        <span>
          {st.supporter
            ? bn
              ? 'সব ৬টি থিম আনলকড ✨'
              : 'All 6 themes unlocked ✨'
            : bn
              ? 'লকড থিমে ট্যাপ করে ১৫ সেকেন্ড লাইভ প্রিভিউ দেখুন'
              : 'Tap any locked theme to preview live for 15s'}
        </span>
      </div>

      <div className="grid grid-cols-2 gap-2.5 sm:grid-cols-3">
        {JANALA_THEMES.map((th) => {
          const active = st.theme === th.id;
          const locked = !th.free && !st.supporter;
          const previewingThis = active && st.previewLeft > 0;
          return (
            <Button
              key={th.id}
              variant="glass"
              className="flex flex-col items-stretch gap-2 rounded-xl p-2.5 text-left"
              style={active ? { borderColor: th.accent, boxShadow: `0 0 0 2px ${th.accent}` } : undefined}
              onPress={() => {
                if (locked) {
                  startThemePreview(th.id, 15);
                  toast(
                    bn
                      ? `👁 ১৫ সেকেন্ডের লাইভ প্রিভিউ: ${th.bn} — হোম বা মুভি ঘুরে দেখুন!`
                      : `👁 Live preview: ${th.en} for 15s — explore the app!`,
                  );
                  return;
                }
                setAppTheme(th.id);
                toast(bn ? `থিম চালু হয়েছে: ${th.bn}` : `Theme applied: ${th.en}`);
              }}
            >
              {/* Miniature Janala UI preview */}
              <div className="rounded-lg p-2" style={{ backgroundColor: th.bg, border: '1px solid rgba(255,255,255,0.12)' }}>
                <div className="mb-1.5 flex items-center justify-between">
                  <div className="flex items-center gap-1">
                    <span className="inline-block h-2 w-2 rounded-full" style={{ backgroundColor: th.accent }} />
                    <span className="inline-block h-1 w-7 rounded bg-white/40" />
                  </div>
                  <span className="rounded px-1.5 py-0.5 text-[8px] font-black text-white" style={{ backgroundColor: th.accent }}>
                    PLAY
                  </span>
                </div>
                <div className="grid grid-cols-3 gap-1">
                  {[0, 1, 2].map((idx) => (
                    <div
                      key={idx}
                      className="flex h-8 flex-col justify-end overflow-hidden rounded"
                      style={{
                        backgroundColor: idx === 0 ? '#18181f' : '#111117',
                        border: idx === 0 ? `1px solid ${th.accent}` : '1px solid rgba(255,255,255,0.08)',
                      }}
                    >
                      {idx === 0 ? (
                        <div className="h-1 w-full bg-black/60">
                          <div className="h-full w-2/3" style={{ backgroundColor: th.accent }} />
                        </div>
                      ) : null}
                    </div>
                  ))}
                </div>
              </div>
              <div className="flex items-center justify-between gap-1">
                <span className="truncate text-xs font-bold text-white">{bn ? th.bn : th.en}</span>
                {previewingThis ? (
                  <span className="shrink-0 rounded-full px-1.5 py-0.5 text-[10px] font-extrabold text-white" style={{ backgroundColor: th.accent }}>
                    👁 {st.previewLeft}s
                  </span>
                ) : active ? (
                  <span className="shrink-0 text-xs font-extrabold" style={{ color: th.accent }}>
                    ✓
                  </span>
                ) : locked ? (
                  <span className="shrink-0 rounded-full bg-amber-400/15 px-1.5 py-0.5 text-[10px] font-bold text-amber-300 ring-1 ring-amber-400/30">
                    👁 {bn ? '১৫সে' : 'Try 15s'}
                  </span>
                ) : (
                  <span className="shrink-0 text-[10px] text-white/50">{bn ? 'ফ্রি' : 'Free'}</span>
                )}
              </div>
            </Button>
          );
        })}
      </div>

      {info && (info.bkash || info.nagad || info.bmac || info.hasQr) ? (
        <div className="space-y-2 border-t border-white/10 pt-3">
          <p className="text-xs font-bold uppercase tracking-wider text-white/50">{bn ? 'যেভাবে সাপোর্ট করবেন' : 'How to support'}</p>
          <div className="flex flex-col gap-3 sm:flex-row sm:items-start">
            {info.hasQr ? (
              <div className="flex shrink-0 flex-col items-center gap-1.5 rounded-xl bg-white/5 p-3">
                <img src={supportQrUrl()} alt="bKash / Nagad QR" className="h-36 w-36 rounded-xl bg-white object-contain p-1.5" />
                <p className="text-xs text-white/65">{bn ? 'bKash / Nagad দিয়ে স্ক্যান' : 'Scan with bKash / Nagad'}</p>
              </div>
            ) : null}
            <div className="flex-1 space-y-2">
              {info.bkash ? (
                <div className="flex items-center justify-between gap-2 rounded-xl bg-white/5 px-3 py-2.5">
                  <div>
                    <p className="text-xs font-bold text-pink-400">bKash (Personal)</p>
                    <p className="font-mono text-sm text-white">{info.bkash}</p>
                  </div>
                  <Button variant="glass" className="text-xs" onPress={() => copyText(info.bkash, 'bKash', bn)}>
                    {bn ? 'কপি' : 'Copy'}
                  </Button>
                </div>
              ) : null}
              {info.nagad ? (
                <div className="flex items-center justify-between gap-2 rounded-xl bg-white/5 px-3 py-2.5">
                  <div>
                    <p className="text-xs font-bold text-orange-400">Nagad (Personal)</p>
                    <p className="font-mono text-sm text-white">{info.nagad}</p>
                  </div>
                  <Button variant="glass" className="text-xs" onPress={() => copyText(info.nagad, 'Nagad', bn)}>
                    {bn ? 'কপি' : 'Copy'}
                  </Button>
                </div>
              ) : null}
              {info.bmac ? (
                <div className="flex items-center justify-between gap-2 rounded-xl bg-white/5 px-3 py-2.5">
                  <div className="min-w-0">
                    <p className="text-xs font-bold text-amber-300">Buy Me a Coffee</p>
                    <p className="truncate text-xs text-white/60">{info.bmac}</p>
                  </div>
                  <Button variant="glass" className="text-xs" onPress={() => openUrl(info.bmac)}>
                    {bn ? 'খুলুন' : 'Open'}
                  </Button>
                </div>
              ) : null}
            </div>
          </div>
        </div>
      ) : null}

      {!st.supporter ? <SupportSubmitBox /> : null}

      <div className="rounded-xl bg-white/5 ring-1 ring-white/10">
        <button
          type="button"
          onClick={() => setShowCodeBox((v) => !v)}
          className="flex w-full items-center justify-between px-3.5 py-2.5 text-left text-xs font-bold text-white/75"
        >
          <span>🔑 {bn ? 'Supporter কোড (SUP-…) আছে?' : 'Have a Supporter Code (SUP-…)?'}</span>
          <span>{showCodeBox ? '▲' : '▼'}</span>
        </button>
        {showCodeBox ? (
          <div className="space-y-2 border-t border-white/10 p-3.5">
            <div className="grid gap-2 sm:grid-cols-2">
              <input
                value={code}
                onChange={(e) => setCode(e.target.value)}
                placeholder="SUP-XXXX-XXXX"
                className="rounded-xl bg-ink-800 px-3 py-2 font-mono text-sm uppercase text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
              />
              <input
                value={wallName}
                onChange={(e) => setWallName(e.target.value)}
                placeholder={bn ? 'Supporters Wall নাম (ঐচ্ছিক)' : 'Name for Supporters Wall (optional)'}
                className="rounded-xl bg-ink-800 px-3 py-2 text-sm text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
              />
            </div>
            <Button variant="primary" onPress={onRedeem}>
              {busy ? '…' : bn ? 'কোড অ্যাক্টিভ করুন' : 'Redeem Code'}
            </Button>
          </div>
        ) : null}
      </div>

      {info?.telegram ? (
        <Button variant="glass" className="text-xs text-sky-300" onPress={() => openUrl(info.telegram)}>
          {bn ? 'সাহায্য লাগলে Telegram-এ মেসেজ দিন →' : 'Need help? Contact on Telegram →'}
        </Button>
      ) : null}

      {info && info.supporters.length > 0 ? (
        <div className="space-y-2 border-t border-white/10 pt-3">
          <p className="text-xs font-bold uppercase tracking-wider text-amber-400">{bn ? 'আমাদের সাপোর্টাররা ❤️' : 'Supporters Wall ❤️'}</p>
          <div className="flex flex-wrap gap-2">
            {info.supporters.map((s, idx) => (
              <span key={`${s.name}-${idx}`} className="rounded-full bg-amber-400/10 px-3 py-1 text-xs font-semibold text-amber-200 ring-1 ring-amber-400/25">
                ✨ {s.name}
              </span>
            ))}
          </div>
        </div>
      ) : null}
    </div>
  );
}

export function SupporterBadgeInline() {
  const st = useSyncState();
  const bn = settings.get().lang === 'bn';
  if (!st.supporter) return null;
  return (
    <span className="inline-flex items-center gap-1 rounded-full bg-amber-400/15 px-2 py-0.5 text-xs font-bold text-amber-300 ring-1 ring-amber-400/35">
      ✨ {bn ? 'সাপোর্টার' : 'Supporter'}
    </span>
  );
}
