import { Camera, RefreshCw, X } from 'lucide-react';
import { useEffect, useMemo, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { setFocus } from '@noriginmedia/norigin-spatial-navigation';
import { Button, F, FocusWrap, Zone } from '../../../components/ui';
import { encodeQrMatrix } from '../../../lib/qr';
import { guardBack, openUrl, scanQrNative } from '../../../lib/native';
import { isAndroid, isTV, platform } from '../../../lib/platform';
import { settings } from '../../../lib/settings';
import { useLang } from '../../../lib/i18n';
import { toast } from '../../../lib/store';
import {
  createPairPin,
  dismissFeedbackReply,
  dismissSupportDecision,
  ensureSyncRoom,
  fetchSupportInfo,
  getSavedUserName,
  getSyncKey,
  JANALA_THEMES,
  markSupportPopupShown,
  pairWithInputResult,
  pullSync,
  qrPayloadFor,
  redeemSupporterCode,
  setAppTheme,
  shouldShowSupportPopup,
  startThemePreview,
  stopThemePreview,
  submitSupportRequest,
  submitUserFeedback,
  supporterDaysLeft,
  supportBankQrUrl,
  supportQrUrl,
  unlinkSync,
  useSyncState,
} from '../../../lib/sync';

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
          <F onPress={onClose} className="[&.is-focused]:ring-2 [&.is-focused]:ring-white rounded-full bg-white/10 p-1.5 text-white/75 hover:bg-white/20">
            <X className="h-4 w-4" />
          </F>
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

  const onUnlink = () => {
    unlinkSync();
    setRoomKey('');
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
                <F
                  onPress={() => copyText(st.pairPin, bn ? '৪ ডিজিট কোড' : '4-digit code', bn)}
                  className="rounded-lg bg-white/10 px-2 py-1 text-xs font-bold text-white hover:bg-white/20"
                >
                  {bn ? 'কপি' : 'Copy'}
                </F>
              ) : null}
              <F
                title="Refresh code"
                onPress={() => createPairPin(true)}
                className="rounded-lg bg-white/10 p-1.5 text-white/80 hover:bg-white/20"
              >
                <RefreshCw className="h-3.5 w-3.5" />
              </F>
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
            {st.paired ? (
              <Button variant="glass" className="text-red-300" onPress={onUnlink}>
                {bn ? 'আনলিংক' : 'Unlink'}
              </Button>
            ) : null}
          </div>

          {showInput ? (
            <div className="flex flex-wrap gap-2">
              <FocusWrap className="w-full min-w-0 flex-1 rounded-xl">
              <input
                inputMode="numeric"
                maxLength={4}
                value={inputVal}
                onChange={(e) => setInputVal(e.target.value.replace(/\D/g, '').slice(0, 4))}
                onKeyDown={(e) => {
                  if (e.key === 'Enter') onPair();
                }}
                placeholder={bn ? '৪ ডিজিটের কোড (যেমন 4829)' : '4-digit code (e.g. 4829)'}
                className="min-w-0 flex-1 rounded-xl bg-ink-800 px-3 py-2 font-mono text-base font-extrabold tracking-[0.28em] text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
              />
              </FocusWrap>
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

function compressProofImage(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error('read failed'));
    reader.onload = () => {
      const img = new Image();
      img.onerror = () => reject(new Error('invalid image'));
      img.onload = () => {
        const maxW = 900;
        const scale = img.width > maxW ? maxW / img.width : 1;
        const w = Math.max(1, Math.round(img.width * scale));
        const h = Math.max(1, Math.round(img.height * scale));
        const canvas = document.createElement('canvas');
        canvas.width = w;
        canvas.height = h;
        const ctx = canvas.getContext('2d');
        if (!ctx) return reject(new Error('canvas unavailable'));
        ctx.drawImage(img, 0, 0, w, h);
        let q = 0.82;
        let data = canvas.toDataURL('image/jpeg', q);
        while (data.length > 220_000 && q > 0.35) {
          q -= 0.1;
          data = canvas.toDataURL('image/jpeg', q);
        }
        resolve(data);
      };
      img.src = String(reader.result || '');
    };
    reader.readAsDataURL(file);
  });
}

function SupportSubmitBox({ compact = false, onSubmitted }: { compact?: boolean; onSubmitted?: () => void }) {
  const bn = useLang() === 'bn';
  const st = useSyncState();
  const hasBankQr = !!st.supportInfo?.hasBankQr;
  const [method, setMethod] = useState<'bkash' | 'bank_qr' | 'nagad' | 'bmac'>(hasBankQr ? 'bank_qr' : 'bkash');
  const [trxId, setTrxId] = useState('');
  const [amount, setAmount] = useState('');
  const [wallName, setWallName] = useState('');
  const [proofImg, setProofImg] = useState('');
  const proofRef = useRef<HTMLInputElement | null>(null);
  const [busy, setBusy] = useState(false);
  const [checking, setChecking] = useState(false);
  const [forceForm, setForceForm] = useState(false);
  const [showCode, setShowCode] = useState(isTV()); // TV: the code box is just there (no extra OK)
  const [supCode, setSupCode] = useState('');
  const [redeeming, setRedeeming] = useState(false);

  const onRedeem = async () => {
    setRedeeming(true);
    const res = await redeemSupporterCode(supCode, wallName);
    setRedeeming(false);
    toast(res.msg, res.ok ? 'ok' : 'err');
    if (res.ok) {
      setSupCode('');
      setShowCode(false);
      onSubmitted?.();
      triggerSupporterThankYou();
    }
  };

  const onSubmit = async () => {
    setBusy(true);
    const res = await submitSupportRequest({ method, trxId, amount, wallName, proofImg });
    setBusy(false);
    toast(res.msg, res.ok ? 'ok' : 'err');
    if (res.ok) {
      setTrxId('');
      setAmount('');
      setProofImg('');
      setForceForm(false);
      onSubmitted?.();
      triggerSupporterThankYou();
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
          {method === 'bank_qr'
            ? bn
              ? 'Bank BanglaQR-এ পাঠিয়ে থাকলে ব্যাংক রেফারেন্স / TrxID দিন অথবা পেমেন্টের স্ক্রিনশট দিন — অ্যাপ্রুভ করলেই ৫টি প্রিমিয়াম থিম অটো আনলক হবে।'
              : 'Sent via Bank BanglaQR? Enter your Bank Ref / TrxID or attach a payment screenshot — all 5 themes unlock automatically once verified.'
            : bn
              ? 'bKash-এ পাঠিয়ে থাকলে ১০ অক্ষরের TrxID দিন (যেমন: DLA0MAK256) অথবা পেমেন্টের স্ক্রিনশট দিন — অ্যাপ্রুভ করলেই ৫টি প্রিমিয়াম থিম অটো আনলক হবে।'
              : 'Sent via bKash? Enter your 10-character TrxID (e.g. DLA0MAK256) or attach your payment screenshot — all 5 themes unlock automatically once verified.'}
        </p>
      </div>
      {hasBankQr ? (
        <div className="grid grid-cols-2 gap-1.5">
          <F
            onPress={() => setMethod('bank_qr')} onFocused={() => setMethod('bank_qr')}
            className={`rounded-lg py-1.5 [&.is-focused]:ring-2 [&.is-focused]:ring-white text-xs font-bold transition ${method === 'bank_qr' ? 'bg-emerald-500/20 text-emerald-300 ring-1 ring-emerald-400/40' : 'bg-white/5 text-white/65 ring-1 ring-white/10 hover:text-white'}`}
          >
            🏦 {bn ? 'ব্যাংক BanglaQR' : 'Bank BanglaQR'}
          </F>
          <F
            onPress={() => setMethod('bkash')} onFocused={() => setMethod('bkash')}
            className={`rounded-lg py-1.5 [&.is-focused]:ring-2 [&.is-focused]:ring-white text-xs font-bold transition ${method === 'bkash' ? 'bg-pink-500/20 text-pink-300 ring-1 ring-pink-400/40' : 'bg-white/5 text-white/65 ring-1 ring-white/10 hover:text-white'}`}
          >
            📱 bKash
          </F>
        </div>
      ) : null}
      {/* Samsung / Android TV: every box and button here must be reachable with the remote (bare inputs were skipped) */}
      <FocusWrap className="w-full rounded-xl">
      <input
        value={trxId}
        maxLength={10}
        onChange={(e) => setTrxId(e.target.value.toUpperCase().replace(/[^A-Z0-9]/g, ''))}
        placeholder={bn ? '১০ অক্ষরের bKash TrxID (যেমন: DLA0MAK256)' : '10-character bKash TrxID (e.g. DLA0MAK256)'}
        className="w-full rounded-xl bg-ink-800 px-3 py-2 font-mono text-sm tracking-wider text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
      />
      </FocusWrap>
      <div className="flex items-center gap-2">
        <F onPress={() => proofRef.current?.click()} className="flex-1 rounded-xl [&.is-focused]:ring-2 [&.is-focused]:ring-white">
        <label className="flex w-full cursor-pointer items-center justify-center gap-1.5 rounded-xl bg-white/8 px-3 py-2 text-xs font-bold text-white/85 ring-1 ring-white/15 transition hover:bg-white/15">
          <span>📸 {proofImg ? (bn ? 'স্ক্রিনশট পরিবর্তন করুন' : 'Change screenshot') : bn ? 'অথবা পেমেন্ট স্ক্রিনশট দিন (ঐচ্ছিক)' : 'Or attach payment screenshot (optional)'}</span>
          <input
            ref={proofRef}
            type="file"
            accept="image/*"
            className="hidden"
            onChange={async (e) => {
              const f = e.target.files?.[0];
              if (!f) return;
              try {
                const compressed = await compressProofImage(f);
                setProofImg(compressed);
                toast(bn ? 'স্ক্রিনশট যুক্ত হয়েছে ✓' : 'Screenshot attached ✓', 'ok');
              } catch {
                toast(bn ? 'ছবিটি নেওয়া যায়নি' : 'Could not read image', 'err');
              }
            }}
          />
        </label>
        </F>
        {proofImg && (
          <div className="flex items-center gap-1.5">
            <img src={proofImg} alt="Proof" className="h-9 w-9 rounded-lg object-cover ring-1 ring-white/25" />
            <F onPress={() => setProofImg('')} className="rounded-lg bg-red-500/20 px-2 py-1 text-xs font-bold text-red-300 hover:bg-red-500/30 [&.is-focused]:ring-2 [&.is-focused]:ring-white">
              ✕
            </F>
          </div>
        )}
      </div>
      <div className="grid gap-2 sm:grid-cols-2">
        <FocusWrap className="w-full rounded-xl">
        <input
          value={amount}
          onChange={(e) => setAmount(e.target.value)}
          placeholder={bn ? 'টাকা ৳ (যেমন: ৫০ / ১০০)' : 'Amount ৳ (e.g. 50 / 100)'}
          className="w-full rounded-xl bg-ink-800 px-3 py-2 text-sm text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
        />
        </FocusWrap>
        <FocusWrap className="w-full rounded-xl">
        <input
          value={wallName}
          onChange={(e) => setWallName(e.target.value)}
          placeholder={bn ? 'Supporters Wall নাম (ঐচ্ছিক)' : 'Wall name (optional)'}
          className="w-full rounded-xl bg-ink-800 px-3 py-2 text-sm text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
        />
        </FocusWrap>
      </div>
      <Button variant="primary" className="w-full" onPress={onSubmit}>
        {busy ? '…' : bn ? 'ভেরিফিকেশনের জন্য পাঠান' : 'Submit for Verification'}
      </Button>
      <div className="pt-1 text-center">
        <F
          onPress={() => setShowCode((v) => !v)}
          className="text-xs font-semibold text-white/65 underline-offset-2 hover:text-white hover:underline"
        >
          {bn ? 'গিফট / সাপোর্টার কোড আছে? (SUP-...)' : 'Have a supporter code? (SUP-...)'}
        </F>
      </div>
      {showCode && (
        <div className="flex gap-2">
          <FocusWrap className="w-full min-w-0 flex-1 rounded-xl">
          <input
            value={supCode}
            onChange={(e) => setSupCode(e.target.value.toUpperCase())}
            placeholder="SUP-XXXX-XXXX"
            className="min-w-0 flex-1 rounded-xl bg-ink-800 px-3 py-2 font-mono text-sm uppercase text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
          />
          </FocusWrap>
          <Button variant="glass" onPress={onRedeem} disabled={redeeming}>
            {redeeming ? '…' : bn ? 'চালু করুন' : 'Redeem'}
          </Button>
        </div>
      )}
    </div>
  );
}

let openPopupListeners = new Set<() => void>();
export function triggerSupportPopupPreview() {
  openPopupListeners.forEach((f) => f());
}

function QuickFeedbackBox({ bn }: { bn: boolean }) {
  const [mood, setMood] = useState<'love' | 'good' | 'idea'>('love');
  const [name, setName] = useState(() => getSavedUserName());
  const [msg, setMsg] = useState('');
  const [busy, setBusy] = useState(false);
  const [sent, setSent] = useState(false);

  if (sent) {
    return (
      <div className="rounded-xl border border-emerald-500/35 bg-emerald-500/10 p-3 text-center text-xs font-bold text-emerald-300">
        ✓ {bn ? 'আপনার মূল্যবান মতামত পৌঁছে গেছে, ধন্যবাদ! ❤️' : 'Your feedback has been sent, thank you! ❤️'}
      </div>
    );
  }

  const onSend = async () => {
    setBusy(true);
    const res = await submitUserFeedback({ mood, name, message: msg });
    setBusy(false);
    toast(res.msg, res.ok ? 'ok' : 'err');
    if (res.ok) {
      setMsg('');
      setSent(true);
    }
  };

  return (
    <div className="space-y-2 rounded-xl border border-white/10 bg-white/5 p-3">
      <p className="text-xs font-extrabold text-amber-300">
        💬 {bn ? 'জানালা কেমন লাগছে? নতুন কোনো ফিচার চান?' : 'How is Janala? Any feature ideas?'}
      </p>
      <div className="flex flex-wrap gap-1.5">
        {([
          ['love', bn ? '😍 দারুণ' : '😍 Love it'],
          ['good', bn ? '👍 ভালো' : '👍 Good'],
          ['idea', bn ? '💡 আইডিয়া' : '💡 Idea'],
        ] as const).map(([id, label]) => (
          <F
            key={id}
            onPress={() => setMood(id)}
            className={`[&.is-focused]:ring-2 [&.is-focused]:ring-white rounded-full px-2.5 py-1 text-[11px] font-bold transition ${
              mood === id ? 'bg-amber-400 text-black' : 'bg-white/10 text-white/75 hover:bg-white/20'
            }`}
          >
            {label}
          </F>
        ))}
      </div>
      <FocusWrap className="w-full rounded-xl">
      <input
        value={name}
        onChange={(e) => setName(e.target.value)}
        maxLength={50}
        placeholder={bn ? 'আপনার নাম * (আবশ্যিক)' : 'Your name * (required)'}
        className="w-full rounded-xl bg-ink-800 px-3 py-1.5 text-xs text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-amber-400"
      />
      </FocusWrap>
      <div className="flex gap-2">
        <FocusWrap className="w-full min-w-0 flex-1 rounded-xl">
        <input
          value={msg}
          onChange={(e) => setMsg(e.target.value)}
          placeholder={bn ? 'মতামত বা নতুন ফিচার লিখুন…' : 'Write feedback or feature request…'}
          className="min-w-0 flex-1 rounded-xl bg-ink-800 px-3 py-1.5 text-xs text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-amber-400"
        />
        </FocusWrap>
        <Button variant="glass" className="shrink-0 !px-3 !py-1.5 text-xs font-bold" onPress={() => void onSend()}>
          {busy ? '…' : bn ? 'পাঠান' : 'Send'}
        </Button>
      </div>
    </div>
  );
}

export function SupportPopupModal({ hidden = false }: { hidden?: boolean }) {
  const bn = useLang() === 'bn';
  const nav = useNavigate();
  const st = useSyncState();
  const [open, setOpen] = useState(false);
  const [showForm, setShowForm] = useState(false);

  useEffect(() => {
    const fn = () => {
      fetchSupportInfo(true);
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
    let alive = true;
    let t = setTimeout(async () => {
      const info = await fetchSupportInfo(true);
      const show = () => {
        if (!shouldShowSupportPopup(info)) return;
        // one popup at a time (What's new, a notice…): two on top of each other fight for the remote
        if (document.querySelector('.jl-modal')) {
          t = setTimeout(show, 3000);
          return;
        }
        markSupportPopupShown(info.popupVersion);
        setOpen(true);
      };
      if (alive) show();
    }, 3500);
    return () => {
      alive = false;
      clearTimeout(t);
    };
  }, [hidden]);

  useEffect(() => {
    if (!open || hidden) return;
    return guardBack(() => (setOpen(false), true));
  }, [open, hidden]);

  if (hidden || !open) return null;
  const info = st.supportInfo;
  const tv = isTV();
  const customTitle = bn ? info?.popupTitleBn : info?.popupTitleEn;
  const customBody = bn ? info?.popupBodyBn : info?.popupBodyEn;

  return (
    <div className="fixed inset-0 z-[95] flex items-center justify-center bg-black/75 p-4 backdrop-blur-sm" onClick={() => setOpen(false)}>
      <Zone trap className="jl-modal jl-modal-in flex max-h-[90vh] w-full max-w-md flex-col overflow-hidden rounded-2xl bg-ink-900 shadow-2xl ring-1 ring-amber-400/35">
        <div className="jl-grad-ribbon shrink-0" onClick={(e) => e.stopPropagation()} />
        <div className="flex-1 overflow-y-auto" onClick={(e) => e.stopPropagation()}>
          <div className="jl-stagger space-y-3.5 p-5">
            <div className="flex items-start justify-between gap-2">
              <div>
                <h3 className="text-base font-extrabold text-white">
                  {customTitle ? customTitle : `❤️ ${bn ? 'জানালা ১০০% ফ্রি ও বিজ্ঞাপনমুক্ত রাখুন' : 'Keep Janala 100% Free & Ad-Free'}`}
                </h3>
                <p className="text-xs text-white/55">
                  {bn ? 'স্বেচ্ছায় সাপোর্ট · ৫টি প্রিমিয়াম থিম ও Supporter ব্যাজ আনলক' : 'Voluntary support · unlocks 5 extra themes & Supporter badge'}
                </p>
              </div>
              <div className="flex shrink-0 items-center gap-1.5">
                <PopupLangToggle />
                <F
                  onPress={() => setOpen(false)}
                  className="rounded-lg px-3 py-1.5 text-sm text-white/60 hover:bg-white/10 hover:text-white [&.is-focused]:bg-white [&.is-focused]:text-black"
                >
                  ✕
                </F>
              </div>
            </div>

            {customBody ? (
              <p className="rounded-xl border border-amber-400/20 bg-amber-400/5 px-3 py-2 text-xs leading-relaxed text-amber-100/90">
                {customBody}
              </p>
            ) : null}

            <p className="text-xs leading-relaxed text-white/75">
              {bn ? (
                <span key="bn">
                  জানালা <span className="font-bold text-emerald-300">১০০% ফ্রি ও বিজ্ঞাপনমুক্ত</span>। সার্ভার ও মেইনটেন্যান্স খরচ চালাতে আপনি যেকোনো পরিমাণ (
                  <span className="font-bold text-pink-300">যেমন: ৳৫০ বা তার বেশি</span>) সাপোর্ট করতে পারেন ❤️ — ভেরিফাই হলেই আপনার সব ডিভাইসে{' '}
                  <span className="font-bold text-amber-300">৫টি প্রিমিয়াম থিম</span> ও{' '}
                  <span className="font-bold text-amber-300">✨ Supporter ব্যাজ</span> আনলক হয়ে যাবে।
                </span>
              ) : (
                <span key="en">
                  Janala is <span className="font-bold text-emerald-300">100% free &amp; ad-free</span>. To help cover server &amp; maintenance costs, you can support with any amount (
                  <span className="font-bold text-pink-300">e.g. ৳50 or more</span>) ❤️ — once verified,{' '}
                  <span className="font-bold text-amber-300">5 premium themes</span> &amp; your{' '}
                  <span className="font-bold text-amber-300">✨ Supporter badge</span> unlock automatically on all linked devices.
                </span>
              )}
            </p>

            {!tv ? <QuickFeedbackBox bn={bn} /> : null}

            {info && (info.hasBankQr || info.hasQr || info.bkash) ? (
              <SupportQrCard
                hasBankQr={!!info.hasBankQr}
                hasBkashQr={!!info.hasQr}
                bkashNumber={info.bkash || ''}
                bn={bn}
                tv={tv}
                compact
              />
            ) : null}

            {tv ? (
              <p className="rounded-xl border border-white/10 bg-white/5 px-3 py-2 text-[11px] leading-relaxed text-white/65">
                {bn
                  ? '💡 টিভিতে টাইপ করার দরকার নেই: ফোনে Janala (QR Sync করা থাকলে) থেকে TrxID সাবমিট করলেই এই টিভিতেও অটোমেটিক ৫টি থিম আনলক হয়ে যাবে!'
                  : '💡 Tip for TV: Submit TrxID from your linked phone Janala app — all 5 themes unlock on this TV automatically!'}
              </p>
            ) : st.pendingRequest || showForm ? (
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
                  openThemes(nav);
                }}
              >
                🎨 {bn ? 'থিম প্রিভিউ দেখুন' : 'Preview Themes'}
              </Button>
              <Button autoFocus={tv} variant="glass" className="text-xs text-white/65" onPress={() => setOpen(false)}>
                {bn ? 'পরে' : 'Later'}
              </Button>
            </div>
          </div>
        </div>
      </Zone>
    </div>
  );
}

/** Shown automatically once when Admin Approves (heartwarming celebration) or Rejects (dignified warning for fake TrxID). */
export function SupportDecisionModal({ hidden = false }: { hidden?: boolean }) {
  const bn = useLang() === 'bn';
  const nav = useNavigate();
  const st = useSyncState();
  const dec = st.supportDecision;

  useEffect(() => {
    if (!dec || hidden) return;
    return guardBack(() => (dismissSupportDecision(), true));
  }, [dec, hidden]);

  if (hidden || !dec) return null;
  const approved = dec.status === 'approved';

  return (
    <div className="fixed inset-0 z-[99] flex items-center justify-center bg-black/80 p-4 backdrop-blur-sm" onClick={dismissSupportDecision}>
      <Zone
        trap
        className={`jl-modal w-full max-w-md overflow-hidden rounded-3xl bg-ink-900 shadow-2xl ring-1 animate-pageIn ${
          approved ? 'ring-emerald-400/50' : 'ring-red-500/50'
        }`}
      >
        <div onClick={(e) => e.stopPropagation()}>
          <div
            className="h-1.5 w-full"
            style={{
              background: approved
                ? 'linear-gradient(90deg,#10b981,#f59e0b,#E2136E)'
                : 'linear-gradient(90deg,#ef4444,#f59e0b)',
            }}
          />
          <div className="p-5">
            <div className="flex items-center justify-between gap-2">
              <span
                className={`inline-flex items-center rounded-full border px-2.5 py-0.5 text-[10px] font-black tracking-wider ${
                  approved
                    ? 'border-emerald-400/40 bg-emerald-400/15 text-emerald-300'
                    : 'border-red-400/40 bg-red-500/15 text-red-300'
                }`}
              >
                {approved
                  ? bn ? '🎉 ভেরিফাই সম্পন্ন' : '🎉 VERIFIED SUPPORTER'
                  : bn ? '⚠️ ভেরিফিকেশন বাতিল' : '⚠️ VERIFICATION FAILED'}
              </span>
              <div className="flex items-center gap-1.5">
                <PopupLangToggle />
                <F
                  onPress={dismissSupportDecision}
                  className="[&.is-focused]:ring-2 [&.is-focused]:ring-white rounded-lg px-2 py-1 text-sm text-white/60 hover:bg-white/10 hover:text-white [&.is-focused]:bg-white [&.is-focused]:text-black"
                >
                  ✕
                </F>
              </div>
            </div>

            <div className="my-4 flex justify-center">
              <div className="relative flex items-center justify-center">
                {approved && (
                  <>
                    <span className="pointer-events-none absolute -left-7 -top-1 animate-bounce text-base">✨</span>
                    <span className="pointer-events-none absolute -right-7 top-0 animate-bounce text-base [animation-delay:180ms]">🎊</span>
                    <span className="pointer-events-none absolute -bottom-1 -left-5 animate-pulse text-xs">💚</span>
                    <span className="pointer-events-none absolute -bottom-1 -right-5 animate-pulse text-sm [animation-delay:250ms]">✨</span>
                  </>
                )}
                <div
                  className={`flex h-16 w-16 items-center justify-center rounded-full text-3xl shadow-lg ${
                    approved ? 'shadow-emerald-500/35' : ''
                  }`}
                  style={{
                    background: approved
                      ? 'linear-gradient(135deg,#10b981,#f59e0b)'
                      : 'linear-gradient(135deg,#dc2626,#7f1d1d)',
                  }}
                >
                  {approved ? '🎉' : '😔'}
                </div>
              </div>
            </div>

            <h3 className="text-center text-lg font-black text-white">
              {approved
                ? (() => {
                    const amt = dec.amount || 0;
                    const nm = (dec.name || st.supporterName || '').trim();
                    if (bn) {
                      if (amt > 0) return nm ? `আপনার ৳${amt} সাপোর্ট পেয়েছি, ধন্যবাদ ${nm}! ❤️` : `আপনার ৳${amt} সাপোর্ট পেয়েছি, প্রিয় সাপোর্টার! ❤️`;
                      return nm ? `আপনার সাপোর্ট ভেরিফাই হয়েছে, ধন্যবাদ ${nm}! ❤️` : 'আপনার সাপোর্ট ভেরিফাই হয়েছে, প্রিয় সাপোর্টার! ❤️';
                    }
                    if (amt > 0) return nm ? `Received your ৳${amt} support — Thank you, ${nm}! ❤️` : `Received your ৳${amt} support — Thank you! ❤️`;
                    return nm ? `Your Support is Verified — Thank you, ${nm}! ❤️` : 'Your Support is Verified, Dear Supporter! ❤️';
                  })()
                : bn ? 'দুঃখিত, এই TrxID-টি সঠিক নয়' : 'Sorry, This TrxID Could Not Be Verified'}
            </h3>

            <p className="mt-2.5 text-center text-xs leading-relaxed text-white/75">
              {approved
                ? bn
                  ? 'সত্যিকারের ভালো মানুষরাই অন্যের পরিশ্রমের মূল্য দিতে জানেন। আপনার আন্তরিক সাপোর্ট আমাদের মন ভরিয়ে দিয়েছে — জানালাকে সবার জন্য ১০০% ফ্রি, দ্রুত ও বিজ্ঞাপনমুক্ত রাখতে আপনিই আমাদের সবচেয়ে বড় শক্তি!'
                  : 'Truly kind people know how to value hard work. Your heartfelt support means the world to us — you are the reason Janala stays 100% free, fast & ad-free for everyone!'
                : bn
                  ? 'আমরা bKash-এ যাচাই করে দেখেছি — এই TrxID-তে কোনো পেমেন্ট আসেনি। জানালা সবার জন্য ১০০% ফ্রি এবং সাপোর্ট করা সম্পূর্ণ ঐচ্ছিক; টাকা না পাঠিয়ে ভুয়া তথ্য দেওয়াটা সত্যিই দুঃখজনক ও অনুচিত। অনুগ্রহ করে ভবিষ্যতে এমনটা করবেন না — আর সত্যিই ভুল হয়ে থাকলে সঠিক TrxID দিন।'
                  : "We checked bKash and found no payment matching this TrxID. Janala is 100% free for everyone and supporting is completely voluntary — submitting a fake TrxID without paying is truly disappointing. Please don't do this again; if it was a genuine mistake, feel free to submit the real TrxID."}
            </p>

            {approved ? (
              <div className="mt-4 flex items-start gap-2.5 rounded-2xl border border-emerald-500/35 bg-emerald-500/10 p-3">
                <span className="text-base">🎁</span>
                <p className="text-[11.5px] font-semibold leading-relaxed text-emerald-200">
                  {bn
                    ? 'আনলক হয়ে গেছে: আপনার সব লিংকড ডিভাইসে ✨ Supporter ব্যাজ ও ৫টি প্রিমিয়াম থিম এখন চালু!'
                    : 'Unlocked now: Your ✨ Supporter badge & all 5 premium themes are now active across all linked devices!'}
                </p>
              </div>
            ) : null}

            <div className="mt-4 flex items-center gap-2.5">
              {approved ? (
                <>
                  <Button
                    variant="primary"
                    className="flex-1 text-xs"
                    onPress={() => {
                      dismissSupportDecision();
                      openThemes(nav);
                    }}
                  >
                    🎨 {bn ? 'প্রিমিয়াম থিম দেখুন' : 'Explore Themes'}
                  </Button>
                  <Button autoFocus variant="glass" className="text-xs" onPress={dismissSupportDecision}>
                    {bn ? 'ধন্যবাদ! ❤️' : 'Thank You! ❤️'}
                  </Button>
                </>
              ) : (
                <Button autoFocus variant="glass" className="w-full text-xs" onPress={dismissSupportDecision}>
                  {bn ? 'বুঝতে পেরেছি' : 'I Understand'}
                </Button>
              )}
            </div>
          </div>
        </div>
      </Zone>
    </div>
  );
}

/** Reusable compact EN | বাংলা language toggle pill for popups & modals (focusable on TV). */
export function PopupLangToggle() {
  const bn = useLang() === 'bn';
  return (
    <F
      onPress={() => settings.set({ lang: bn ? 'en' : 'bn' })}
      className="flex items-center gap-1 rounded-full border border-white/15 bg-white/5 px-2.5 py-1 text-[11px] font-extrabold text-white/80 hover:bg-white/15 [&.is-focused]:bg-white [&.is-focused]:text-black"
    >
      <span className={bn ? 'opacity-50' : 'text-amber-300 [.is-focused>&]:text-black'}>EN</span>
      <span className="opacity-35">|</span>
      <span className={bn ? 'text-amber-300 [.is-focused>&]:text-black' : 'opacity-50'}>বাংলা</span>
    </F>
  );
}

const thankYouListeners = new Set<() => void>();
export function triggerSupporterThankYou() {
  thankYouListeners.forEach((fn) => fn());
}

/** Animated heartfelt Thank-You celebration popup shown immediately when a user submits their bKash support payment. */
export function SupporterThankYouModal({ hidden = false }: { hidden?: boolean }) {
  const bn = useLang() === 'bn';
  const nav = useNavigate();
  const [open, setOpen] = useState(false);

  useEffect(() => {
    const fn = () => setOpen(true);
    thankYouListeners.add(fn);
    return () => {
      thankYouListeners.delete(fn);
    };
  }, []);

  useEffect(() => {
    if (!open || hidden) return;
    return guardBack(() => (setOpen(false), true));
  }, [open, hidden]);

  if (hidden || !open) return null;

  return (
    <div
      className="fixed inset-0 z-[98] flex items-center justify-center bg-black/80 p-4 backdrop-blur-sm"
      onClick={() => setOpen(false)}
    >
      <Zone
        trap
        className="jl-modal w-full max-w-md overflow-hidden rounded-3xl bg-ink-900 shadow-2xl ring-1 ring-amber-400/50 animate-pageIn"
      >
        <div onClick={(e) => e.stopPropagation()}>
          <div className="h-1.5 w-full" style={{ background: 'linear-gradient(90deg,#E2136E,#f59e0b,#10b981)' }} />
          <div className="p-5">
            <div className="flex items-center justify-between gap-2">
              <span className="inline-flex items-center rounded-full border border-amber-400/40 bg-amber-400/15 px-2.5 py-0.5 text-[10px] font-black tracking-wider text-amber-300">
                {bn ? '✨ সাপোর্ট গৃহীত হয়েছে' : '✨ SUPPORT RECEIVED'}
              </span>
              <div className="flex items-center gap-1.5">
                <PopupLangToggle />
                <F
                  onPress={() => setOpen(false)}
                  className="rounded-lg px-2 py-1 text-sm text-white/60 hover:bg-white/10 hover:text-white [&.is-focused]:bg-white [&.is-focused]:text-black"
                >
                  ✕
                </F>
              </div>
            </div>

            <div className="relative mx-auto my-4 flex h-24 w-44 items-center justify-center">
              <div className="absolute h-20 w-20 animate-ping rounded-full bg-[#E2136E]/25" style={{ animationDuration: '2.2s' }} />
              <span className="absolute left-4 top-2 animate-bounce text-base" style={{ animationDuration: '2s' }}>✨</span>
              <span className="absolute right-4 top-3 animate-bounce text-base" style={{ animationDuration: '2.4s' }}>🎉</span>
              <span className="absolute bottom-2 left-6 animate-pulse text-xs">❤️</span>
              <span className="absolute bottom-2 right-6 animate-pulse text-xs">✨</span>
              <div
                className="relative flex h-16 w-16 items-center justify-center rounded-full text-2xl shadow-[0_0_24px_rgba(226,19,110,0.55)]"
                style={{ background: 'linear-gradient(135deg,#E2136E,#f59e0b)' }}
              >
                ❤️
              </div>
            </div>

            <h3 className="text-center text-lg font-black text-white">
              {bn ? 'অসংখ্য ধন্যবাদ, প্রিয় সাপোর্টার! ❤️' : 'Thank You, Dear Supporter! ❤️'}
            </h3>

            <p className="mt-2.5 text-center text-xs leading-relaxed text-white/75">
              {bn
                ? 'মানুষের পরিশ্রমকে যাঁরা মূল্যায়ন করেন, আপনি তাঁদেরই একজন। আপনার এই আন্তরিক সাপোর্ট ও উদারতা আমাকে জানালাকে আরও ভালো, দ্রুত এবং সবার জন্য ১০০% ফ্রি ও বিজ্ঞাপনমুক্ত রাখতে নতুন অনুপ্রেরণা জোগায়।'
                : 'People who truly recognize hard work make all the difference. Your generous support and kindness inspire me to keep making Janala faster, better, and 100% free & ad-free for everyone.'}
            </p>

            <div className="mt-4 flex items-start gap-2.5 rounded-2xl border border-emerald-500/35 bg-emerald-500/10 p-3">
              <span className="text-base">🎁</span>
              <p className="text-[11.5px] font-semibold leading-relaxed text-emerald-200">
                {bn
                  ? 'আপনার সাপোর্ট রিকোয়েস্ট জমা হয়েছে! ভেরিফাই হওয়া মাত্রই আপনার সব ডিভাইসে ✨ Supporter ব্যাজ ও ৫টি প্রিমিয়াম থিম অটো আনলক হয়ে যাবে।'
                  : 'Request received! As soon as it is verified, your ✨ Supporter badge & all 5 premium themes will unlock automatically across all your linked devices.'}
              </p>
            </div>

            <div className="mt-4 flex items-center gap-2.5">
              <Button
                variant="primary"
                className="flex-1 text-xs"
                onPress={() => {
                  setOpen(false);
                  openThemes(nav);
                }}
              >
                🎨 {bn ? 'প্রিমিয়াম থিম দেখুন' : 'Explore Themes'}
              </Button>
              <Button autoFocus={isTV()} variant="glass" className="text-xs" onPress={() => setOpen(false)}>
                {bn ? 'অসাধারণ!' : 'Awesome!'}
              </Button>
            </div>
          </div>
        </div>
      </Zone>
    </div>
  );
}

// "Preview Themes" and the like: Settings opens right on the theme cards, not at its top
let themesWanted = false;
const themesListeners = new Set<() => void>();
function openThemes(nav: (to: string) => void) {
  themesWanted = true;
  nav('/settings');
  themesListeners.forEach((f) => f()); // Settings may already be the open page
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
      <F
        onPress={() => openThemes(nav)}
        style={{ backgroundColor: th.accent }}
        className="[&.is-focused]:ring-2 [&.is-focused]:ring-white rounded-lg px-2.5 py-1 text-xs font-extrabold text-white"
      >
        {bn ? 'আনলক' : 'Unlock'}
      </F>
      <F
        onPress={stopThemePreview}
        className="[&.is-focused]:ring-2 [&.is-focused]:ring-white rounded-lg px-2 py-1 text-xs font-semibold text-white/75 hover:bg-white/10"
      >
        {bn ? 'বাদ দিন' : 'Exit'}
      </F>
    </div>
  );
}

export function SupportThemesCard() {
  const lang = useLang();
  const bn = lang === 'bn';
  const st = useSyncState();

  useEffect(() => {
    fetchSupportInfo();
    if (getSyncKey()) pullSync(true);
  }, []);

  const themesRef = useRef<HTMLDivElement | null>(null);
  useEffect(() => {
    let id = 0;
    const show = () => {
      if (!themesWanted) return;
      clearTimeout(id);
      // after the popup has closed and the page has been laid out
      id = window.setTimeout(() => {
        const el = themesRef.current;
        if (!el) return;
        themesWanted = false;
        window.scrollTo(0, Math.max(0, el.getBoundingClientRect().top + window.pageYOffset - window.innerHeight * 0.2));
        if (isTV()) setFocus('THEME:' + (JANALA_THEMES.find((th) => !th.free) ?? JANALA_THEMES[0]).id);
      }, 250);
    };
    show();
    themesListeners.add(show);
    return () => {
      clearTimeout(id);
      themesListeners.delete(show);
    };
  }, []);

  const info = st.supportInfo;
  const daysLeft = supporterDaysLeft();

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

      <div ref={themesRef} className="grid grid-cols-2 gap-2.5 sm:grid-cols-3">
        {JANALA_THEMES.map((th) => {
          const active = st.theme === th.id;
          const locked = !th.free && !st.supporter;
          const previewingThis = active && st.previewLeft > 0;
          return (
            <Button
              key={th.id}
              focusKey={'THEME:' + th.id}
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

      {info && (info.bkash || info.hasQr || info.hasBankQr) ? (
        <div className="space-y-2.5 border-t border-white/10 pt-3">
          <p className="text-xs font-extrabold uppercase tracking-wider text-pink-400">
            {info.hasBankQr
              ? bn ? 'ব্যাংক BanglaQR ও বিকাশ-এর মাধ্যমে সাপোর্ট' : 'Support via Bank BanglaQR or bKash'
              : bn ? 'বিকাশ-এর মাধ্যমে সাপোর্ট' : 'Support via bKash'}
          </p>
          <p className="text-xs leading-relaxed text-white/75">
            {bn ? (
              <span key="bn">
                জানালা <span className="font-bold text-emerald-300">১০০% ফ্রি ও বিজ্ঞাপনমুক্ত</span>। সার্ভার ও মেইনটেন্যান্স খরচ চালাতে আপনি যেকোনো পরিমাণ (
                <span className="font-bold text-pink-300">যেমন: ৳৫০ বা তার বেশি</span>) সাপোর্ট করতে পারেন ❤️ — ভেরিফাই হলেই আপনার সব ডিভাইসে{' '}
                <span className="font-bold text-amber-300">৫টি প্রিমিয়াম থিম</span> ও{' '}
                <span className="font-bold text-amber-300">✨ Supporter ব্যাজ</span> আনলক হয়ে যাবে।
              </span>
            ) : (
              <span key="en">
                Janala is <span className="font-bold text-emerald-300">100% free &amp; ad-free</span>. To help cover server &amp; maintenance costs, you can support with any amount (
                <span className="font-bold text-pink-300">e.g. ৳50 or more</span>) ❤️ — once verified,{' '}
                <span className="font-bold text-amber-300">5 premium themes</span> &amp; your{' '}
                <span className="font-bold text-amber-300">✨ Supporter badge</span> unlock automatically on all linked devices.
              </span>
            )}
          </p>
          <div className="flex flex-col gap-3">
            {info.hasBankQr || info.hasQr || info.bkash ? (
              <SupportQrCard
                hasBankQr={!!info.hasBankQr}
                hasBkashQr={!!info.hasQr}
                bkashNumber={info.bkash || ''}
                bn={bn}
                tv={isTV()}
              />
            ) : null}
          </div>
        </div>
      ) : null}

      {!st.supporter ? <SupportSubmitBox /> : null}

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

function SupportQrCard({
  hasBankQr,
  hasBkashQr,
  bkashNumber = '',
  bn,
  tv,
  compact = false,
}: {
  hasBankQr: boolean;
  hasBkashQr: boolean;
  bkashNumber?: string;
  bn: boolean;
  tv: boolean;
  compact?: boolean;
}) {
  const hasBkashTab = hasBkashQr || !!bkashNumber;
  const [tab, setTab] = useState<'bank' | 'bkash'>(hasBankQr ? 'bank' : 'bkash');
  const active: 'bank' | 'bkash' = tab === 'bank' && hasBankQr ? 'bank' : hasBkashTab ? 'bkash' : 'bank';
  const isBank = active === 'bank';
  const showQrImg = isBank ? hasBankQr : hasBkashQr;
  const qrSrc = isBank ? supportBankQrUrl() : supportQrUrl();
  const fileName = isBank ? 'Janala-Bank-BanglaQR.png' : 'Janala-bKash-QR.png';

  const saveQr = async () => {
    try {
      const r = await fetch(qrSrc);
      const blob = await r.blob();
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = fileName;
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(url), 4000);
      toast(bn ? 'QR সেভ হয়েছে — গ্যালারি থেকে স্ক্যান করুন ✓' : 'QR saved — scan from Gallery ✓', 'ok');
    } catch {
      openUrl(qrSrc);
    }
  };

  return (
    <div className="flex flex-col items-center gap-2.5 rounded-2xl border border-white/10 bg-white/[0.03] p-3">
      {hasBankQr && hasBkashTab ? (
        <div className="grid w-full grid-cols-2 gap-1.5 rounded-xl bg-white/[0.06] p-1 ring-1 ring-white/10">
          <F
            onPress={() => setTab('bank')} onFocused={() => setTab('bank')}
            className={`rounded-lg px-2.5 py-1.5 [&.is-focused]:text-white [&.is-focused]:ring-[3px] [&.is-focused]:ring-white text-xs font-bold transition ${isBank ? 'bg-emerald-500/20 text-emerald-300 ring-1 ring-emerald-400/40' : 'text-white/65 hover:text-white'}`}
          >
            🏦 {bn ? 'ব্যাংক BanglaQR' : 'Bank BanglaQR'}
          </F>
          <F
            onPress={() => setTab('bkash')} onFocused={() => setTab('bkash')}
            className={`rounded-lg px-2.5 py-1.5 [&.is-focused]:text-white [&.is-focused]:ring-[3px] [&.is-focused]:ring-white text-xs font-bold transition ${!isBank ? 'bg-pink-500/20 text-pink-300 ring-1 ring-pink-400/40' : 'text-white/65 hover:text-white'}`}
          >
            📱 {bn ? 'বিকাশ' : 'bKash'}
          </F>
        </div>
      ) : null}

      <span
        className={`inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-[11px] font-semibold ring-1 ${
          isBank
            ? 'bg-emerald-500/15 text-emerald-300 ring-emerald-400/30'
            : 'bg-pink-500/15 text-pink-300 ring-pink-400/30'
        }`}
      >
        {isBank
          ? bn ? '✨ ০ চার্জ · Bank BanglaQR' : '✨ Zero Fee · Bank BanglaQR'
          : bn ? '📱 bKash পার্সোনাল · Send Money' : '📱 bKash Personal · Send Money'}
      </span>

      {showQrImg ? (
        <>
          <div className="overflow-hidden rounded-2xl bg-white p-1.5 shadow-lg">
            <img
              src={qrSrc}
              alt={isBank ? 'Bank BanglaQR' : 'bKash QR'}
              className={`${tv ? 'h-48 w-48' : 'h-52 w-52'} rounded-xl object-contain`}
            />
          </div>

          <span className="text-center text-[11px] text-white/60">
            {isBank
              ? bn ? 'যেকোনো ব্যাংক অ্যাপ দিয়ে স্ক্যান করুন (বা QR সেভ → গ্যালারি)' : 'Scan with any Bank app (or Save QR → Gallery)'
              : bn ? 'ফোনের bKash অ্যাপ দিয়ে স্ক্যান করুন' : 'Scan with your phone bKash app'}
          </span>

          {!tv ? (
            <F
              onPress={() => void saveQr()}
              className="w-full rounded-xl bg-white/10 px-3 py-1.5 text-xs font-bold text-white ring-1 ring-white/15 transition hover:bg-white/15 active:scale-95"
            >
              ⬇ {bn ? 'QR সেভ করুন' : 'Save QR'}
            </F>
          ) : null}
        </>
      ) : null}

      {!isBank && bkashNumber ? (
        <div className="w-full pt-0.5">
          <BkashPayCard number={bkashNumber} bn={bn} compact={compact} />
        </div>
      ) : null}
    </div>
  );
}

function BkashLogoMark({ size = 44 }: { size?: number }) {
  return (
    <div
      style={{ width: size, height: size }}
      className="grid shrink-0 place-items-center rounded-xl bg-white shadow-[0_0_14px_rgba(226,19,110,0.4)]"
    >
      <svg viewBox="0 0 40 40" width={size * 0.78} height={size * 0.78} aria-hidden="true">
        <polygon points="8,8 22,19 17,23" fill="#E2136E" />
        <polygon points="22,19 33,13 26,26" fill="#D12053" />
        <polygon points="17,23 26,26 13,33" fill="#E2136E" />
        <polygon points="29,15 35,14 31,18" fill="#9E1540" />
      </svg>
    </div>
  );
}

function BkashPayCard({ number, bn, compact = false }: { number: string; bn: boolean; compact?: boolean }) {
  const [copied, setCopied] = useState(false);
  const digits = number.replace(/\D/g, '');
  const pretty = digits.length === 11 ? `${digits.slice(0, 5)}-${digits.slice(5)}` : number;

  const onCopy = () => {
    copyText(number, 'bKash', bn);
    setCopied(true);
    window.setTimeout(() => setCopied(false), 2000);
  };

  return (
    <div
      className={`flex items-center justify-between gap-3 rounded-2xl border border-[#E2136E]/65 bg-gradient-to-br from-[#E2136E]/25 to-ink-900 shadow-[0_4px_20px_rgba(226,19,110,0.2)] ${
        compact ? 'p-3' : 'p-4'
      }`}
    >
      <div className="flex min-w-0 items-center gap-3">
        <BkashLogoMark size={compact ? 40 : 46} />
        <div className="min-w-0">
          <div className="flex flex-wrap items-center gap-1.5">
            <span className="text-sm font-black text-[#FF4D94]">bKash</span>
            <span className="rounded-full bg-[#E2136E]/25 px-2 py-0.5 text-[10px] font-bold text-white/80">
              {bn ? 'সেন্ড মানি · পার্সোনাল' : 'Send Money · Personal'}
            </span>
          </div>
          <p className={`mt-0.5 truncate font-mono font-black tracking-wider text-white ${compact ? 'text-base' : 'text-lg'}`}>
            {pretty}
          </p>
        </div>
      </div>
      <F
        onPress={onCopy}
        className={`[&.is-focused]:ring-2 [&.is-focused]:ring-white shrink-0 rounded-xl px-3.5 py-2 text-xs font-extrabold text-white transition active:scale-95 ${
          copied ? 'bg-emerald-600' : 'bg-[#E2136E] hover:bg-[#c91060]'
        }`}
      >
        {copied ? (bn ? 'কপি হয়েছে ✓' : 'Copied ✓') : bn ? 'কপি' : 'Copy'}
      </F>
    </div>
  );
}

/** Subtle pulsing ❤️ Support pill for the top-right corner of Home (always available; opens Support modal on click). */
export function SupportCornerPill() {
  const bn = useLang() === 'bn';
  return (
    <F
      onPress={() => triggerSupportPopupPreview()}
      className="inline-flex h-9 shrink-0 animate-pulse items-center gap-1 whitespace-nowrap rounded-full border border-white/25 bg-gradient-to-r from-[#E2136E] to-red-600 px-3 text-xs font-extrabold text-white shadow-[0_0_16px_rgba(226,19,110,0.5)] transition hover:scale-105 hover:animate-none active:scale-95"
    >
      <span>❤️</span>
      <span>{bn ? 'সাপোর্ট' : 'Support'}</span>
    </F>
  );
}

/**
 * Sleek floating corner pill showing both ❤️ Support & 💬 Feedback across all browsing screens
 * (automatically hidden during Movie/Series playback, Live TV, fullscreen, and Smart TVs).
 */
export function FloatingSupportFeedbackDock({ hidden = false }: { hidden?: boolean }) {
  const bn = useLang() === 'bn';
  if (hidden) return null;
  return (
    <F
      onPress={() => triggerSupportPopupPreview()}
      aria-label={bn ? 'সাপোর্ট ও ফিডব্যাক' : 'Support & Feedback'}
      title={bn ? 'সাপোর্ট ও ফিডব্যাক' : 'Support & Feedback'}
      className="fixed bottom-[4.75rem] right-3 z-40 inline-flex items-center gap-2 rounded-full border border-pink-400/35 bg-[#12121a]/90 px-3.5 py-2 text-xs font-bold text-white shadow-[0_10px_30px_rgba(0,0,0,0.65)] backdrop-blur-xl transition hover:scale-[1.03] hover:border-pink-400/65 hover:bg-[#191624] active:scale-95 md:bottom-5 md:right-6"
    >
      <span className="inline-flex items-center gap-1 text-pink-300">
        <span>❤️</span>
        <span>{bn ? 'সাপোর্ট' : 'Support'}</span>
      </span>
      <span className="h-3 w-px bg-white/20" aria-hidden="true" />
      <span className="inline-flex items-center gap-1 text-sky-300">
        <span>💬</span>
        <span>{bn ? 'ফিডব্যাক' : 'Feedback'}</span>
      </span>
    </F>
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

/** Targeted one-time popup shown ONLY to the user whose feedback received a personal reply from the Janala Admin. */
export function FeedbackReplyModal({ hidden = false }: { hidden?: boolean }) {
  const st = useSyncState();
  const bn = useLang() === 'bn';
  const reply = st.feedbackReply;

  useEffect(() => {
    if (!reply || hidden) return;
    return guardBack(() => {
      dismissFeedbackReply(reply);
      return true;
    });
  }, [reply, hidden]);

  if (!reply || hidden) return null;
  const sender = (reply.userName || '').trim();

  return (
    <div
      className="fixed inset-0 z-[95] flex items-center justify-center bg-black/80 p-4 backdrop-blur-sm"
      onClick={() => dismissFeedbackReply(reply)}
    >
      <Zone
        trap
        focusKey="FB_REPLY_MODAL"
        className="jl-modal jl-modal-in flex max-h-[88vh] w-full max-w-md flex-col overflow-hidden rounded-2xl bg-ink-900 shadow-2xl ring-1 ring-amber-400/35"
      >
        <div className="jl-grad-ribbon shrink-0" onClick={(e) => e.stopPropagation()} />
        <div className="flex-1 overflow-y-auto" onClick={(e) => e.stopPropagation()}>
          <div className="jl-stagger space-y-4 p-5">
            <div className="flex items-start justify-between gap-2.5">
              <div className="flex items-center gap-3">
                <div
                  className="grid h-11 w-11 shrink-0 place-items-center rounded-2xl text-lg text-white shadow-lg"
                  style={{ background: 'linear-gradient(135deg,#e50914,#f59e0b)' }}
                >
                  💬
                </div>
                <div className="min-w-0">
                  <p className="text-[11px] font-extrabold uppercase tracking-[0.14em] text-amber-400">
                    {bn ? 'জানালা টিমের উত্তর' : 'Reply from Janala Team'}
                  </p>
                  <h3 className="text-base font-extrabold leading-snug text-white">
                    {sender
                      ? bn
                        ? `প্রিয় ${sender}, আপনার ফিডব্যাকের উত্তর এসেছে!`
                        : `Hi ${sender}, we replied to your feedback!`
                      : bn
                        ? 'আপনার ফিডব্যাকের উত্তর এসেছে!'
                        : 'We replied to your feedback!'}
                  </h3>
                </div>
              </div>
              <div className="flex shrink-0 items-center gap-1.5">
                <PopupLangToggle />
                <F
                  onPress={() => dismissFeedbackReply(reply)}
                  className="grid h-8 w-8 shrink-0 place-items-center rounded-full bg-white/10 text-white/70 hover:bg-white/20 hover:text-white [&.is-focused]:bg-white [&.is-focused]:text-black"
                >
                  <X className="h-4 w-4" />
                </F>
              </div>
            </div>

            {reply.originalMessage ? (
              <div className="rounded-2xl border border-white/10 border-l-2 border-l-amber-400/70 bg-white/[0.04] px-4 py-3">
                <p className="text-[10.5px] font-bold uppercase tracking-wider text-white/45">
                  {bn ? 'আপনার পাঠানো মেসেজ' : 'Your feedback'}
                </p>
                <p className="mt-1 whitespace-pre-wrap text-xs leading-relaxed text-white/75">
                  “{reply.originalMessage}”
                </p>
              </div>
            ) : null}

            <div className="rounded-2xl border border-amber-400/25 bg-gradient-to-br from-amber-500/10 via-white/[0.04] to-emerald-500/10 px-4 py-3.5">
              <p className="whitespace-pre-wrap text-sm leading-relaxed text-white">
                {reply.reply}
              </p>
              <p className="mt-2.5 text-right text-[11.5px] font-bold text-amber-300/90">
                — {bn ? 'জানালা টিম ❤️' : 'Janala Team ❤️'}
              </p>
            </div>

            <Button
              variant="primary"
              autoFocus
              className="w-full !rounded-xl !py-2.5 font-extrabold shadow-lg"
              onPress={() => dismissFeedbackReply(reply)}
            >
              {bn ? 'ধন্যবাদ, বুঝেছি ✓' : 'Got it, thanks ✓'}
            </Button>
          </div>
        </div>
      </Zone>
    </div>
  );
}

