package net.janala.app;

import org.json.JSONArray;
import org.json.JSONObject;

/**
 * Live TV in the full-screen player (#173): the channels of the page and its lists (the open category, Favourites, All).
 * Kept in memory, not in the Intent: thousands of channels are more than Android lets an Intent carry.
 */
final class LiveChans {
    final String[] keys, names, logos;
    /** each channel's copies, best first: played when the page doesn't answer in time */
    final String[][] urls;
    final String[] tabs;
    /** per tab: positions in [keys] */
    final int[][] at;
    /** which tab is Favourites (the hearts in the list change it), -1 = none: a page from before 0.43 */
    int fav = -1;
    int tab = 0, cur;

    LiveChans(String[] keys, String[] names, String[] logos, String[][] urls, String[] tabs, int[][] at, int cur) {
        this.keys = keys; this.names = names; this.logos = logos; this.urls = urls; this.tabs = tabs; this.at = at; this.cur = cur;
    }

    static LiveChans parse(JSONObject o) {
        if (o == null) return null;
        try {
            JSONArray c = o.getJSONArray("channels"), t = o.getJSONArray("tabs");
            int n = c.length();
            if (n == 0 || t.length() == 0) return null;
            String[] k = new String[n], nm = new String[n], lg = new String[n], tl = new String[t.length()];
            String[][] ur = new String[n][];
            String curKey = o.optString("cur");
            int cur = -1;
            for (int i = 0; i < n; i++) {
                JSONObject x = c.getJSONObject(i);
                k[i] = x.getString("key");
                nm[i] = x.optString("name");
                lg[i] = x.optString("logo");
                JSONArray u = x.optJSONArray("urls");
                ur[i] = new String[u == null ? 0 : u.length()];
                for (int j = 0; j < ur[i].length; j++) ur[i][j] = u.getString(j);
                if (k[i].equals(curKey)) cur = i;
            }
            int[][] at = new int[tl.length][];
            int fav = -1;
            for (int i = 0; i < tl.length; i++) {
                JSONObject x = t.getJSONObject(i);
                tl[i] = x.optString("label");
                if (x.optBoolean("fav")) fav = i;
                JSONArray a = x.getJSONArray("at");
                at[i] = new int[a.length()];
                for (int j = 0; j < at[i].length; j++) at[i][j] = Math.max(0, Math.min(n - 1, a.getInt(j)));
            }
            LiveChans l = new LiveChans(k, nm, lg, ur, tl, at, cur);
            l.fav = fav;
            if (fav >= 0) java.util.Arrays.sort(at[fav]); // isFav / toggleFav look it up
            return l;
        } catch (Exception e) {
            return null; // the player then works as before, without the list
        }
    }

    /** where the playing channel is in the open list, -1 = not in it */
    int row() {
        int[] l = at[tab];
        for (int i = 0; i < l.length; i++) if (l[i] == cur) return i;
        return -1;
    }

    boolean isFav(int c) { return fav >= 0 && java.util.Arrays.binarySearch(at[fav], c) >= 0; }

    /** the heart of channel [c]: in or out of Favourites, which stays in the order of the channels. Returns whether it is in now. */
    boolean toggleFav(int c) {
        int[] l = at[fav];
        int i = java.util.Arrays.binarySearch(l, c);
        boolean add = i < 0;
        int p = add ? -i - 1 : i;
        int[] n = new int[l.length + (add ? 1 : -1)];
        System.arraycopy(l, 0, n, 0, p);
        if (add) n[p] = c;
        System.arraycopy(l, add ? p : p + 1, n, add ? p + 1 : p, l.length - (add ? p : p + 1));
        at[fav] = n;
        return add;
    }

    /** the channel [by] places further in the open list (round at the ends; no favourites yet: in the last list, All), -1 = nothing there */
    int step(int by) {
        int[] l = at[tab].length > 0 ? at[tab] : at[at.length - 1];
        if (l.length == 0) return -1;
        int r = -1;
        for (int i = 0; i < l.length; i++) if (l[i] == cur) { r = i; break; }
        return l[r < 0 ? 0 : ((r + by) % l.length + l.length) % l.length];
    }

    private static LiveChans next;
    static synchronized void put(LiveChans c) { next = c; }
    /** handed to the player that opens now */
    static synchronized LiveChans take() { LiveChans c = next; next = null; return c; }
}
