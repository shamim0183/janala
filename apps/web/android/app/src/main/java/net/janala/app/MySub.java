package net.janala.app;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Context;
import android.content.Intent;
import android.database.Cursor;
import android.net.Uri;
import android.provider.OpenableColumns;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.Locale;

/**
 * The viewer's own subtitle file while streaming (#91), for both native players (VLC and Exo).
 * The picked file is copied into the app's own storage (so it still opens next time, even after the
 * picker's permission is gone) and kept per video: opening that video again puts it back on by itself,
 * like Janala Next. The newest 60 are kept.
 */
final class MySub {
    static final int REQ = 7391;
    private static final String DIR = "mysubs";
    private static final int KEEP = 60;
    private static final long MAX_BYTES = 3L * 1024 * 1024;

    private MySub() { }

    /** opens the system file picker; false = this device has none (some TVs) */
    static boolean pick(Activity a) {
        Intent open = new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
        try {
            a.startActivityForResult(open, REQ);
            return true;
        } catch (ActivityNotFoundException | SecurityException e) { /* try the older picker */ }
        Intent get = new Intent(Intent.ACTION_GET_CONTENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*");
        try {
            a.startActivityForResult(get, REQ);
            return true;
        } catch (ActivityNotFoundException | SecurityException e) {
            return false;
        }
    }

    static boolean isSubName(String name) {
        if (name == null) return false;
        String n = name.trim().toLowerCase(Locale.ROOT);
        return n.endsWith(".srt") || n.endsWith(".ass") || n.endsWith(".ssa") || n.endsWith(".vtt");
    }

    static String label(String name) {
        String n = name == null ? "" : name.trim();
        String l = n.replaceAll("(?i)\\.(srt|ass|ssa|vtt)$", "");
        return l.isEmpty() ? n : l;
    }

    /** the picked file's name (content://… has no readable path) */
    static String nameOf(Context c, Uri uri) {
        try (Cursor cur = c.getContentResolver().query(uri, new String[] { OpenableColumns.DISPLAY_NAME }, null, null, null)) {
            if (cur != null && cur.moveToFirst()) {
                String n = cur.getString(0);
                if (n != null && !n.isEmpty()) return n;
            }
        } catch (Exception ignored) { }
        String seg = uri.getLastPathSegment();
        return seg == null ? "" : seg.substring(seg.lastIndexOf('/') + 1);
    }

    /** copy the picked file in and remember it for this video; null = not readable / too big */
    static File save(Context c, String videoKey, Uri src, String name) {
        File dir = new File(c.getFilesDir(), DIR);
        if (!dir.isDirectory() && !dir.mkdirs()) return null;
        String base = hash(videoKey);
        String ext = name.substring(name.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT);
        File tmp = new File(dir, base + ".tmp");
        long total = 0;
        try (InputStream in = c.getContentResolver().openInputStream(src); OutputStream out = new FileOutputStream(tmp)) {
            if (in == null) return null;
            byte[] buf = new byte[16 * 1024];
            int n;
            while ((n = in.read(buf)) > 0) {
                total += n;
                if (total > MAX_BYTES) throw new IllegalStateException("too big");
                out.write(buf, 0, n);
            }
        } catch (Exception e) {
            //noinspection ResultOfMethodCallIgnored
            tmp.delete();
            return null;
        }
        if (total == 0) { //noinspection ResultOfMethodCallIgnored
            tmp.delete(); return null; }
        SubFix.fixFile(tmp); // broken letters (â™ª → ♪) and old encodings → UTF-8 (#127)
        removeFor(dir, base);
        // the label is kept in the file name: <hash>~<label>.<ext>
        File dst = new File(dir, base + "~" + safe(label(name)) + "." + ext);
        if (!tmp.renameTo(dst)) { //noinspection ResultOfMethodCallIgnored
            tmp.delete(); return null; }
        trim(dir);
        return dst;
    }

    /** the subtitle the viewer loaded earlier for this video, if any */
    static File find(Context c, String videoKey) {
        if (videoKey == null || videoKey.isEmpty()) return null;
        File dir = new File(c.getFilesDir(), DIR);
        String base = hash(videoKey) + "~";
        File[] all = dir.listFiles();
        if (all == null) return null;
        for (File f : all) if (f.getName().startsWith(base) && isSubName(f.getName())) {
            //noinspection ResultOfMethodCallIgnored
            f.setLastModified(System.currentTimeMillis()); // recently used: kept longer
            return f;
        }
        return null;
    }

    /** "Movie.bn" from "<hash>~Movie.bn.srt" */
    static String labelOf(File f) {
        String n = f.getName();
        int t = n.indexOf('~');
        return label(t >= 0 ? n.substring(t + 1) : n);
    }

    private static void removeFor(File dir, String base) {
        File[] all = dir.listFiles();
        if (all == null) return;
        for (File f : all) if (f.getName().startsWith(base + "~")) { //noinspection ResultOfMethodCallIgnored
            f.delete(); }
    }

    private static void trim(File dir) {
        File[] all = dir.listFiles((d, n) -> isSubName(n));
        if (all == null || all.length <= KEEP) return;
        Arrays.sort(all, (a, b) -> Long.compare(b.lastModified(), a.lastModified()));
        for (int i = KEEP; i < all.length; i++) { //noinspection ResultOfMethodCallIgnored
            all[i].delete(); }
    }

    private static String safe(String s) {
        String r = s.replaceAll("[\\\\/:*?\"<>|~\\p{Cntrl}]", "_");
        return r.length() > 80 ? r.substring(0, 80) : r;
    }

    static String hash(String s) {
        try {
            byte[] d = MessageDigest.getInstance("SHA-1").digest(s.getBytes("UTF-8"));
            StringBuilder b = new StringBuilder();
            for (int i = 0; i < 10; i++) b.append(String.format(Locale.ROOT, "%02x", d[i]));
            return b.toString();
        } catch (Exception e) {
            return Integer.toHexString(s.hashCode());
        }
    }
}
