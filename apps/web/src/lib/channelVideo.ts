import type { Ctx } from '@janala/core';

const lines = (text: string) => text.split(/\r?\n/).map((l) => l.trim()).filter((l) => l && !l.startsWith('#'));

/**
 * Is there video behind this playlist? Its newest piece is asked for (only the header, nothing is downloaded). Some channels
 * keep a playlist up while the video itself is off or shut to this internet: they look fine and only load.
 * Only a clear "no" counts, asked twice (some servers refuse every HEAD); no answer says nothing.
 */
export async function videoAnswers(http: Ctx['http'], url: string, text: string, deep = 0): Promise<boolean> {
  if (!text.trimStart().startsWith('#EXTM3U')) return true; // the stream itself
  const l = lines(text);
  const master = text.includes('#EXT-X-STREAM-INF');
  const next = master ? l[0] : l[l.length - 1];
  if (!next) return true;
  try {
    const to = new URL(next, url).toString();
    const headers = { 'User-Agent': 'VLC/3.0.18' };
    const r = await http({ url: to, method: master ? 'GET' : 'HEAD', timeoutMs: 4000, headers, maxBytes: 524288 });
    if (r.status >= 400) return !master && (await http({ url: to, method: 'GET', timeoutMs: 4000, headers: { ...headers, Range: 'bytes=0-1' }, maxBytes: 2 })).status < 400;
    return !master || deep > 1 ? true : await videoAnswers(http, r.url || to, r.text || '', deep + 1);
  } catch {
    return true;
  }
}
