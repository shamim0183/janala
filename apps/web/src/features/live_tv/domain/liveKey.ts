import type { Channel } from '@janala/core';
import { abroadTag } from './liveCats';

/**
 * Canonical dedupe key:
 * "18.Independent TV", "Independent TV", "Independent" → "independent"
 * "Jamuna TV HD", "JAMUNA TV" → "jamuna"
 * Keeps interior numbers ("Star Sports 1" vs "Star Sports 2") and Bangla letters intact.
 */
const keys = new WeakMap<Channel, string>(); // thousands of channels, asked for again and again
export const liveKey = (c: Channel) => {
  let k = keys.get(c);
  if (!k) keys.set(c, (k = nameKey(c) + abroadTag(c)));
  return k;
};
const nameKey = (c: Channel) => {
  const cleaned = c.name
    .toLowerCase()
    .replace(/^\s*\d+[\s.\-_:)\]]+/, '') // strip leading playlist numbering like "18." or "01 -"
    .replace(/\([^)]*\)/g, ' ') // strip "(720p)", "(Backup)", etc.
    .replace(/\[[^\]]*\]/g, ' ') // strip "[BD]", "[HD]", etc.
    .replace(/\b(hd|fhd|uhd|sd|4k|720p|1080p|live|bd|backup|server|tv)\b/g, ' ')
    .replace(/[^a-z0-9\u0980-\u09ff]/g, '');
  return cleaned || c.name.toLowerCase().replace(/[^a-z0-9\u0980-\u09ff]/g, '') || `${c.serverId}|${c.id}`;
};
