import { describe, expect, it } from 'vitest';
import { genericLogos, realLogo } from '../../../apps/web/src/lib/channelLogo';

const stamp = 'http://iptv.example/iptv-network.png';
const all = [
  ...['Star Movies HD', 'Hindi Movies 3', 'Asianet Cinema', 'B4U Bhojpuri', 'All Time Movies', 'Action Hollywood'].map((name) => ({ name, logo: stamp })),
  { name: 'Somoy TV', logo: 'http://logos/somoy.png' },
];

describe('playlist logo stamps', () => {
  it('a picture on 6+ different channels is a stamp, a channel’s own logo is kept', () => {
    const g = genericLogos(all);
    expect([...g]).toEqual([stamp]);
    expect(realLogo(all[0], g)).toBeUndefined();
    expect(realLogo(all[6], g)).toBe('http://logos/somoy.png');
  });
  it('one channel’s copies sharing a logo is not a stamp', () => {
    expect(genericLogos(Array.from({ length: 8 }, () => ({ name: 'Somoy TV', logo: 'http://logos/somoy.png' }))).size).toBe(0);
  });
});
