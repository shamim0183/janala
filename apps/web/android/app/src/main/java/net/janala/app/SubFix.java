package net.janala.app;

import android.content.Context;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.ByteBuffer;
import java.nio.CharBuffer;
import java.nio.charset.Charset;
import java.nio.charset.CharsetDecoder;
import java.nio.charset.CharsetEncoder;
import java.nio.charset.CodingErrorAction;
import java.nio.charset.StandardCharsets;
import java.util.Locale;
import java.util.regex.Pattern;

/**
 * Broken subtitle letters (#127): "â™ªThere is meaning…â™ª" instead of "♪…♪", "donâ€™t" instead of "don’t".
 * A UTF-8 file read as Windows-1252, or a file saved that way already. Before the player gets a subtitle we read it
 * ourselves: BOM / valid UTF-8 / else Windows-1252, repair such broken lines, and hand over UTF-8 with a BOM, which
 * VLC, ExoPlayer and mpv all read the same. Lines that are fine (Bangla, Chinese, Arabic…) are never touched.
 * Same rules as Janala Next (sub_fix.dart).
 */
final class SubFix {
    private SubFix() { }

    private static final long MAX_BYTES = 3L * 1024 * 1024;
    private static final Charset CP1252 = Charset.forName("windows-1252");
    /** a lead byte of a UTF-8 sequence (Â..ô) followed by a continuation byte as Windows-1252 shows it */
    private static final Pattern BROKEN = Pattern.compile("[\\u00C2-\\u00F4][\\u0080-\\u00BF\\u0152\\u0153\\u0160\\u0161\\u0178\\u017D\\u017E\\u0192\\u02C6\\u02DC\\u2013\\u2014\\u2018-\\u201E\\u2020-\\u2022\\u2026\\u2030\\u2039\\u203A\\u20AC\\u2122]");

    /** the text of a subtitle file, whatever its encoding */
    static String decode(byte[] b) {
        int n = b.length;
        if (n >= 3 && (b[0] & 0xFF) == 0xEF && (b[1] & 0xFF) == 0xBB && (b[2] & 0xFF) == 0xBF) return repair(new String(b, 3, n - 3, StandardCharsets.UTF_8));
        if (n >= 2 && (b[0] & 0xFF) == 0xFF && (b[1] & 0xFF) == 0xFE) return new String(b, 2, n - 2, StandardCharsets.UTF_16LE);
        if (n >= 2 && (b[0] & 0xFF) == 0xFE && (b[1] & 0xFF) == 0xFF) return new String(b, 2, n - 2, StandardCharsets.UTF_16BE);
        String u = strict(b, StandardCharsets.UTF_8);
        return repair(u != null ? u : new String(b, CP1252));
    }

    /** one broken letter: a UTF-8 lead byte (Â..ô) and its 1–3 continuation bytes, as Windows-1252 shows them */
    private static final String CONT = "[\\u0080-\\u00BF\\u0152\\u0153\\u0160\\u0161\\u0178\\u017D\\u017E\\u0192\\u02C6\\u02DC\\u2013\\u2014\\u2018-\\u201E\\u2020-\\u2022\\u2026\\u2030\\u2039\\u203A\\u20AC\\u2122]";
    private static final Pattern RUN = Pattern.compile("[\\u00C2-\\u00DF]" + CONT + "|[\\u00E0-\\u00EF]" + CONT + "{2}|[\\u00F0-\\u00F4]" + CONT + "{3}");

    /** fix letters that are UTF-8 shown as Windows-1252 (twice: some files were broken two times); a run that
     *  doesn't turn back into a real letter is left as it is, so good text is never changed */
    static String repair(String s) {
        for (int pass = 0; pass < 2 && BROKEN.matcher(s).find(); pass++) {
            java.util.regex.Matcher m = RUN.matcher(s);
            StringBuilder out = new StringBuilder(s.length());
            int last = 0;
            boolean any = false;
            while (m.find()) {
                String r = undo(m.group());
                out.append(s, last, m.start()).append(r != null ? r : m.group());
                last = m.end();
                any |= r != null;
            }
            if (!any) break;
            s = out.append(s.substring(last)).toString();
        }
        return s;
    }

    private static String undo(String run) {
        byte[] b = new byte[run.length()];
        CharsetEncoder enc = CP1252.newEncoder().onMalformedInput(CodingErrorAction.REPORT).onUnmappableCharacter(CodingErrorAction.REPORT);
        for (int i = 0; i < run.length(); i++) {
            char c = run.charAt(i);
            if (c >= 0x80 && c <= 0x9F) { b[i] = (byte) c; continue; } // 0x81 0x8D 0x8F 0x90 0x9D kept as control letters
            try {
                ByteBuffer bb = enc.encode(CharBuffer.wrap(new char[] { c }));
                b[i] = bb.get();
            } catch (Exception e) {
                return null;
            }
        }
        String u = strict(b, StandardCharsets.UTF_8);
        return u == null || u.length() != 1 && !(u.length() == 2 && Character.isSurrogatePair(u.charAt(0), u.charAt(1))) ? null : u;
    }

    private static String strict(byte[] b, Charset cs) {
        try {
            CharsetDecoder d = cs.newDecoder().onMalformedInput(CodingErrorAction.REPORT).onUnmappableCharacter(CodingErrorAction.REPORT);
            return d.decode(ByteBuffer.wrap(b)).toString();
        } catch (Exception e) {
            return null;
        }
    }

    /** UTF-8 with a BOM */
    static byte[] encode(String s) {
        byte[] t = s.getBytes(StandardCharsets.UTF_8);
        byte[] o = new byte[t.length + 3];
        o[0] = (byte) 0xEF; o[1] = (byte) 0xBB; o[2] = (byte) 0xBF;
        System.arraycopy(t, 0, o, 3, t.length);
        return o;
    }

    /** rewrite a subtitle file on this device in place (the viewer's own file) */
    static void fixFile(File f) {
        try {
            if (f.length() > MAX_BYTES) return;
            byte[] b = read(new FileInputStream(f));
            if (b == null) return;
            byte[] o = encode(decode(b));
            try (OutputStream out = new FileOutputStream(f)) { out.write(o); }
        } catch (Throwable ignored) { }
    }

    /** a subtitle from a server, fixed and kept in the cache; null → let the player read the address itself */
    static File fetch(Context c, String url) {
        if (url == null || !(url.startsWith("http://") || url.startsWith("https://"))) return null;
        HttpURLConnection con = null;
        try {
            File dir = new File(c.getCacheDir(), "subfix");
            if (!dir.isDirectory() && !dir.mkdirs()) return null;
            String path = url.split("[?#]")[0];
            String ext = path.substring(path.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT);
            if (!ext.matches("srt|ass|ssa|vtt|sub|smi|txt")) ext = "srt";
            File dst = new File(dir, Integer.toHexString(url.hashCode()) + "." + ext);
            if (dst.length() > 3) return dst;
            con = (HttpURLConnection) new URL(url).openConnection();
            con.setConnectTimeout(5000);
            con.setReadTimeout(8000);
            if (con.getResponseCode() / 100 != 2) return null;
            byte[] b = read(con.getInputStream());
            if (b == null || b.length == 0) return null;
            try (OutputStream out = new FileOutputStream(dst)) { out.write(encode(decode(b))); }
            File[] old = dir.listFiles();
            if (old != null && old.length > 80) for (File o : old) if (o.lastModified() < System.currentTimeMillis() - 7L * 86_400_000L) //noinspection ResultOfMethodCallIgnored
                o.delete();
            return dst;
        } catch (Throwable t) {
            return null;
        } finally {
            if (con != null) con.disconnect();
        }
    }

    private static byte[] read(InputStream in) throws java.io.IOException {
        try (InputStream i = in; ByteArrayOutputStream bo = new ByteArrayOutputStream()) {
            byte[] buf = new byte[16 * 1024];
            int n;
            long total = 0;
            while ((n = i.read(buf)) > 0) {
                total += n;
                if (total > MAX_BYTES) return null;
                bo.write(buf, 0, n);
            }
            return bo.toByteArray();
        }
    }
}
