package net.janala.app;

import java.util.regex.Pattern;

/**
 * Chapters + "Skip intro" (plan 12) for the native players, the way Netflix / YouTube do it.
 * Purely additive: no chapters → nothing shows. Same rules as Janala Next (`domain/chapters.dart`):
 *  - recap ("previously on", recap) or intro (intro / opening / OP / title sequence / প্রারম্ভ) starting in the
 *    first 10 min → "Skip recap" / "Skip intro", jumps to the next chapter;
 *  - credits (credits / ending / ED / outro) in the last 30 % → "Next episode" when there is one;
 *  - the current chapter's name sits next to the time (YouTube). Nothing is ever skipped by itself.
 */
final class Chapters {
    private Chapters() { }

    static final int NONE = 0, INTRO = 1, RECAP = 2, CREDITS = 3;
    private static final Pattern RECAP_RE = Pattern.compile("(?i)(^|[^a-z])(recap|previously( on)?|last time)([^a-z]|$)|আগের পর্বে");
    private static final Pattern INTRO_RE = Pattern.compile("(?i)(^|[^a-z])(intro|opening|op|title sequence|theme song|main titles?)([^a-z]|$)|প্রারম্ভ|শুরুর গান|ভূমিকা");
    private static final Pattern CREDITS_RE = Pattern.compile("(?i)(^|[^a-z])(credits?|ending|ed|outro|end titles?)([^a-z]|$)|শেষের গান");
    static final long INTRO_LIMIT_MS = 10 * 60_000L;

    static int kind(String name) {
        if (name == null) return NONE;
        if (RECAP_RE.matcher(name).find()) return RECAP;
        if (INTRO_RE.matcher(name).find()) return INTRO;
        if (CREDITS_RE.matcher(name).find()) return CREDITS;
        return NONE;
    }

    static boolean isIntro(String name) { int k = kind(name); return k == INTRO || k == RECAP; }

    /** every skippable window at the start: {start, end, kind}, in order (a recap and then an intro both count) */
    static java.util.List<long[]> skips(long[] starts, String[] names, long lengthMs) {
        java.util.List<long[]> out = new java.util.ArrayList<>();
        for (int i = 0; i < starts.length; i++) {
            if (starts[i] >= INTRO_LIMIT_MS) break;
            int k = kind(names[i]);
            if (k != INTRO && k != RECAP) continue;
            long end = i + 1 < starts.length ? starts[i + 1] : lengthMs;
            if (end > starts[i] + 3000) out.add(new long[] { starts[i], end, k });
        }
        return out;
    }

    /** first window only (kept for callers that need one) */
    static long[] intro(long[] starts, String[] names, long lengthMs) {
        java.util.List<long[]> l = skips(starts, names, lengthMs);
        return l.isEmpty() ? null : new long[] { l.get(0)[0], l.get(0)[1] };
    }

    /** start of the end credits (last 30 % of the video), or -1 */
    static long credits(long[] starts, String[] names, long lengthMs) {
        if (lengthMs <= 0) return -1;
        for (int i = 0; i < starts.length; i++) if (starts[i] >= lengthMs * 0.7 && kind(names[i]) == CREDITS) return starts[i];
        return -1;
    }

    /** index of the chapter playing at `now` (-1 before the first) */
    static int current(long[] starts, long now) {
        int c = -1;
        for (int i = 0; i < starts.length; i++) if (starts[i] <= now + 500) c = i;
        return c;
    }

    static String time(long ms) {
        long s = ms / 1000, h = s / 3600, m = (s % 3600) / 60, x = s % 60;
        return h > 0 ? String.format(java.util.Locale.ROOT, "%d:%02d:%02d", h, m, x) : String.format(java.util.Locale.ROOT, "%d:%02d", m, x);
    }
}
