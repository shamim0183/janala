import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/features/playback/data/external_players.dart';

void main() {
  const url = 'http://172.16.50.4/Movies/Some%20Film%20(2024)/film.mkv';

  test('VLC and mpv get the start time and title before the address', () {
    expect(playerArgs('vlc', url, startSec: 754, title: 'Some Film'), ['--start-time=754', '--meta-title=Some Film', url]);
    expect(playerArgs('mpv', url, startSec: 754, title: 'Some Film'), ['--start=754', '--force-media-title=Some Film', url]);
  });

  test('PotPlayer seeks with h:mm:ss, MPC with milliseconds', () {
    expect(playerArgs('potplayer', url, startSec: 3725), [url, '/seek=1:02:05']);
    expect(playerArgs('mpc-hc', url, startSec: 90), [url, '/start', '90000']);
    expect(playerArgs('mpc-be', url, startSec: 90), [url, '/start', '90000']);
  });

  test('the first few seconds and live TV start from the beginning', () {
    expect(playerArgs('vlc', url, startSec: 3), [url]);
    expect(playerArgs('potplayer', url), [url]);
  });

  test('unknown players and a picked program get only the address', () {
    expect(playerArgs('custom', url, startSec: 500, title: 'x'), [url]);
    expect(playerArgs('kmplayer', url, startSec: 500), [url]);
  });

  test('only web addresses and files on this computer are handed over', () {
    expect(safeToHandOver(url), isTrue);
    expect(safeToHandOver('https://live.example/stream.m3u8?token=a&b=c'), isTrue);
    expect(safeToHandOver(r'C:\Users\me\Videos\film.mkv'), isTrue);
    expect(safeToHandOver('/home/me/Videos/film.mkv'), isTrue);
    expect(safeToHandOver('--help'), isFalse);
    expect(safeToHandOver('-I dummy'), isFalse);
    expect(safeToHandOver('javascript:alert(1)'), isFalse);
    expect(safeToHandOver('smb://nas/film.mkv'), isFalse);
    expect(safeToHandOver(''), isFalse);
  });
}
