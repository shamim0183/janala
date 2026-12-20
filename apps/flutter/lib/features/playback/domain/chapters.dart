/// Chapters + "Skip intro" (plan 12), the way Netflix / YouTube do it. Same rules as Normal Janala
/// (`Chapters.java`): a recap / intro chapter starting in the first 10 minutes → "Skip recap" / "Skip intro"
/// (jumps to the next chapter); end credits in the last 30 % → "Next episode" when there is one; the current
/// chapter's name next to the time. Nothing is skipped by itself; no chapters → nothing shows.
library;

class Chapter {
  final Duration start;
  final String title;
  const Chapter(this.start, this.title);
}

enum ChapterKind { none, intro, recap, credits }

final _recap = RegExp(r'(^|[^a-z])(recap|previously( on)?|last time)([^a-z]|$)|আগের পর্বে', caseSensitive: false);
final _intro = RegExp(r'(^|[^a-z])(intro|opening|op|title sequence|theme song|main titles?)([^a-z]|$)|প্রারম্ভ|শুরুর গান|ভূমিকা', caseSensitive: false);
final _credits = RegExp(r'(^|[^a-z])(credits?|ending|ed|outro|end titles?)([^a-z]|$)|শেষের গান', caseSensitive: false);
const introLimit = Duration(minutes: 10);

ChapterKind chapterKind(String? name) {
  if (name == null) return ChapterKind.none;
  if (_recap.hasMatch(name)) return ChapterKind.recap;
  if (_intro.hasMatch(name)) return ChapterKind.intro;
  if (_credits.hasMatch(name)) return ChapterKind.credits;
  return ChapterKind.none;
}

bool isIntroName(String? name) {
  final k = chapterKind(name);
  return k == ChapterKind.intro || k == ChapterKind.recap;
}

/// one skippable part at the start
class SkipWindow {
  final Duration start, end;
  final ChapterKind kind;
  const SkipWindow(this.start, this.end, this.kind);
}

/// every recap / intro at the start, in order (a recap and then an intro both count)
List<SkipWindow> skipWindows(List<Chapter> chapters, Duration length) {
  final out = <SkipWindow>[];
  for (var i = 0; i < chapters.length; i++) {
    if (chapters[i].start >= introLimit) break;
    final k = chapterKind(chapters[i].title);
    if (k != ChapterKind.intro && k != ChapterKind.recap) continue;
    final end = i + 1 < chapters.length ? chapters[i + 1].start : length;
    if (end > chapters[i].start + const Duration(seconds: 3)) out.add(SkipWindow(chapters[i].start, end, k));
  }
  return out;
}

/// (start, end) of the first one, or null
(Duration, Duration)? introWindow(List<Chapter> chapters, Duration length) {
  final l = skipWindows(chapters, length);
  return l.isEmpty ? null : (l.first.start, l.first.end);
}

/// where the end credits begin (last 30 % of the video), or null
Duration? creditsStart(List<Chapter> chapters, Duration length) {
  if (length <= Duration.zero) return null;
  for (final c in chapters) {
    if (c.start >= length * 0.7 && chapterKind(c.title) == ChapterKind.credits) return c.start;
  }
  return null;
}

/// index of the chapter playing at `now` (-1 before the first)
int currentChapter(List<Chapter> chapters, Duration now) {
  var c = -1;
  for (var i = 0; i < chapters.length; i++) {
    if (chapters[i].start <= now + const Duration(milliseconds: 500)) c = i;
  }
  return c;
}
