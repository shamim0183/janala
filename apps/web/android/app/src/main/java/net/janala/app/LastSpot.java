package net.janala.app;

import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.os.SystemClock;

import com.getcapacitor.JSObject;

/**
 * Where the open video is, kept on the phone while it plays. The page gets this only when the player closes, so an app that
 * was swiped away (or closed by Android) with the player open forgot the whole sitting. The page takes it at its next start.
 */
final class LastSpot {
    private static final long EVERY_MS = 5000;
    private static final String PREFS = "janala_spot";
    private final Context c;
    private final String key, title;
    private final boolean more;
    private long savedAt = SystemClock.elapsedRealtime();

    /** in: what the player was opened with */
    LastSpot(Context c, Intent in) {
        this.c = c.getApplicationContext();
        key = in.getStringExtra("key");
        title = in.getStringExtra("title");
        more = in.getBooleanExtra("hasNext", false);
    }

    void playing(long posMs, long durMs) {
        if (SystemClock.elapsedRealtime() - savedAt >= EVERY_MS) keep(posMs, durMs);
    }

    void keep(long posMs, long durMs) {
        savedAt = SystemClock.elapsedRealtime();
        if (key == null || posMs <= 3000) return;
        prefs(c).edit().putString("key", key).putString("title", title).putBoolean("more", more)
            .putLong("pos", posMs).putLong("dur", Math.max(0, durMs)).putLong("at", System.currentTimeMillis()).apply();
    }

    /** the page has it */
    static void clear(Context c) { prefs(c).edit().clear().apply(); }

    static JSObject take(Context c) {
        SharedPreferences p = prefs(c);
        JSObject o = new JSObject();
        String key = p.getString("key", null);
        if (key == null) return o;
        o.put("key", key);
        o.put("title", p.getString("title", ""));
        o.put("more", p.getBoolean("more", false));
        o.put("pos", p.getLong("pos", 0) / 1000.0);
        o.put("dur", p.getLong("dur", 0) / 1000.0);
        o.put("at", p.getLong("at", 0));
        clear(c);
        return o;
    }

    private static SharedPreferences prefs(Context c) { return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE); }
}
