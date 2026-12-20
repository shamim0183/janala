import 'package:flutter_test/flutter_test.dart';
import 'package:janala_next/features/playback/domain/chapters.dart';

void main() {
  test('intro names (same cases as Normal Janala)', () {
    for (final n in ['Intro', 'Opening Credits', 'OP', 'Previously On', 'প্রারম্ভ']) {
      expect(isIntroName(n), isTrue, reason: n);
    }
    for (final n in ['Chapter 1', 'Topic', 'Introduction to war', null]) {
      expect(isIntroName(n), isFalse, reason: '$n');
    }
  });

  test('intro window', () {
    const s = Duration(seconds: 1);
    final w = introWindow(const [Chapter(Duration.zero, 'Recap'), Chapter(Duration(seconds: 90), 'Intro'), Chapter(Duration(seconds: 600), 'Part A')], s * 1200);
    expect(w, (Duration.zero, const Duration(seconds: 90)));
    expect(introWindow(const [Chapter(Duration.zero, 'A'), Chapter(Duration(seconds: 700), 'Intro')], s * 900), isNull);
    expect(introWindow(const [Chapter(Duration.zero, 'Ch 1'), Chapter(Duration(seconds: 60), 'Ch 2')], s * 900), isNull);
  });

  test('current chapter', () {
    const c = [Chapter(Duration.zero, 'a'), Chapter(Duration(seconds: 60), 'b'), Chapter(Duration(seconds: 120), 'c')];
    expect(currentChapter(c, const Duration(seconds: 70)), 1);
    expect(currentChapter(const [], Duration.zero), -1);
  });

  test('Netflix-style kinds, recap + intro, credits', () {
    expect(chapterKind('Previously On'), ChapterKind.recap);
    expect(chapterKind('Opening Credits'), ChapterKind.intro);
    expect(chapterKind('End Credits'), ChapterKind.credits);
    expect(chapterKind('ED'), ChapterKind.credits);
    expect(chapterKind('Edward'), ChapterKind.none);
    const s = Duration(seconds: 1);
    final w = skipWindows(const [Chapter(Duration.zero, 'Recap'), Chapter(Duration(seconds: 90), 'Intro'), Chapter(Duration(seconds: 180), 'Part A')], s * 1200);
    expect(w.length, 2);
    expect(w[0].kind, ChapterKind.recap);
    expect(w[1].start, const Duration(seconds: 90));
    expect(creditsStart(const [Chapter(Duration.zero, 'A'), Chapter(Duration(seconds: 1300), 'End Credits')], s * 1400), const Duration(seconds: 1300));
    expect(creditsStart(const [Chapter(Duration.zero, 'A'), Chapter(Duration(seconds: 100), 'Credits')], s * 1400), isNull);
  });
}
