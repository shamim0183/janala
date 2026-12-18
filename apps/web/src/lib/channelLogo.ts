/**
 * Channel logos that are really one playlist's stamp (e.g. an "IPTV NETWORK" picture put on thousands of
 * channels) tell the viewer nothing. A logo picture used by many different channel names is treated as no
 * logo: another copy of the channel with its own logo is used, else the channel's name is shown.
 * Same rule as Janala Next (apps/flutter/lib/features/live_tv/domain/channel_logo.dart).
 */
export const GENERIC_LOGO_NAMES = 6;

const cache = new WeakMap<object, Set<string>>();

/** logo addresses used by GENERIC_LOGO_NAMES or more different channel names (cached per list) */
export function genericLogos(all: readonly { name: string; logo?: string }[]): Set<string> {
  const hit = cache.get(all);
  if (hit) return hit;
  const names = new Map<string, Set<string>>();
  for (const c of all) {
    if (!c.logo) continue;
    const n = c.name.toLowerCase().replace(/[^a-z0-9\u0980-\u09ff]/g, '');
    let s = names.get(c.logo);
    if (!s) names.set(c.logo, (s = new Set()));
    s.add(n);
  }
  const out = new Set<string>();
  for (const [logo, s] of names) if (s.size >= GENERIC_LOGO_NAMES) out.add(logo);
  cache.set(all, out);
  return out;
}

/** the channel's own logo, or undefined when it has none / only a playlist stamp */
export function realLogo(c: { logo?: string }, generic: Set<string>): string | undefined {
  return c.logo && !generic.has(c.logo) ? c.logo : undefined;
}
