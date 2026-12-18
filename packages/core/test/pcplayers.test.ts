// PC players (apps/hub/src/players.ts): the arguments each player gets, and which addresses may be handed over.
// Same expectations as Janala Next's test/external_players_test.dart.
import { describe, expect, it } from 'vitest';
import { playerArgs, safeToHandOver } from '../../../apps/hub/src/players';

const url = 'http://172.16.50.4/Movies/Some%20Film%20(2024)/film.mkv';

describe('PC player arguments', () => {
  it('VLC and mpv get the start time and title before the address', () => {
    expect(playerArgs('vlc', url, 754, 'Some Film')).toEqual(['--start-time=754', '--meta-title=Some Film', url]);
    expect(playerArgs('mpv', url, 754, 'Some Film')).toEqual(['--start=754', '--force-media-title=Some Film', url]);
  });
  it('PotPlayer seeks with h:mm:ss, MPC with milliseconds', () => {
    expect(playerArgs('potplayer', url, 3725)).toEqual([url, '/seek=1:02:05']);
    expect(playerArgs('mpc-hc', url, 90)).toEqual([url, '/start', '90000']);
  });
  it('the first seconds and live TV start from the beginning; a picked program gets only the address', () => {
    expect(playerArgs('vlc', url, 3)).toEqual([url]);
    expect(playerArgs('custom', url, 500, 'x')).toEqual([url]);
  });
  it('only web addresses and files on this computer are handed over', () => {
    expect(safeToHandOver(url)).toBe(true);
    expect(safeToHandOver('https://live.example/s.m3u8?a=1&b=2')).toBe(true);
    expect(safeToHandOver('C:\\Users\\me\\Videos\\film.mkv')).toBe(true);
    expect(safeToHandOver('/home/me/film.mkv')).toBe(true);
    expect(safeToHandOver('--extraintf=http')).toBe(false);
    expect(safeToHandOver('javascript:alert(1)')).toBe(false);
    expect(safeToHandOver('smb://nas/film.mkv')).toBe(false);
    expect(safeToHandOver('')).toBe(false);
  });
});
