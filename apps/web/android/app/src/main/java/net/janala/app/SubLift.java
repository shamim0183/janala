package net.janala.app;

import android.content.Context;

/**
 * Subtitle position (#120): how far the subtitles sit above their normal place, as a share of the picture height
 * (0 = normal bottom). Kept for every video. Moved by pressing and holding the subtitles and dragging, or with
 * Higher / Lower in the Subtitles sheet (TV remote). Same numbers as Janala Next and the web player.
 */
final class SubLift {
    static final float MAX = 0.7f, STEP = 0.05f;

    private SubLift() { }

    static float get(Context c) {
        return clamp(c.getSharedPreferences("janala_player", Context.MODE_PRIVATE).getFloat("sub_lift", 0f));
    }

    static void save(Context c, float v) {
        c.getSharedPreferences("janala_player", Context.MODE_PRIVATE).edit().putFloat("sub_lift", clamp(v)).apply();
    }

    static float clamp(float v) { return Math.max(0f, Math.min(MAX, v)); }

    /** one step up or down (remote) */
    static float step(float v, boolean up) { return Math.round(clamp(v + (up ? STEP : -STEP)) * 100f) / 100f; }

    /** a press at {@code y} (from the top of a picture {@code h} tall) lands on the subtitles */
    static boolean onSubtitles(float y, float h, float lift) {
        if (h <= 0) return false;
        float bottom = h - (0.06f + clamp(lift)) * h;
        return y >= bottom - h * 0.25f && y <= bottom + h * 0.08f;
    }

    /** the position after dragging from {@code y0} to {@code y}: up = higher */
    static float afterDrag(float start, float y0, float y, float h) {
        return h <= 0 ? start : clamp(start + (y0 - y) / h);
    }

    static String label(float v, boolean bn) {
        if (v <= 0.001f) return bn ? "নিচে (স্বাভাবিক)" : "Bottom (normal)";
        return "+" + Math.round(v * 100) + "%";
    }
}
