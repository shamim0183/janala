package net.janala.app;

import android.content.Context;

/**
 * Subtitle size and colour (#127), kept for every video. Same choices as Janala Next and the web player.
 * VLC takes them when the player starts, so a change reopens the video at the same moment.
 */
final class SubStyle {
    private SubStyle() { }

    /** VLC relative font size: bigger number = smaller letters */
    static final int[] VLC_SIZE = { 20, 18, 16, 13, 10 };
    static final String[] SIZE_BN = { "খুব ছোট", "ছোট", "স্বাভাবিক", "বড়", "খুব বড়" };
    static final String[] SIZE_EN = { "Smallest", "Small", "Normal", "Large", "Largest" };
    /** ExoPlayer: share of the normal text size */
    static final float[] SCALE = { 0.7f, 0.85f, 1f, 1.25f, 1.5f };
    static final int[] COLOR = { 0xFFFFFF, 0xFFE14D, 0x7CFC9A, 0x7FDBFF, 0xFFB3D9 };
    static final String[] COLOR_BN = { "সাদা", "হলুদ", "সবুজ", "আকাশি", "গোলাপি" };
    static final String[] COLOR_EN = { "White", "Yellow", "Green", "Sky blue", "Pink" };

    private static int get(Context c, String k, int def, int n) {
        int v = c.getSharedPreferences("janala_player", Context.MODE_PRIVATE).getInt(k, def);
        return v < 0 || v >= n ? def : v;
    }

    static int size(Context c) { return get(c, "sub_size", 2, VLC_SIZE.length); }
    static int color(Context c) { return get(c, "sub_color", 0, COLOR.length); }

    static void save(Context c, int size, int color) {
        c.getSharedPreferences("janala_player", Context.MODE_PRIVATE).edit().putInt("sub_size", size).putInt("sub_color", color).apply();
    }
}
