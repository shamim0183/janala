/**
 * The screen people see when a page breaks, instead of a blank one. It also notes the problem (lib/problems.ts).
 * "lost" = the page's own code file could not be fetched (lib/pageFile.ts): no internet, or Janala is closed on the PC.
 * এই স্ক্রিনের লেখা: render()-এর title আর text।
 */
import { Component, type ErrorInfo, type ReactNode } from 'react';
import { originAnswers, type PageLost } from '../lib/pageFile';
import { platform } from '../lib/platform';
import { problem } from '../lib/problems';
import { deviceModel } from '../lib/usage';

type Props = { children: ReactNode };
type State = { error: Error | null; still?: boolean };

function deviceInfo(): string {
  const model = deviceModel();
  const ua = typeof navigator !== 'undefined' ? navigator.userAgent : '';
  const cm = /Chrome\/(\d+)/.exec(ua);
  const fm = /Firefox\/(\d+)/.exec(ua);
  const sm = /Version\/([\d.]+).*Safari/.exec(ua);
  const eng = cm ? `Chrome ${cm[1]}` : fm ? `Firefox ${fm[1]}` : sm ? `Safari ${sm[1]}` : '';
  const ver = import.meta.env.VITE_APP_VERSION || '';
  const parts = [model || 'Unknown Device'];
  if (eng && !parts[0].includes(eng)) parts.push(eng);
  if (ver) parts.push(`v${ver}`);
  return parts.join(' • ');
}

export class ErrorBoundary extends Component<Props, State> {
  state: State = { error: null };

  static getDerivedStateFromError(error: Error): State {
    return { error };
  }

  componentDidCatch(error: Error, info: ErrorInfo) {
    // Offline / closed PC hub window (PageLost): already shown gracefully, not an app crash
    if (!(error as PageLost)?.lost) problem('crash', `${error?.name ?? 'Error'}: ${error?.message ?? error}`, error?.stack);
    console.error('[Janala] runtime error:', error, info?.componentStack);
  }

  private reload = async () => {
    // nobody answers: a reload would leave only the browser's own error page
    if ((this.state.error as PageLost | null)?.lost) {
      this.setState({ still: false });
      if (!(await originAnswers())) return this.setState({ still: true });
    }
    try {
      window.location.reload();
    } catch {
      this.setState({ error: null });
    }
  };

  private goHome = () => {
    try {
      window.location.hash = '#/';
    } catch {
      /* ignore */
    }
    this.setState({ error: null });
  };

  render() {
    const { error } = this.state;
    if (!error) return this.props.children;
    const msg = (error?.message || String(error || 'Unknown error')).slice(0, 200);
    const dev = deviceInfo();
    const lost = !!(error as PageLost).lost;
    const pc = platform() === 'hub';
    const title = !lost ? 'দুঃখিত, এই ডিভাইসে সমস্যা হয়েছে' : pc ? 'জানালা বন্ধ হয়ে গেছে' : 'ইন্টারনেট পাওয়া যাচ্ছে না';
    const text = !lost
      ? 'অপ্রত্যাশিত একটি ত্রুটির কারণে পেজটি লোড হতে পারেনি। নিচের বাটনে চাপ দিয়ে আবার চেষ্টা করুন, অথবা স্ক্রিনশট নিয়ে আমাদের গ্রুপে পাঠান।'
      : pc
        ? 'পিসিতে জানালার কালো window-টা বন্ধ আছে, তাই পেজটি খোলা যাচ্ছে না। জানালা আবার চালু করুন, তারপর নিচের বাটনে চাপ দিন। দেখার সময় কালো window-টা খোলা রাখুন।'
        : 'তাই পেজটি খোলা যাচ্ছে না। ইন্টারনেট দেখে নিচের বাটনে চাপ দিন।';

    return (
      <div
        className="fixed inset-0 z-[9999] flex items-center justify-center p-6"
        style={{ background: '#07070a', color: '#ffffff' }}
      >
        <div
          className="w-full max-w-md rounded-3xl p-6 text-center"
          style={{
            background: '#111118',
            border: '1px solid rgba(255,255,255,0.12)',
            boxShadow: '0 20px 60px rgba(0,0,0,0.65)',
            animation: 'jlErrIn 0.45s cubic-bezier(0.2, 0.85, 0.3, 1) both',
          }}
        >
          <div className="relative mx-auto mb-5 flex h-16 w-16 items-center justify-center">
            <span
              className="absolute inset-0 rounded-full"
              style={{
                border: '2px solid rgba(229,9,20,0.55)',
                animation: 'jlErrPulse 1.8s ease-out infinite',
              }}
            />
            <div
              className="flex h-14 w-14 items-center justify-center rounded-full"
              style={{ background: 'rgba(229,9,20,0.16)', border: '1px solid rgba(229,9,20,0.45)' }}
            >
              <svg viewBox="0 0 24 24" width="28" height="28" fill="none" stroke="#ff4d57" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
                <path d="M12 9v4" />
                <path d="M12 17h.01" />
                <path d="M10.29 3.86L1.82 18a2 2 0 001.71 3h16.94a2 2 0 001.71-3L13.71 3.86a2 2 0 00-3.42 0z" />
              </svg>
            </div>
          </div>

          <h1 className="text-xl font-bold leading-snug text-white">{title}</h1>
          <p className="mt-2 text-sm leading-relaxed" style={{ color: '#c4c4d0' }}>
            {text}
          </p>
          {this.state.still && (
            <p className="mt-2 text-sm font-semibold" style={{ color: '#fca5a5' }}>
              {pc ? 'জানালা এখনো চালু হয়নি।' : 'এখনো ইন্টারনেট নেই।'}
            </p>
          )}

          <div
            className="mt-4 rounded-xl px-3.5 py-2.5 text-left text-xs"
            style={{ background: 'rgba(255,255,255,0.05)', border: '1px solid rgba(255,255,255,0.08)', color: '#a1a1b5' }}
          >
            <div style={{ color: '#e4e4e7', fontWeight: 600 }}>ডিভাইস মডেল: {dev}</div>
            <div className="mt-1 break-words" style={{ color: '#fca5a5' }}>
              সমস্যা: {msg}
            </div>
          </div>

          <div className="mt-5 flex items-center justify-center gap-3">
            <button
              type="button"
              autoFocus
              onClick={this.reload}
              className="rounded-xl px-5 py-2.5 text-sm font-bold text-white outline-none"
              style={{ background: '#e50914', boxShadow: '0 0 0 2px rgba(255,255,255,0.22)' }}
            >
              আবার চেষ্টা করুন
            </button>
            <button
              type="button"
              onClick={this.goHome}
              className="rounded-xl px-4 py-2.5 text-sm font-semibold text-white outline-none"
              style={{ background: 'rgba(255,255,255,0.1)', border: '1px solid rgba(255,255,255,0.15)' }}
            >
              হোমে যান
            </button>
          </div>
        </div>
      </div>
    );
  }
}
