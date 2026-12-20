/// Chapters + "Skip intro" (plan 12). Same rule as Normal Janala (`Chapters.java`): a chapter named
/// intro / opening / OP / recap / "previously on" / প্রারম্ভ that starts in the first 10 minutes;
/// skipping jumps to the next chapter. No chapters → nothing shows.
library;

class Chapter {
  final Duration start;
  final String title;
  const Chapter(this.start, this.title);
}

final _intro = RegExp(r'(^|[^a-z])(intro|opening|op|recap|previously on|title sequence|theme song)([^a-z]|$)|প্রারম্ভ|শুরুর গান|ভূমিকা', caseSensitive: false);
const introLimit = Duration(minutes: 10);

bool isIntroName(String? name) => name != null && _intro.hasMatch(name);

/// (start, end) of the intro, or null. `chapters` sorted by start; `length` closes the last one
(Duration, Duration)? introWindow(List<Chapter> chapters, Duration length) {
  for (var i = 0; i < chapters.length; i++) {
    if (chapters[i].start >= introLimit) break;
    if (!isIntroName(chapters[i].title)) continue;
    final end = i + 1 < chapters.length ? chapters[i + 1].start : length;
    if (end > chapters[i].start + const Duration(seconds: 3)) return (chapters[i].start, end);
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
