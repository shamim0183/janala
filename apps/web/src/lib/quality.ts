/**
 * Every version of the video being played (the same title on other servers / in other qualities),
 * best first, with a short label for the player's "Quality" menu: "1080p · HEVC · 2.1 GB · ftp.example".
 */
import { parseName, type MediaFile } from '@janala/core';

const RANK: Record<string, number> = { '2160p': 5, '1080p': 4, '720p': 3, '576p': 2, '480p': 1, '360p': 0 };

export function qualityOf(f: MediaFile): string | undefined {
  return f.quality ?? parseName(f.name || decodeURIComponent(f.url.split('/').pop() ?? '')).quality;
}

const size = (b?: number) => (!b ? '' : b >= 1e9 ? `${(b / 1e9).toFixed(1)} GB` : `${Math.max(1, Math.round(b / 1e6))} MB`);
const host = (u: string) => {
  try {
    return new URL(u).hostname.replace(/^www\./, '');
  } catch {
    return '';
  }
};

export interface Version {
  file: MediaFile;
  quality?: string;
  label: string;
}

/** the playing file plus its alternatives, best quality first (unknown quality last), no duplicates */
export function versions(file: MediaFile, alternatives: MediaFile[]): Version[] {
  const seen = new Set<string>();
  const all = [file, ...alternatives].filter((f) => f && !seen.has(f.url) && seen.add(f.url));
  return all
    .map((f) => {
      const q = qualityOf(f);
      const name = f.name || '';
      const extra = [/hevc|x265|h\.?265/i.test(name) ? 'HEVC' : '', /\bhdr\b/i.test(name) ? 'HDR' : '', f.format === 'hls' ? 'Live' : ''].filter(Boolean);
      return { file: f, quality: q, label: [q ?? 'Auto', ...extra, size(f.size), host(f.url)].filter(Boolean).join(' · ') };
    })
    .sort((a, b) => (RANK[b.quality ?? ''] ?? -1) - (RANK[a.quality ?? ''] ?? -1) || (b.file.size ?? 0) - (a.file.size ?? 0));
}
