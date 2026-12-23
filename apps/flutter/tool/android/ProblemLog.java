package __PKG__; // filled in by patch_android.py

import android.app.ActivityManager;
import android.app.ApplicationExitInfo;
import android.content.Context;
import android.content.SharedPreferences;
import android.os.Build;

import androidx.annotation.RequiresApi;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Automatic problem reports, Android side: keeps what the app itself can't tell (it crashed or stopped answering)
 * until the next start asks for it (lib/engine/problems.dart, which cleans and sends it). Only code positions are
 * kept: no message of the error, it could hold a film's name or link. Same as Normal Janala's ProblemLog.java.
 */
final class ProblemLog {
    private static final String PREFS = "janala_problems", NOTES = "notes", SINCE = "since";
    private static final int MAX = 6;
    private static boolean installed = false;

    private ProblemLog() { }

    static void install(Context c) {
        if (installed) return;
        installed = true;
        final Context app = c.getApplicationContext();
        final Thread.UncaughtExceptionHandler old = Thread.getDefaultUncaughtExceptionHandler();
        Thread.setDefaultUncaughtExceptionHandler((t, e) -> {
            try {
                Throwable root = e;
                for (int i = 0; i < 8 && root.getCause() != null && root.getCause() != root; i++) root = root.getCause();
                note(app, "crash", "android: " + root.getClass().getName(), frames(root.getStackTrace()));
            } catch (Throwable ignored) { }
            if (old != null) old.uncaughtException(t, e);
        });
    }

    static String frames(StackTraceElement[] st) {
        StringBuilder b = new StringBuilder();
        for (int i = 0; i < st.length && i < 12; i++) b.append("at ").append(st[i]).append('\n');
        return b.toString();
    }

    static synchronized void note(Context c, String kind, String detail, String stack) {
        try {
            SharedPreferences p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
            JSONArray a = new JSONArray(p.getString(NOTES, "[]"));
            if (a.length() >= MAX) return;
            a.put(new JSONObject().put("kind", kind).put("detail", detail).put("stack", stack));
            p.edit().putString(NOTES, a.toString()).commit(); // at once: the app may be going down
        } catch (Exception ignored) { }
    }

    /** everything noted since the last call; then it is forgotten here */
    static synchronized JSONArray take(Context c) {
        SharedPreferences p = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        JSONArray a;
        try {
            a = new JSONArray(p.getString(NOTES, "[]"));
        } catch (Exception e) {
            a = new JSONArray();
        }
        long since = p.getLong(SINCE, 0), now = System.currentTimeMillis();
        // the first time: older ends of the app belong to versions without this
        if (since > 0 && Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) try {
            Exits.add(c, since, a);
        } catch (Throwable ignored) { }
        p.edit().remove(NOTES).putLong(SINCE, now).apply();
        return a;
    }

    /** Android 11+: why the app ended last time (also crashes inside VLC, which Java can't catch) */
    @RequiresApi(Build.VERSION_CODES.R)
    private static final class Exits {
        static void add(Context c, long since, JSONArray out) throws Exception {
            ActivityManager am = (ActivityManager) c.getSystemService(Context.ACTIVITY_SERVICE);
            if (am == null) return;
            List<ApplicationExitInfo> all = am.getHistoricalProcessExitReasons(null, 0, 5);
            for (ApplicationExitInfo x : all) {
                if (x.getTimestamp() <= since) continue;
                String kind = "crash", detail, stack = "";
                switch (x.getReason()) {
                    case ApplicationExitInfo.REASON_CRASH_NATIVE:
                        stack = libs(read(x, 400_000));
                        detail = "android: native crash";
                        break;
                    case ApplicationExitInfo.REASON_ANR:
                        kind = "freeze";
                        detail = "android: app not responding";
                        stack = mainThread(read(x, 400_000));
                        break;
                    case ApplicationExitInfo.REASON_LOW_MEMORY:
                        // closed while in the background is normal; on screen it isn't
                        if (x.getImportance() > ActivityManager.RunningAppProcessInfo.IMPORTANCE_VISIBLE) continue;
                        detail = "android: closed on screen, memory full";
                        break;
                    default: // REASON_CRASH is already noted with its place in the code
                        continue;
                }
                out.put(new JSONObject().put("kind", kind).put("detail", detail).put("stack", stack));
            }
        }

        private static String read(ApplicationExitInfo x, int max) {
            try (InputStream in = x.getTraceInputStream()) {
                if (in == null) return "";
                ByteArrayOutputStream o = new ByteArrayOutputStream();
                byte[] b = new byte[16_384];
                int n;
                while (o.size() < max && (n = in.read(b)) > 0) o.write(b, 0, n);
                return new String(o.toByteArray(), StandardCharsets.ISO_8859_1);
            } catch (Exception e) {
                return "";
            }
        }
    }

    /** the main thread's own lines of an "app not responding" file */
    static String mainThread(String trace) {
        int at = trace.indexOf("\"main\" ");
        if (at < 0) return "";
        int end = trace.indexOf("\n\n", at);
        StringBuilder b = new StringBuilder();
        int n = 0;
        for (String l : trace.substring(at, end < 0 ? trace.length() : end).split("\n")) {
            String s = l.trim();
            if (s.startsWith("at ") && n++ < 12) b.append(s).append('\n');
        }
        return b.toString();
    }

    private static final Pattern LIB = Pattern.compile("\\b(lib[\\w+-]{2,40}\\.so)\\b");

    /** the libraries a native crash went through, nearest first */
    static String libs(String trace) {
        Set<String> s = new LinkedHashSet<>();
        Matcher m = LIB.matcher(trace);
        while (m.find() && s.size() < 8) s.add(m.group(1));
        StringBuilder b = new StringBuilder();
        for (String x : s) b.append(x).append('\n');
        return b.toString();
    }
}
