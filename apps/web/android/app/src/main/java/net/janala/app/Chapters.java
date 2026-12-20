package net.janala.app;

import java.util.regex.Pattern;

/**
 * Chapters + "Skip intro" (plan 12) for the native players. Purely additive: no chapters → nothing shows.
 * Same intro rule as Janala Next (`domain/chapters.dart`): a chapter named intro / opening / OP / recap /
 * "previously on" / প্রারম্ভ / শুরু that starts in the first 10 minutes; skipping jumps to the next chapter.
 */
final class Chapters {
    private Chapters() { }

    private static final Pattern INTRO = Pattern.compile(
            "(?i)(^|[^a-z])(intro|opening|op|recap|previously on|title sequence|theme song)([^a-z]|$)|প্রারম্ভ|শুরুর গান|ভূমিকা");
    static final long INTRO_LIMIT_MS = 10 * 60_000L;

    static boolean isIntro(String name) {
        return name != null && INTRO.matcher(name).find();
    }

    /** {start, end} of the intro in ms, or null. starts are sorted; lengthMs closes the last chapter */
    static long[] intro(long[] starts, String[] names, long lengthMs) {
        for (int i = 0; i < starts.length; i++) {
            if (starts[i] >= INTRO_LIMIT_MS) break;
            if (!isIntro(names[i])) continue;
            long end = i + 1 < starts.length ? starts[i + 1] : lengthMs;
            if (end > starts[i] + 3000) return new long[] { starts[i], end };
        }
        return null;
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
