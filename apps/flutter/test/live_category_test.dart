import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/types.dart';
import 'package:janala_next/features/live_tv/domain/isp_channel_probe.dart';
import 'package:janala_next/features/live_tv/domain/live_cats.dart';

Channel _c(String category, String name, [String id = '']) => Channel(id: id.isEmpty ? name : id, serverId: 's', name: name, category: category, url: name);

void main() {
  test('Live TV categories (same cases as Normal Janala: label, name, playlist id, categories)', () {
    for (final (category, name, id, cats) in [
      // Bangladesh
      ('Bangla', 'Channel i HD', '', 'Bangladesh'),
      ('General', 'BTV (1080p)', 'BTV.bd@SD', 'Bangladesh'),
      ('Bangladeshi', 'Boishakhi TV', '', 'Bangladesh'),
      ('Bangla', 'RTV (720p)', '', 'Bangladesh'),
      ('Entertainment', 'NTV HD', '', 'Bangladesh'),
      ('Bangla', 'ATN Bangla UK', '', 'Bangladesh'),
      ('Undefined', 'Some New Channel (720p)', 'SomeNew.bd', 'Bangladesh'),
      ('Sports', 'T Sports HD', '', 'Bangladesh, Sports'),
      ('Bangla', 'Duronto TV', '', 'Bangladesh, Kids'),
      // Bangla news
      ('News', 'Somoy TV (1080p)', '', 'Bangladesh, Bangla News'),
      ('Bangla', 'Jamuna TV', '', 'Bangladesh, Bangla News'),
      ('Bangla', 'ABP Ananda', '', 'India Bangla, Bangla News'),
      ('', 'Republic Bangla', '', 'India Bangla, Bangla News'),
      // India Bangla
      ('Bangla', 'Star Jalsha HD', '', 'India Bangla'),
      ('Bangla', 'Zee Bangla (1080p)', 'ZeeBangla.in', 'India Bangla'),
      ('Hindi', 'Colors Bangla HD', '', 'India Bangla'),
      ('Bangla', 'Jalsha Movies', '', 'India Bangla, Movies'),
      ('Kolkata', 'Some Channel', '', 'India Bangla'),
      // names as in the public playlists
      ('News', 'Tara TV (720p)', 'TaraTV.in@SD', 'India Bangla, Bangla News'),
      ('Undefined', 'R Plus (576p)', 'RPlus.in@SD', 'India Bangla, Bangla News'),
      ('Animation;Kids', 'ZB Cartoon (1080p)', 'ZBCartoon.in', 'India Bangla, Kids'),
      ('Culture', 'Channel S (United Kingdom) (1080p)', 'ChannelS.uk', 'Bangladesh'),
      ('Entertainment', 'Friends TV', '', 'Entertainment'),
      ('Business', 'ET Now', 'ETNow.in', 'News'),
      // a well-known name counts more than a wrong label
      ('Movies', 'Travelxp HD', '', 'Documentary'),
      ('Hindi', 'Travelxp 4K', '', 'Documentary'),
      ('Hindi', 'Travelxp Bangla', '', 'India Bangla, Documentary'),
      ('Hindi Movies', 'Star Plus HD', '', 'Hindi / India'),
      ('Entertainment', 'Star Sports 1 Hindi', '', 'Sports'),
      ('Movies', 'Discovery Bangla', '', 'India Bangla, Documentary'),
      ('News', 'Nick Jr', '', 'Kids'),
      ('Kids', 'Zee Cinema', '', 'Movies'),
      // religious is not Islamic by itself; Indian channels go to Hindi / India
      ('Religious', 'Aastha HD (1080p)', 'Aastha.in@HD', 'Religious'),
      ('Religious', 'ZB Bhakti', 'ZBBhakti.in', 'India Bangla, Religious'),
      ('Religious', 'Madani Channel Bangla (720p)', 'MadaniChannelBangla.bd', 'Bangladesh, Islamic'),
      ('Religious', 'Peace TV Urdu', '', 'Islamic'),
      ('Entertainment', 'Zee Marathi HD (1080p)', 'ZeeMarathi.in@HD', 'Hindi / India'),
      ('Entertainment', 'Show Channel', '', 'Entertainment'),
      // same short names abroad
      ('Bangla', 'RTV (Austria) (1080p)', '', 'Other'),
      ('Bangla', 'NTV (Turkiye)', '', 'Other'),
      ('Bangla', 'RTV Noord (1080p)', '', 'Other'),
      ('News', 'NTV (1080p)', 'NTV.tr@SD', 'News'),
      ('News', 'News 24 (1080p)', 'News24.in', 'News'),
      // the name decides where the label says little
      ('Undefined', 'Star Sports 1 HD', '', 'Sports'),
      ('Hindi', 'Sony Max HD', '', 'Movies'),
      ('English', 'Cartoon Network', '', 'Kids'),
      ('English', 'Discovery Kids', '', 'Kids'),
      ('', 'National Geographic', '', 'Documentary'),
      ('', 'Star Plus HD', '', 'Hindi / India'),
      ('General', 'Saudi Quran', '', 'Islamic'),
      ('', '9XM', '', 'Music'),
      ('', 'BBC World News', '', 'News'),
      ('Movies', 'Cartoon Classics', '', 'Movies'),
      ('', 'Something', '', 'Other'),
    ]) {
      expect(liveInfo(_c(category, name, id)).cats.join(', '), cats, reason: '$category / $name / $id');
    }
  });
  test('the copy that says the most speaks for all copies', () {
    expect(liveInfoOfCopies([_c('', 'Xyz'), _c('Movies', 'Xyz HD')]).cats, ['Movies']);
    expect(liveInfoOfCopies([_c('Kids', 'Xyz'), _c('Bangla', 'Xyz HD')]).cats.first, 'Bangladesh');
  });
  test('hidden categories: old "Bangla" covers both, a channel goes when all its categories are hidden', () {
    expect(currentHidden(['Bangla', 'Kids']), {'Bangladesh', 'India Bangla', 'Kids'});
    expect(isLiveHidden(['Bangladesh', 'Sports'], {'Bangladesh'}), false);
    expect(isLiveHidden(['Bangladesh', 'Sports'], {'Bangladesh', 'Sports'}), true);
  });
  test('order: Bangladesh, India Bangla, the rest; inside each 4K, Full HD, HD, SD', () {
    final l = liveOrder([_c('English', 'Sony 4K'), _c('News', 'BBC (1080p)'), _c('Bangla', 'Star Jalsha 4K'), _c('Bangla', 'ATN Bangla (480p)'), _c('News', 'Somoy TV (1080p)'), _c('Bangla', 'Channel i HD'), _c('Bangla', 'BTV 4K')]);
    expect(l.map((x) => x.name), ['BTV 4K', 'Somoy TV (1080p)', 'Channel i HD', 'ATN Bangla (480p)', 'Star Jalsha 4K', 'Sony 4K', 'BBC (1080p)']);
  });
  test('channel quality from the name', () {
    expect(channelQuality('Boishakhi TV (1080p)'), 3);
    expect(channelQuality('T Sports FHD'), 3);
    expect(channelQuality('Star Jalsha HD'), 2);
    expect(channelQuality('Somoy TV'), 2);
    expect(channelQuality('ATN Bangla (480p)'), 1);
    expect(channelQuality('Sony 4K'), 4);
  });

  test('NTV of Turkiye is its own channel, not a copy of the Bangla NTV', () {
    expect(abroadTag(_c('Bangla', 'NTV (Turkiye)')), '~turkiye');
    expect(abroadTag(_c('News', 'NTV (1080p)', 'NTV.tr@SD')), '~tr');
    expect(abroadTag(_c('Bangla', 'NTV HD')), '');
    expect(abroadTag(_c('Sports', 'Star Sports 1 HD')), '');
  });
}
