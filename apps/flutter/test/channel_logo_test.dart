import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/features/live_tv/domain/channel_logo.dart';

Channel ch(String name, String? logo, {String id = ''}) => Channel(id: id.isEmpty ? name : id, serverId: 's', name: name, url: 'http://x/$name', logo: logo);

void main() {
  const stamp = 'http://iptv.example/iptv-network.png';
  final all = [
    for (final n in ['Star Movies HD', 'Hindi Movies 3', 'Asianet Cinema', 'B4U Bhojpuri', 'All Time Movies', 'Action Hollywood']) ch(n, stamp),
    ch('Star Movies HD', 'http://logos/star-movies.png', id: 'sm2'),
    ch('Somoy TV', 'http://logos/somoy.png'),
  ];

  test('a picture on 6+ different channels is a playlist stamp', () {
    expect(genericLogos(all), {stamp});
    expect(realLogo(all.last, genericLogos(all)), 'http://logos/somoy.png');
    expect(realLogo(all.first, genericLogos(all)), isNull);
  });

  test('a stamped channel takes the own logo of another copy, keeping its own address', () {
    final g = genericLogos(all);
    final picked = all.first;
    final best = withBestLogo(picked, [picked, all[6]], g);
    expect(best.logo, 'http://logos/star-movies.png');
    expect(best.url, picked.url);
    expect(best.id, picked.id);
  });

  test('no own logo anywhere: the stamp is dropped so the name shows', () {
    final g = genericLogos(all);
    expect(withBestLogo(all[1], [all[1]], g).logo, isNull);
  });

  test('a logo shared by a few copies of one channel is not a stamp', () {
    final few = [for (var i = 0; i < 8; i++) ch('Somoy TV', 'http://logos/somoy.png', id: 'c$i')];
    expect(genericLogos(few), isEmpty);
  });

  test('tile names drop numbering and quality tags', () {
    expect(tileName('18.Independent TV'), 'Independent TV');
    expect(tileName('T Sports (1080p)'), 'T Sports');
    expect(tileName('Star Movies HD'), 'Star Movies');
  });
}
