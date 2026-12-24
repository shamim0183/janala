/** the channels the full-screen player offers: ⏮ ⏭ and the list at the side (#173) */
export interface LiveList {
  /** urls: its copies, for app 0.41 on, played when this page doesn't answer in time (Android slows down a page nobody sees) */
  channels: { key: string; name: string; urls?: string[]; logo?: string }[];
  /** the lists to choose from, as positions in [channels]; ⏮ ⏭ follow the chosen one */
  tabs: { label: string; at: number[]; /** Favourites: the hearts in the list change it (app 0.43) */ fav?: true }[];
  cur: string;
}

/**
 * Android saves what the player was opened with (twice, two bytes a letter) when the page behind it stops, and closes the
 * app when that is over 1 MB. Android apps up to 0.37 keep the channel list in there, so they get a list that fits:
 * everything, else without logos, else the channels nearest to the playing one in each tab.
 */
export const LIVE_MAX_CHARS = 80_000;

export function trimLive(l: LiveList, max = LIVE_MAX_CHARS): LiveList {
  if (l.channels.some((c) => c.urls)) l = { ...l, channels: l.channels.map(({ urls: _, ...c }) => c) }; // those apps don't know it
  if (JSON.stringify(l).length <= max) return l;
  const bare = { ...l, channels: l.channels.map(({ key, name }) => ({ key, name })) };
  if (JSON.stringify(bare).length <= max) return bare;

  const keep = new Set<number>();
  const cur = bare.channels.findIndex((c) => c.key === l.cur);
  let room = max - 2000; // labels and brackets
  const add = (i: number) => {
    if (keep.has(i)) return true;
    const cost = JSON.stringify(bare.channels[i]).length + 1 + 7 * l.tabs.length; // + its position in each tab
    if (cost > room) return false;
    room -= cost;
    keep.add(i);
    return true;
  };
  if (cur >= 0) add(cur);
  l.tabs.forEach((t, n) => {
    // each tab leaves some room for the ones after it
    const stop = n === l.tabs.length - 1 ? 0 : room * 0.4;
    const from = Math.max(0, t.at.indexOf(cur));
    for (let d = 0; d <= t.at.length && room > stop; d++) {
      const near = [from + d, from - d].filter((p) => p >= 0 && p < t.at.length);
      if (!near.every((p) => add(t.at[p]))) break;
    }
  });
  const order = [...keep].sort((a, b) => a - b);
  const now = new Map(order.map((old, i) => [old, i]));
  return {
    ...bare,
    channels: order.map((i) => bare.channels[i]),
    tabs: l.tabs.map((t) => ({ ...t, at: t.at.filter((i) => keep.has(i)).map((i) => now.get(i)!) })),
  };
}
