import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/features/playback/domain/sub_fix.dart';

// "♪" etc. as a UTF-8 file read as Windows-1252 (the five empty places keep their own code)
const _hi = '€\u0081‚ƒ„…†‡ˆ‰Š‹Œ\u008DŽ\u008F\u0090‘’“”•–—˜™š›œ\u009DžŸ';
String moj(String s) => String.fromCharCodes(utf8.encode(s).map((b) => b >= 0x80 && b <= 0x9F ? _hi.codeUnitAt(b - 0x80) : b));

void main() {
  const good = '♪There is meaning in every step I made♪\ndon’t “quote” café';
  test('broken letters are repaired (#127)', () {
    expect(moj(good).contains('â™ª'), isTrue);
    expect(repairSubText(moj(good)), good);
    expect(repairSubText(moj(moj(good))), good);
  });
  test('good text is never changed', () {
    const mix = 'আমি বাংলা 中文 العربية ¿Qué? ¡Hola! ÂBC';
    expect(repairSubText(mix), mix);
    expect(decodeSubBytes(utf8.encode(good)), good);
  });
  test('encodings', () {
    expect(decodeSubBytes([0x63, 0x61, 0x66, 0xE9]), 'café'); // Windows-1252
    expect(decodeSubBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(moj(good))]), good); // BOM + broken
  });
}
