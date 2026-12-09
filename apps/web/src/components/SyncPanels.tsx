import { useEffect, useMemo, useState } from 'react';
import { Button } from './ui';
import { encodeQrMatrix } from '../lib/qr';
import { openUrl } from '../lib/native';
import { settings } from '../lib/settings';
import { useLang } from '../lib/i18n';
import { toast } from '../lib/store';
import {
  ensureSyncRoom,
  fetchSupportInfo,
  formatPairCode,
  getSyncKey,
  JANALA_THEMES,
  pairWithInput,
  pushSyncNow,
  qrPayloadFor,
  redeemSupporterCode,
  setAppTheme,
  supportQrUrl,
  unlinkSync,
  useSyncState,
} from '../lib/sync';

function QrSvg({ data, size = 168 }: { data: string; size?: number }) {
  const matrix = useMemo(() => {
    try {
      return encodeQrMatrix(data);
    } catch {
      return null;
    }
  }, [data]);
  if (!matrix) return null;
  const n = matrix.length;
  const pad = 2;
  const vb = n + pad * 2;
  return (
    <svg
      viewBox={`0 0 ${vb} ${vb}`}
      width={size}
      height={size}
      className="shrink-0 rounded-2xl bg-white p-1.5 shadow-lg"
      aria-label="Janala Pairing QR Code"
    >
      <rect width={vb} height={vb} fill="#ffffff" />
      {matrix.map((row, r) =>
        row.map((dark, c) => (dark ? <rect key={`${r}-${c}`} x={c + pad} y={r + pad} width={1.04} height={1.04} fill="#07070a" /> : null)),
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

export function LinkDevicesCard() {
  const lang = useLang();
  const bn = lang === 'bn';
  const st = useSyncState();
  const [roomKey, setRoomKey] = useState<string>(() => getSyncKey());
  const [showCode, setShowCode] = useState(false);
  const [showInput, setShowInput] = useState(false);
  const [inputVal, setInputVal] = useState('');
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (st.paired && !roomKey) setRoomKey(getSyncKey());
    if (!st.paired) setRoomKey('');
  }, [st.paired, roomKey]);

  const onShowQr = async () => {
    const k = await ensureSyncRoom();
    setRoomKey(k);
  };

  const onPair = async () => {
    if (!inputVal.trim()) return;
    setBusy(true);
    const ok = await pairWithInput(inputVal);
    setBusy(false);
    if (ok) {
      setRoomKey(getSyncKey());
      setInputVal('');
      setShowInput(false);
      toast(bn ? 'ডিভাইস লিংক হয়েছে! Continue Watching ও Watchlist সিংক সম্পন্ন ✓' : 'Devices linked! Continue Watching & Watchlist synced ✓');
    } else {
      toast(bn ? 'কোড সঠিক নয় বা ইন্টারনেট নেই' : 'Invalid pair code or offline', 'err');
    }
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
          ? 'কোনো অ্যাকাউন্ট বা লগইন ছাড়াই! ফোনের ক্যামেরা দিয়ে QR স্ক্যান করে PC, Android ফোন/ট্যাবলেট আর টিভিতে Continue Watching, ঠিক যেখানে থেমেছিলেন আর Watchlist অটো সিংক রাখুন।'
          : 'No account or login needed. Scan the QR code with your phone camera (or enter Pair Code) to auto-sync Continue Watching, exact playback position & Watchlist across PC, Android & Smart TVs.'}
      </p>

      <div className="flex flex-col gap-5 sm:flex-row sm:items-center">
        {roomKey ? (
          <div className="flex flex-col items-center gap-2">
            <QrSvg data={qrPayloadFor(roomKey)} size={168} />
            <span className="text-xs text-white/55">{bn ? 'ফোনের ক্যামেরা দিয়ে QR স্ক্যান করুন' : 'Scan with your phone camera'}</span>
          </div>
        ) : null}

        <div className="flex-1 space-y-3">
          <div className="flex flex-wrap gap-2">
            {!roomKey ? (
              <Button variant="primary" onPress={onShowQr}>
                {bn ? 'QR কোড দেখুন' : 'Show QR Code'}
              </Button>
            ) : (
              <Button variant="glass" onPress={onSyncNow}>
                {st.syncing ? (bn ? 'সিংক হচ্ছে…' : 'Syncing…') : bn ? 'এখন সিংক করুন' : 'Sync now'}
              </Button>
            )}
            <Button variant="glass" onPress={() => setShowInput((v) => !v)}>
              {bn ? 'পেয়ার কোড দিন' : 'Enter Pair Code'}
            </Button>
            {roomKey ? (
              <Button variant="glass" onPress={() => setShowCode((v) => !v)}>
                {showCode ? (bn ? 'কোড লুকান' : 'Hide Code') : bn ? 'ব্যাকআপ / পেয়ার কোড' : 'Backup / Pair Code'}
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
                <p className="text-xs text-white/50">{bn ? 'প্রাইভেট পেয়ার / ব্যাকআপ কোড:' : 'Private Pair / Backup Code:'}</p>
                <p className="mt-0.5 break-all font-mono text-sm font-bold tracking-wider text-white">{formatPairCode(roomKey)}</p>
              </div>
              <Button variant="glass" className="text-xs" onPress={() => copyText(formatPairCode(roomKey), bn ? 'পেয়ার কোড' : 'Pair code', bn)}>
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
                placeholder="JNL-XXXX-XXXX-…"
                className="min-w-0 flex-1 rounded-xl bg-ink-800 px-3 py-2 font-mono text-sm text-white ring-1 ring-white/15 focus:outline-none focus:ring-2 focus:ring-white"
              />
              <Button variant="primary" onPress={onPair}>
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

  useEffect(() => {
    fetchSupportInfo();
  }, []);

  const info = st.supportInfo;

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
        <div className="flex items-center gap-2">
          <h3 className="text-sm font-semibold uppercase tracking-widest text-amber-400">
            {bn ? 'জানালা সাপোর্ট ও থিম ❤️' : 'Support Janala & Themes ❤️'}
          </h3>
          {st.supporter ? (
            <span className="inline-flex items-center gap-1 rounded-full bg-amber-400/15 px-2.5 py-0.5 text-xs font-bold text-amber-300 ring-1 ring-amber-400/35">
              ✨ {bn ? 'সাপোর্টার' : 'Supporter'}
            </span>
          ) : null}
        </div>
        <span className="text-xs text-white/50">
          {st.supporter ? (bn ? 'সব ৬টি থিম আনলকড' : 'All 6 themes unlocked') : bn ? '১টি ফ্রি · ৫টি সাপোর্টার' : '1 Free · 5 Supporter'}
        </span>
      </div>

      <p className="text-sm text-white/65">
        {bn
          ? info?.noteBn || 'সব মুভি, লাইভ টিভি ও ক্রস-ডিভাইস সিংক ১০০% ফ্রি। স্বেচ্ছায় সাপোর্ট করলে সার্ভার খরচ চালানো সহজ হয়, আর আপনার সব পেয়ার্ড ডিভাইসে Supporter ব্যাজ ও ৫টি এক্সট্রা থিম আনলক হয়।'
          : info?.noteEn || 'All movies, Live TV & Cross-Device Sync are 100% free forever. Voluntary support helps cover server costs and unlocks the Supporter badge + 5 extra themes across all linked devices.'}
      </p>

      <div className="grid grid-cols-2 gap-2.5 sm:grid-cols-3">
        {JANALA_THEMES.map((th) => {
          const active = st.theme === th.id;
          const locked = !th.free && !st.supporter;
          return (
            <Button
              key={th.id}
              variant="glass"
              className={`flex flex-col items-start gap-1.5 rounded-xl p-3 text-left ${active ? 'ring-2 ring-white' : ''}`}
              onPress={() => {
                if (locked) {
                  toast(bn ? 'এক্সট্রা থিম আনলক করতে নিচে Supporter কোড দিন ❤️' : 'Redeem a Supporter code below to unlock extra themes ❤️');
                  return;
                }
                setAppTheme(th.id);
                toast(bn ? `থিম চালু হয়েছে: ${th.bn}` : `Theme applied: ${th.en}`);
              }}
            >
              <div className="flex w-full items-center justify-between gap-2">
                <div className="flex items-center gap-1.5">
                  <span className="inline-block h-4 w-4 rounded-full ring-1 ring-white/40" style={{ backgroundColor: th.accent }} />
                  <span className="inline-block h-4 w-4 rounded-full ring-1 ring-white/25" style={{ backgroundColor: th.bg }} />
                </div>
                <span className="text-xs font-bold text-amber-300">{active ? '✓' : locked ? '🔒' : bn ? 'ফ্রি' : 'Free'}</span>
              </div>
              <span className="text-xs font-bold text-white">{bn ? th.bn : th.en}</span>
            </Button>
          );
        })}
      </div>

      {info && (info.bkash || info.nagad || info.bmac || info.hasQr) ? (
        <div className="space-y-2 border-t border-white/10 pt-3">
          <p className="text-xs font-bold uppercase tracking-wider text-white/50">{bn ? 'যেভাবে সাপোর্ট করবেন' : 'How to support'}</p>
          {info.hasQr ? (
            <div className="flex flex-col items-center gap-2 rounded-xl bg-white/5 p-3">
              <img src={supportQrUrl()} alt="bKash / Nagad QR" className="h-40 w-40 rounded-xl bg-white object-contain p-2" />
              <p className="text-xs text-white/65">{bn ? 'bKash / Nagad অ্যাপ দিয়ে QR স্ক্যান করুন' : 'Scan QR with bKash / Nagad app'}</p>
            </div>
          ) : null}
          <div className="grid gap-2 sm:grid-cols-2">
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
              <div className="flex items-center justify-between gap-2 rounded-xl bg-white/5 px-3 py-2.5 sm:col-span-2">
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
          {info.telegram ? (
            <Button variant="glass" className="text-xs text-sky-300" onPress={() => openUrl(info.telegram)}>
              {bn ? 'Telegram-এ শেষ ৪ ডিজিট / TrxID পাঠিয়ে Supporter কোড নিন →' : 'Send last 4 digits / TrxID on Telegram to get your Supporter code →'}
            </Button>
          ) : null}
        </div>
      ) : null}

      <div className="space-y-2 border-t border-white/10 pt-3">
        <p className="text-xs font-bold uppercase tracking-wider text-white/50">{bn ? 'Supporter কোড আনলক করুন' : 'Redeem Supporter Code'}</p>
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
          {busy ? '…' : bn ? 'সাপোর্টার আনলক করুন' : 'Unlock Supporter Perks'}
        </Button>
      </div>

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
