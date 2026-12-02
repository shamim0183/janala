/**
 * Janala Hub — double-click on any PC, then open the printed address on any
 * TV / phone / tablet browser in the same Wi-Fi. The Hub:
 *   • serves the app
 *   • fetches BDIX server listings for those browsers (they can't, because of CORS)
 *
 * Security: it only answers devices on your local network, only fetches http(s)
 * addresses that are allowed for BDIX servers, never loopback / cloud-metadata
 * addresses (checked AFTER DNS resolution, to stop DNS-rebinding tricks), and
 * caps request/response sizes and time.
 */
import { createServer, type IncomingMessage, type ServerResponse } from 'node:http';
import { lookup } from 'node:dns/promises';
import { readFile, stat } from 'node:fs/promises';
import { networkInterfaces } from 'node:os';
import { extname, join, normalize, resolve, sep } from 'node:path';
import { exec } from 'node:child_process';
import { isAllowedServerUrl, isForbiddenHost, isPrivateIPv4, netPolicy } from '../../../packages/core/src/net';

// development only: lets the Hub reach the local mock servers on 127.0.0.1
if (process.env.BDIX_DEV) netPolicy.allowLoopback = true;

const PORT = Number(process.env.PORT || 7777);
const WEB = resolve(process.env.BDIX_WEB_DIR || join(__dirname, 'web'));
const MAX_REQ = 64 * 1024;
const MAX_RES = 8 * 1024 * 1024;

const TYPES: Record<string, string> = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.json': 'application/json',
  '.webmanifest': 'application/manifest+json', '.woff2': 'font/woff2', '.woff': 'font/woff', '.png': 'image/png', '.ico': 'image/x-icon',
};

function lanAddresses(): string[] {
  return Object.values(networkInterfaces())
    .flat()
    .filter((i) => i && i.family === 'IPv4' && !i.internal)
    .map((i) => i!.address);
}

function isLocalClient(req: IncomingMessage) {
  const ip = (req.socket.remoteAddress || '').replace(/^::ffff:/, '');
  return ip === '127.0.0.1' || ip === '::1' || isPrivateIPv4(ip);
}

async function safeTarget(raw: string): Promise<URL> {
  if (!isAllowedServerUrl(raw)) throw new Error('URL not allowed');
  const u = new URL(raw);
  // resolve the name and re-check the real address (DNS rebinding protection)
  const { address } = await lookup(u.hostname);
  if (isForbiddenHost(address)) throw new Error('Address not allowed');
  return u;
}

function readBody(req: IncomingMessage): Promise<string> {
  return new Promise((ok, fail) => {
    let size = 0;
    const chunks: Buffer[] = [];
    req.on('data', (c: Buffer) => {
      size += c.length;
      if (size > MAX_REQ) {
        fail(new Error('Request too large'));
        req.destroy();
      } else chunks.push(c);
    });
    req.on('end', () => ok(Buffer.concat(chunks).toString('utf8')));
    req.on('error', fail);
  });
}

async function proxy(req: IncomingMessage, res: ServerResponse) {
  const body = JSON.parse(await readBody(req)) as { url: string; method?: string; headers?: Record<string, string>; body?: string; timeoutMs?: number };
  const method = ['GET', 'POST', 'HEAD'].includes(body.method ?? 'GET') ? body.method ?? 'GET' : 'GET';
  let target = await safeTarget(body.url);
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), Math.min(body.timeoutMs ?? 15000, 30000));
  try {
    // follow redirects manually so every hop is re-checked
    let r: Response | null = null;
    for (let hop = 0; hop < 5; hop++) {
      r = await fetch(target, {
        method,
        headers: Object.fromEntries(Object.entries(body.headers ?? {}).filter(([k]) => /^(accept|content-type|x-emby-[a-z-]+|authorization)$/i.test(k))),
        body: method === 'POST' ? body.body : undefined,
        redirect: 'manual',
        signal: ctrl.signal,
      });
      const loc = r.headers.get('location');
      if (r.status >= 300 && r.status < 400 && loc) {
        target = await safeTarget(new URL(loc, target).toString());
        continue;
      }
      break;
    }
    const reader = r!.body?.getReader();
    const parts: Uint8Array[] = [];
    let size = 0;
    if (reader && method !== 'HEAD')
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        size += value.length;
        if (size > MAX_RES) {
          ctrl.abort();
          break;
        }
        parts.push(value);
      }
    const headers: Record<string, string> = {};
    r!.headers.forEach((v, k) => (headers[k] = v));
    send(res, 200, JSON.stringify({ status: r!.status, url: target.toString(), headers, text: Buffer.concat(parts).toString('utf8') }), 'application/json');
  } finally {
    clearTimeout(timer);
  }
}

/**
 * Probe many servers at once (used by auto-discovery). Browsers allow only ~6 parallel
 * requests to the hub, so the hub does the fan-out itself and streams one JSON line per
 * result: {"i":3,"ok":true,"ms":42}
 */
async function probeMany(req: IncomingMessage, res: ServerResponse) {
  const body = JSON.parse(await readBody(req)) as { urls?: unknown; timeoutMs?: number };
  const urls = Array.isArray(body.urls) ? body.urls.filter((u): u is string => typeof u === 'string').slice(0, 2000) : [];
  const timeout = Math.min(Math.max(body.timeoutMs ?? 3000, 500), 8000);
  res.writeHead(200, { 'Content-Type': 'application/x-ndjson', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' });
  let next = 0;
  let closed = false;
  res.on('close', () => (closed = true));
  const one = async (i: number) => {
    const t0 = Date.now();
    const ctrl = new AbortController();
    const timer = setTimeout(() => ctrl.abort(), timeout);
    let ok = false;
    try {
      const target = await safeTarget(urls[i]);
      const r = await fetch(target, { method: 'GET', redirect: 'manual', signal: ctrl.signal });
      ok = (r.status >= 200 && r.status < 400) || r.status === 401;
      r.body?.cancel().catch(() => {});
    } catch {
      ok = false;
    } finally {
      clearTimeout(timer);
    }
    if (!closed) res.write(JSON.stringify({ i, ok, ms: Date.now() - t0 }) + '\n');
  };
  await Promise.all(
    Array.from({ length: Math.min(64, urls.length) }, async () => {
      while (next < urls.length && !closed) await one(next++);
    }),
  );
  res.end();
}

async function serveStatic(req: IncomingMessage, res: ServerResponse) {
  const urlPath = decodeURIComponent(new URL(req.url || '/', 'http://x').pathname);
  let file = normalize(join(WEB, urlPath));
  if (!file.startsWith(WEB + sep) && file !== WEB) return send(res, 403, 'Forbidden');
  try {
    if ((await stat(file)).isDirectory()) file = join(file, 'index.html');
  } catch {
    file = join(WEB, 'index.html');
  }
  let data = await readFile(file);
  if (file.endsWith('index.html')) data = Buffer.from(data.toString().replace('<head>', '<head><script>window.__BDIX_HUB__=true</script>'));
  res.writeHead(200, {
    'Content-Type': TYPES[extname(file)] ?? 'application/octet-stream',
    'Cache-Control': file.endsWith('.html') ? 'no-cache' : 'public, max-age=604800',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(data);
}

function send(res: ServerResponse, status: number, body: string, type = 'text/plain; charset=utf-8') {
  res.writeHead(status, { 'Content-Type': type, 'X-Content-Type-Options': 'nosniff' });
  res.end(body);
}

const server = createServer(async (req, res) => {
  if (!isLocalClient(req)) return send(res, 403, 'Janala Hub only serves your local network');
  try {
    if (req.method === 'POST' && req.url === '/proxy') return await proxy(req, res);
    if (req.method === 'POST' && req.url === '/probe') return await probeMany(req, res);
    if (req.method === 'GET' && req.url === '/hub-info') return send(res, 200, JSON.stringify({ hub: true, lan: lanAddresses(), port: PORT }), 'application/json');
    if (req.method === 'GET' || req.method === 'HEAD') return await serveStatic(req, res);
    send(res, 405, 'Method not allowed');
  } catch (e) {
    send(res, 502, e instanceof Error ? e.message : 'error');
  }
});

function openBrowser(url: string) {
  if (process.env.NO_OPEN) return;
  const cmd = process.platform === 'win32' ? `cmd /c start "" "${url}"` : process.platform === 'darwin' ? `open "${url}"` : `xdg-open "${url}"`;
  exec(cmd);
}

/** Windows closes the window instantly on a crash — keep it open so people can read why. */
function fatal(msg: string) {
  console.error(`\n  ✖ ${msg}\n`);
  if (process.platform === 'win32' && process.stdin.isTTY) {
    console.error('  Press Enter to close this window…');
    process.stdin.once('data', () => process.exit(1));
  } else process.exit(1);
}
process.on('uncaughtException', (e) => fatal('Janala Hub stopped: ' + (e instanceof Error ? e.message : String(e))));

server.on('error', async (e: NodeJS.ErrnoException) => {
  if (e.code === 'EADDRINUSE') {
    // Already running (e.g. double-clicked twice) → just open it
    try {
      const r = await fetch(`http://127.0.0.1:${PORT}/hub-info`);
      if (r.ok) {
        console.log(`\n  Janala is already running → opening http://localhost:${PORT}\n`);
        openBrowser(`http://localhost:${PORT}`);
        setTimeout(() => process.exit(0), 1500);
        return;
      }
    } catch {
      /* another program uses the port */
    }
    return fatal(`Port ${PORT} is used by another program. Close it, or start Janala with a different port (set PORT=7788).`);
  }
  fatal(e.message);
});

server.listen(PORT, '0.0.0.0', async () => {
  const urls = lanAddresses().map((ip) => `http://${ip}:${PORT}`);
  const line = '─'.repeat(52);
  console.log(`\n  ${line}\n   🎬  Janala Hub is running\n  ${line}`);
  console.log(`   This PC:            http://localhost:${PORT}`);
  for (const u of urls) console.log(`   TV / phone / tab:   ${u}`);
  console.log(`\n   Open the address above in any browser on the same Wi-Fi.`);
  console.log(`   Keep this window open while watching. Close it to stop.\n`);
  try {
    const QR = await import('qrcode');
    if (urls[0]) console.log(await QR.toString(urls[0], { type: 'terminal', small: true }));
  } catch {
    /* qr optional */
  }
  openBrowser(`http://localhost:${PORT}`);
});
