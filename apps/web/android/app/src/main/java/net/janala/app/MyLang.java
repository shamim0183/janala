package net.janala.app;

import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * Audio / subtitle language order and blocked languages (#16) for the native players. Same rules as
 * packages/core/src/langPrefs.ts (keep the two in step): the first track in the viewer's order wins; no
 * match → the player's own pick stays, unless its language is blocked → the first track that isn't.
 */
final class MyLang {
    private MyLang() { }

    private static final String[][] LANGS = {
            { "ben", "bn", "bengali", "bangla", "বাংলা" },
            { "eng", "en", "english" },
            { "hin", "hi", "hindi", "हिन्दी", "हिंदी" },
            { "tam", "ta", "tamil" },
            { "tel", "te", "telugu" },
            { "mal", "ml", "malayalam" },
            { "kan", "kn", "kannada" },
            { "urd", "ur", "urdu" },
            { "jpn", "ja", "jp", "japanese" },
            { "kor", "ko", "korean" },
            { "zho", "zh", "chi", "chinese", "mandarin", "cantonese" },
            { "spa", "es", "spanish", "español", "castellano", "latino" },
            { "fra", "fr", "fre", "french", "français" },
            { "ara", "ar", "arabic" },
            { "tur", "tr", "turkish" },
            { "rus", "ru", "russian" },
            { "deu", "de", "ger", "german", "deutsch" },
            { "ita", "it", "italian" },
            { "por", "pt", "portuguese" },
            { "ind", "id", "indonesian" },
            { "tha", "th", "thai" },
    };
    private static final Map<String, String> KEY = new HashMap<>();
    static {
        for (String[] l : LANGS) for (String a : l) KEY.put(a, l[0]);
    }

    /** a language tag and/or a track name → a 3-letter code ("" = unknown) */
    static String norm(String... parts) {
        for (String p : parts) {
            if (p == null) continue;
            String s = p.toLowerCase(Locale.ROOT).trim();
            if (s.isEmpty()) continue;
            String tag = s.split("[-_]")[0];
            if (KEY.containsKey(s)) return KEY.get(s);
            if (tag.length() <= 3 && KEY.containsKey(tag)) return KEY.get(tag);
            String[] words = s.split("[^a-z\\u0980-\\u09ff\\u0900-\\u097f\\u00c0-\\u024f]+");
            for (String w : words) if (w.length() >= 4 && KEY.containsKey(w)) return KEY.get(w);
            for (String w : words) if (w.length() == 3 && w.equals(KEY.get(w))) return w;
        }
        return "";
    }

    static final class Track {
        final int id;
        final String lang;
        Track(int id, String lang) { this.id = id; this.lang = lang; }
    }

    /** the track id to switch to, or null to leave the player's choice (current < 0 = none / off) */
    static Integer choose(List<Track> tracks, String[] order, String[] block, int current) {
        if (tracks.isEmpty()) return null;
        for (String want : order) {
            if (has(block, want)) continue;
            for (Track t : tracks) if (want.equals(t.lang)) return t.id == current ? null : t.id;
        }
        if (block.length == 0 || current < 0) return null;
        Track cur = null;
        for (Track t : tracks) if (t.id == current) cur = t;
        if (cur == null || !has(block, cur.lang)) return null;
        for (Track t : tracks) if (!has(block, t.lang)) return t.id;
        return null;
    }

    private static boolean has(String[] a, String v) {
        if (v == null || v.isEmpty()) return false;
        for (String x : a) if (v.equals(x)) return true;
        return false;
    }

    /** "eng,ben" extra → {"eng","ben"} */
    static String[] list(String csv) {
        if (csv == null || csv.trim().isEmpty()) return new String[0];
        String[] p = csv.split(",");
        int n = 0;
        for (int i = 0; i < p.length; i++) { p[i] = p[i].trim(); if (!p[i].isEmpty()) n++; }
        String[] out = new String[n];
        int k = 0;
        for (String x : p) if (!x.isEmpty()) out[k++] = x;
        return out;
    }
}
