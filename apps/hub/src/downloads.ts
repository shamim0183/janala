import { execFile, spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { createReadStream, createWriteStream, existsSync, mkdirSync, readFileSync, renameSync, rmSync, statSync, writeFileSync } from 'node:fs';
import type { IncomingMessage, ServerResponse } from 'node:http';
import { homedir } from 'node:os';
import { dirname, extname, join } from 'node:path';

export type HubDownloadStatus = 'queued' | 'downloading' | 'paused' | 'completed' | 'failed';

export interface HubDownloadItem {
  id: string;
  titleKey: string;
  title: string;
  subtitle: string;
  poster?: string;
  url: string;
  filePath: string;
  status: HubDownloadStatus;
  receivedBytes: number;
  totalBytes: number;
  speedBps: number;
  error?: string;
  createdAt: number;
}

interface DownloadConfig {
  dir?: string;
}

const MIME_BY_EXT: Record<string, string> = {
  '.mp4': 'video/mp4',
  '.m4v': 'video/mp4',
  '.mkv': 'video/x-matroska',
  '.webm': 'video/webm',
  '.avi': 'video/x-msvideo',
  '.mov': 'video/quicktime',
};

function safeName(title: string): string {
  const cleaned = title
    .trim()
    .replace(/[<>:"/\\|?*\x00-\x1f]/g, '')
    .replace(/\s+/g, ' ');
  return cleaned.length > 64 ? cleaned.slice(0, 64).trim() : cleaned;
}

function extFromUrl(url: string): string {
  try {
    const p = new URL(url).pathname.toLowerCase();
    for (const ext of ['.mkv', '.mp4', '.webm', '.avi', '.mov', '.m4v']) {
      if (p.endsWith(ext)) return ext;
    }
  } catch {
    /* ignore */
  }
  return '.mp4';
}

function idFor(url: string): string {
  return createHash('sha1').update(url).digest('hex').slice(0, 10);
}

function json(res: ServerResponse, status: number, data: unknown) {
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(JSON.stringify(data));
}

function readJsonBody(req: IncomingMessage): Promise<Record<string, unknown>> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    let size = 0;
    req.on('data', (c: Buffer) => {
      size += c.length;
      if (size > 256 * 1024) {
        reject(new Error('Body too large'));
        req.destroy();
      } else {
        chunks.push(c);
      }
    });
    req.on('end', () => {
      try {
        const raw = Buffer.concat(chunks).toString('utf8').trim();
        resolve(raw ? (JSON.parse(raw) as Record<string, unknown>) : {});
      } catch (e) {
        reject(e);
      }
    });
    req.on('error', reject);
  });
}

function pickFolderNative(initialDir: string): Promise<string | null> {
  return new Promise((resolve) => {
    if (process.platform === 'win32') {
      const safeInit = initialDir.replace(/'/g, "''");
      const script =
        `Add-Type -AssemblyName System.Windows.Forms; ` +
        `$d = New-Object System.Windows.Forms.FolderBrowserDialog; ` +
        `$d.Description = 'Select Janala Downloads Folder'; ` +
        `$d.ShowNewFolderButton = $true; ` +
        (safeInit ? `$d.SelectedPath = '${safeInit}'; ` : '') +
        `if ($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { Write-Output $d.SelectedPath }`;
      execFile('powershell', ['-NoProfile', '-STA', '-Command', script], { windowsHide: true }, (_err, stdout) => {
        const out = (stdout || '').trim();
        resolve(out || null);
      });
      return;
    }
    if (process.platform === 'darwin') {
      execFile('osascript', ['-e', 'POSIX path of (choose folder with prompt "Select Janala Downloads Folder")'], (_err, stdout) => {
        resolve((stdout || '').trim() || null);
      });
      return;
    }
    execFile('zenity', ['--file-selection', '--directory', '--title=Select Janala Downloads Folder'], (_err, stdout) => {
      resolve((stdout || '').trim() || null);
    });
  });
}

function openFolderNative(targetPath: string, selectFile: boolean) {
  if (process.platform === 'win32') {
    const winPath = targetPath.replace(/\//g, '\\');
    const args = selectFile && existsSync(winPath) ? [`/select,${winPath}`] : [winPath];
    const c = spawn('explorer.exe', args, { detached: true, stdio: 'ignore' });
    c.unref();
    return;
  }
  if (process.platform === 'darwin') {
    const args = selectFile && existsSync(targetPath) ? ['-R', targetPath] : [targetPath];
    const c = spawn('open', args, { detached: true, stdio: 'ignore' });
    c.unref();
    return;
  }
  const dir = selectFile && existsSync(targetPath) ? dirname(targetPath) : targetPath;
  const c = spawn('xdg-open', [dir], { detached: true, stdio: 'ignore' });
  c.unref();
}

export function createHubDownloads(libDir: string, safeTarget: (url: string) => Promise<string>) {
  const metaFile = join(libDir, 'downloads-meta.json');
  const cfgFile = join(libDir, 'downloads-config.json');
  const defaultDir = join(homedir(), 'Downloads', 'Janala');

  let items: HubDownloadItem[] = [];
  let config: DownloadConfig = {};
  const activeAborts = new Map<string, AbortController>();
  const pausedIds = new Set<string>();
  const cancelledIds = new Set<string>();

  const loadState = () => {
    try {
      if (existsSync(cfgFile)) {
        config = JSON.parse(readFileSync(cfgFile, 'utf8')) as DownloadConfig;
      }
    } catch {
      config = {};
    }
    try {
      if (existsSync(metaFile)) {
        const parsed = JSON.parse(readFileSync(metaFile, 'utf8')) as HubDownloadItem[];
        items = parsed.map((x) =>
          x.status === 'downloading' || x.status === 'queued'
            ? { ...x, status: 'paused', speedBps: 0 }
            : x,
        );
      }
    } catch {
      items = [];
    }
  };

  const saveMeta = () => {
    try {
      mkdirSync(libDir, { recursive: true });
      const tmp = metaFile + '.tmp';
      writeFileSync(tmp, JSON.stringify(items, null, 2));
      renameSync(tmp, metaFile);
    } catch {
      /* ignore */
    }
  };

  const saveCfg = () => {
    try {
      mkdirSync(libDir, { recursive: true });
      const tmp = cfgFile + '.tmp';
      writeFileSync(tmp, JSON.stringify(config, null, 2));
      renameSync(tmp, cfgFile);
    } catch {
      /* ignore */
    }
  };

  const getDir = (): string => {
    const dir = (config.dir && config.dir.trim()) || defaultDir;
    mkdirSync(dir, { recursive: true });
    return dir;
  };

  const setDir = (dirPath: string | null): string | null => {
    const trimmed = (dirPath || '').trim();
    if (!trimmed || trimmed === defaultDir) {
      delete config.dir;
      saveCfg();
      return null;
    }
    try {
      mkdirSync(trimmed, { recursive: true });
      const probe = join(trimmed, '.janala_write_test');
      writeFileSync(probe, 'ok');
      rmSync(probe, { force: true });
      config.dir = trimmed;
      saveCfg();
      return null;
    } catch (e) {
      return e instanceof Error ? e.message : 'Cannot write to folder';
    }
  };

  const upsert = (item: HubDownloadItem, persist = false) => {
    const idx = items.findIndex((x) => x.id === item.id);
    if (idx >= 0) items[idx] = item;
    else items.unshift(item);
    if (persist) saveMeta();
  };

  const runDownload = async (id: string) => {
    const cur = items.find((x) => x.id === id);
    if (!cur) return;
    pausedIds.delete(id);
    cancelledIds.delete(id);

    const ac = new AbortController();
    activeAborts.set(id, ac);

    try {
      mkdirSync(dirname(cur.filePath), { recursive: true });
      const existing = existsSync(cur.filePath) ? statSync(cur.filePath).size : 0;
      const target = await safeTarget(cur.url);

      const headers: Record<string, string> = { 'User-Agent': 'Janala/Hub' };
      if (existing > 0) headers.Range = `bytes=${existing}-`;

      const r = await fetch(target, { headers, signal: ac.signal, redirect: 'follow' });
      if (r.status !== 200 && r.status !== 206) {
        upsert({ ...cur, status: 'failed', speedBps: 0, error: `HTTP ${r.status}` }, true);
        return;
      }

      const resuming = r.status === 206 && existing > 0;
      const contentLen = Number(r.headers.get('content-length') || 0);
      const total = contentLen > 0 ? (resuming ? existing + contentLen : contentLen) : cur.totalBytes;

      let received = resuming ? existing : 0;
      let lastBytes = received;
      let lastTick = Date.now();

      upsert({ ...cur, status: 'downloading', receivedBytes: received, totalBytes: total, speedBps: 0, error: undefined }, true);

      const out = createWriteStream(cur.filePath, { flags: resuming ? 'a' : 'w' });
      const reader = r.body?.getReader();
      if (!reader) throw new Error('Empty stream');

      try {
        while (true) {
          const { done, value } = await reader.read();
          if (done) break;
          if (cancelledIds.has(id) || pausedIds.has(id)) {
            await reader.cancel().catch(() => {});
            break;
          }
          if (value) {
            if (!out.write(Buffer.from(value))) {
              await new Promise<void>((resolve) => out.once('drain', resolve));
            }
            received += value.byteLength;
            const now = Date.now();
            if (now - lastTick >= 400) {
              const bps = Math.round(((received - lastBytes) / (now - lastTick)) * 1000);
              lastBytes = received;
              lastTick = now;
              const latest = items.find((x) => x.id === id);
              if (latest) {
                upsert({ ...latest, status: 'downloading', receivedBytes: received, totalBytes: total, speedBps: bps }, false);
              }
            }
          }
        }
      } finally {
        await new Promise<void>((resolve) => out.end(resolve));
      }

      const latest = items.find((x) => x.id === id);
      if (!latest || cancelledIds.has(id)) return;
      if (pausedIds.has(id)) {
        upsert({ ...latest, status: 'paused', receivedBytes: received, totalBytes: total, speedBps: 0 }, true);
        return;
      }
      upsert(
        {
          ...latest,
          status: 'completed',
          receivedBytes: received,
          totalBytes: total > 0 ? total : received,
          speedBps: 0,
        },
        true,
      );
    } catch (e) {
      const latest = items.find((x) => x.id === id);
      if (!latest || cancelledIds.has(id)) return;
      if (pausedIds.has(id) || (e as Error)?.name === 'AbortError') {
        upsert({ ...latest, status: 'paused', speedBps: 0 }, true);
        return;
      }
      upsert(
        {
          ...latest,
          status: 'failed',
          speedBps: 0,
          error: e instanceof Error ? e.message : 'Download failed',
        },
        true,
      );
    } finally {
      activeAborts.delete(id);
    }
  };

  loadState();

  return async function handleDownloadsApi(req: IncomingMessage, res: ServerResponse, subPath: string) {
    const clean = subPath.split('?')[0];

    if (req.method === 'GET' && clean === '/list') {
      return json(res, 200, { dir: getDir(), defaultDir, items });
    }

    if (req.method === 'POST' && clean === '/start') {
      const body = await readJsonBody(req);
      const url = String(body.url || '').trim();
      const title = String(body.title || 'Video').trim();
      const subtitle = String(body.subtitle || '').trim();
      const titleKey = String(body.titleKey || '').trim();
      const poster = typeof body.poster === 'string' ? body.poster : undefined;
      if (!url) return json(res, 400, { error: 'Missing url' });

      const id = idFor(url);
      const existing = items.find((x) => x.id === id);
      if (existing && (existing.status === 'downloading' || existing.status === 'queued' || existing.status === 'completed')) {
        return json(res, 200, { item: existing });
      }

      const dir = getDir();
      const label = subtitle ? `${title} - ${subtitle}` : title;
      const safe = safeName(label);
      const filePath = existing?.filePath ?? join(dir, `${safe ? `${safe} [${id}]` : id}${extFromUrl(url)}`);

      const next: HubDownloadItem = existing
        ? { ...existing, status: 'queued', error: undefined }
        : {
            id,
            titleKey,
            title,
            subtitle,
            poster,
            url,
            filePath,
            status: 'queued',
            receivedBytes: 0,
            totalBytes: 0,
            speedBps: 0,
            createdAt: Date.now(),
          };
      upsert(next, true);
      void runDownload(id);
      return json(res, 200, { item: next });
    }

    if (req.method === 'POST' && clean === '/pause') {
      const body = await readJsonBody(req);
      const id = String(body.id || '');
      pausedIds.add(id);
      activeAborts.get(id)?.abort();
      const cur = items.find((x) => x.id === id);
      if (cur) upsert({ ...cur, status: 'paused', speedBps: 0 }, true);
      return json(res, 200, { ok: true });
    }

    if (req.method === 'POST' && clean === '/resume') {
      const body = await readJsonBody(req);
      const id = String(body.id || '');
      const cur = items.find((x) => x.id === id);
      if (!cur) return json(res, 404, { error: 'Not found' });
      if (cur.status !== 'downloading' && cur.status !== 'completed') {
        upsert({ ...cur, status: 'queued', error: undefined }, true);
        void runDownload(id);
      }
      return json(res, 200, { ok: true });
    }

    if (req.method === 'DELETE' && clean.startsWith('/item/')) {
      const id = decodeURIComponent(clean.slice(6));
      cancelledIds.add(id);
      activeAborts.get(id)?.abort();
      const cur = items.find((x) => x.id === id);
      items = items.filter((x) => x.id !== id);
      saveMeta();
      if (cur && existsSync(cur.filePath)) {
        try {
          rmSync(cur.filePath, { force: true });
        } catch {
          /* ignore */
        }
      }
      return json(res, 200, { ok: true });
    }

    if (req.method === 'POST' && clean === '/pick-dir') {
      const picked = await pickFolderNative(getDir());
      if (!picked) return json(res, 200, { cancelled: true, dir: getDir() });
      const err = setDir(picked);
      if (err) return json(res, 400, { error: err, dir: getDir() });
      return json(res, 200, { dir: getDir() });
    }

    if (req.method === 'POST' && clean === '/set-dir') {
      const body = await readJsonBody(req);
      const dir = typeof body.dir === 'string' ? body.dir : null;
      const err = setDir(dir);
      if (err) return json(res, 400, { error: err, dir: getDir() });
      return json(res, 200, { dir: getDir() });
    }

    if (req.method === 'POST' && clean === '/open-dir') {
      const body = await readJsonBody(req);
      const id = typeof body.id === 'string' ? body.id : '';
      const cur = id ? items.find((x) => x.id === id) : undefined;
      if (cur && existsSync(cur.filePath)) {
        openFolderNative(cur.filePath, true);
      } else {
        openFolderNative(getDir(), false);
      }
      return json(res, 200, { ok: true });
    }

    if ((req.method === 'GET' || req.method === 'HEAD') && clean.startsWith('/stream/')) {
      const id = decodeURIComponent(clean.slice(8));
      const cur = items.find((x) => x.id === id);
      if (!cur || !existsSync(cur.filePath)) {
        return json(res, 404, { error: 'File not found' });
      }
      const st = statSync(cur.filePath);
      const mime = MIME_BY_EXT[extname(cur.filePath).toLowerCase()] || 'video/mp4';
      const range = req.headers.range;
      if (range) {
        const m = /bytes=(\d*)-(\d*)/.exec(range);
        const start = m && m[1] ? Number(m[1]) : 0;
        const end = m && m[2] ? Math.min(Number(m[2]), st.size - 1) : st.size - 1;
        res.writeHead(206, {
          'Content-Type': mime,
          'Content-Range': `bytes ${start}-${end}/${st.size}`,
          'Accept-Ranges': 'bytes',
          'Content-Length': String(end - start + 1),
        });
        if (req.method === 'HEAD') return res.end();
        createReadStream(cur.filePath, { start, end }).pipe(res);
        return;
      }
      res.writeHead(200, {
        'Content-Type': mime,
        'Accept-Ranges': 'bytes',
        'Content-Length': String(st.size),
      });
      if (req.method === 'HEAD') return res.end();
      createReadStream(cur.filePath).pipe(res);
      return;
    }

    return json(res, 404, { error: 'Unknown downloads endpoint' });
  };
}
