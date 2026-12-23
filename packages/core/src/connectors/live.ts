/**
 * Live TV:
 *  - `livetv`: Flussonic "LiveTV" panel (10.99.99.99, REDFORCE 172.20.5.50) → GET /api/channels
 *       [{ id, name, logo, category, url: "http://host:8282/ID/index.m3u8?session=..." }]
 *  - `m3u`   : any IPTV playlist (#EXTM3U)
 */
import { getJson, getText, type Ctx } from '../http';
import { origin, resolve as resolveUrl } from '../net';
import type { Channel, ServerEntry } from '../types';
import type { Connector } from './base';

interface PanelChannel {
  id?: string;
  name?: string;
  title?: string;
  logo?: string;
  category?: string;
  group?: string;
  url?: string;
  stream?: string;
}

async function panelChannels(ctx: Ctx, server: ServerEntry): Promise<Channel[]> {
  const data = await getJson<PanelChannel[] | { channels?: PanelChannel[]; data?: PanelChannel[] }>(ctx, resolveUrl(origin(server.url), 'api/channels'));
  const arr = Array.isArray(data) ? data : data.channels ?? data.data ?? [];
  return arr
    .filter((c) => (c.url || c.stream) && (c.name || c.title))
    .slice(0, 2000)
    .map((c) => ({
      id: String(c.id ?? c.name),
      serverId: server.id,
      name: String(c.name ?? c.title).trim(),
      logo: c.logo ? resolveUrl(server.url, c.logo) : undefined,
      category: c.category ?? c.group,
      url: resolveUrl(server.url, String(c.url ?? c.stream)),
    }));
}

/** is this what a .m3u8 address should send: a list with some video in it (or the stream itself)? Panels also answer
 *  "200 OK" with an empty list or an error text for channels that are off. */
export function isPlaylist(text: string): boolean {
  const s = text.replace(/^\uFEFF/, '').trimStart();
  if (s.startsWith('G')) return true; // MPEG-TS itself
  return s.startsWith('#EXTM3U') && (/#EXT(INF|-X-STREAM-INF|-X-PART|-X-MAP)/.test(s) || s.length > 3000);
}

const SECRET_PARAM = /^(sess|session|sessionid|sid|token|auth|key|hash|sig|sign|signature|exp|expire|expires|wmsauthsign|hdnts|st|e|ts|nonce)=/i;
/** the address without its session code: the code changes with every new list, the channel doesn't */
export function stableUrl(url: string): string {
  const q = url.indexOf('?');
  if (q < 0) return url;
  const parts = url.slice(q + 1).split('&');
  const keep = parts.filter((p) => !SECRET_PARAM.test(p));
  if (keep.length === parts.length) return url;
  return url.slice(0, q) + (keep.length ? '?' + keep.join('&') : '');
}

// The panel sends its WHOLE channel list each time. Background checks share one answer for a moment: asking once per
// checked channel kept the page's one thread busy and took the bandwidth of the channel being watched.
const panelUrls = new Map<string, { at: number; urls: Promise<Map<string, string>> }>();

export const livetv: Connector = {
  kind: 'livetv',
  async *scan() {
    /* live servers have no VOD catalog */
  },
  resolve: async () => ({ files: [] }),
  channels: panelChannels,
  async freshChannelUrl(ctx, server, channel, maxAgeMs = 0) {
    const hit = maxAgeMs > 0 ? panelUrls.get(server.url) : undefined;
    if (hit && Date.now() - hit.at < maxAgeMs) return (await hit.urls).get(channel.id) ?? channel.url;
    // session tokens expire within minutes → always ask the panel again before playing
    const urls = panelChannels(ctx, server).then((l) => new Map(l.reverse().map((c) => [c.id, c.url] as [string, string])));
    panelUrls.set(server.url, { at: Date.now(), urls });
    // no list (line or panel down): don't share that, the next check asks again
    const forget = () => void (panelUrls.get(server.url)?.urls === urls && panelUrls.delete(server.url));
    urls.then((u) => u.size || forget(), forget);
    return (await urls).get(channel.id) ?? channel.url;
  },
};

export function parseM3U(text: string, base: string, serverId: string): Channel[] {
  const lines = text.split(/\r?\n/);
  const out: Channel[] = [];
  let pending: Partial<Channel> | null = null;
  for (const raw of lines) {
    const line = raw.trim();
    if (!line) continue;
    if (line.startsWith('#EXTINF')) {
      const name = line.slice(line.lastIndexOf(',') + 1).trim();
      const logo = line.match(/tvg-logo="([^"]*)"/)?.[1];
      const group = line.match(/group-title="([^"]*)"/)?.[1];
      const id = line.match(/tvg-id="([^"]*)"/)?.[1];
      pending = { name, logo: logo || undefined, category: group || undefined, id: id || name };
    } else if (!line.startsWith('#') && pending) {
      try {
        const url = new URL(line, base).toString();
        out.push({ id: String(pending.id), serverId, name: pending.name || url, logo: pending.logo, category: pending.category, url });
      } catch {
        /* skip bad line */
      }
      pending = null;
    }
    if (out.length >= 5000) break;
  }
  return out;
}

export const m3u: Connector = {
  kind: 'm3u',
  async *scan() {},
  resolve: async () => ({ files: [] }),
  async channels(ctx, server) {
    const res = await getText(ctx, server.url);
    return parseM3U(res.text, res.url || server.url, server.id);
  },
};
