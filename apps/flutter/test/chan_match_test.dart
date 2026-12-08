import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/core/chan_match.dart';

void main() {
  final ch = ['Duronto TV (720p)', 'Nickelodeon HD', 'Cartoon Network', 'Somoy TV', 'Jamuna TV', 'Star Jalsha', 'Zee Bangla', 'Maasranga TV', 'Boishakhi TV', 'Channel i'];
  String first(String q) => searchByName<String>(ch, (c) => c, [q]).firstOrNull ?? '';
  test('typed, misspelled and Bangla names find the channel', () {
    expect(first('duranto'), 'Duronto TV (720p)');
    expect(first('দুরন্ত টিভি'), 'Duronto TV (720p)');
    expect(first('nikelodian'), 'Nickelodeon HD');
    expect(first('somoi tivi'), 'Somoy TV');
    expect(first('সময় টিভি'), 'Somoy TV');
    expect(first('jomuna'), 'Jamuna TV');
    expect(first('star jolsha'), 'Star Jalsha');
    expect(first('মাছরাঙা'), 'Maasranga TV');
    expect(first('বৈশাখী'), 'Boishakhi TV');
    expect(first('channel i'), 'Channel i');
    expect(first('xyz abc'), '');
  });
}
