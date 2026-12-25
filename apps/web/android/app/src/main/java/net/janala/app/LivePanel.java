package net.janala.app;

import android.app.Activity;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.GradientDrawable;
import android.text.TextUtils;
import android.util.LruCache;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.BaseAdapter;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.TextView;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Full-screen live TV: a see-through channel list at the right edge, folded away until asked for (#173). */
final class LivePanel {
    interface Host {
        void pick(int channel);
        void closed();
        /** the heart of a channel was pressed */
        void fav(int channel, boolean on);
    }

    private final Activity a;
    private final LiveChans ch;
    private final Host host;
    final LinearLayout view;
    private final ListView list;
    private final boolean bn;
    private final TextView[] tabs;
    private final Rows rows = new Rows();

    private static final Bitmap NONE = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888);
    private final LruCache<String, Bitmap> logos = new LruCache<>(200);
    private final ExecutorService net = Executors.newFixedThreadPool(3);

    LivePanel(Activity a, LiveChans ch, boolean bn, Host host) {
        this.a = a;
        this.ch = ch;
        this.host = host;
        this.bn = bn;
        view = new LinearLayout(a) {
            @Override public boolean dispatchTouchEvent(android.view.MotionEvent e) { wake(); return super.dispatchTouchEvent(e); }
            @Override public boolean dispatchGenericMotionEvent(android.view.MotionEvent e) { wake(); return super.dispatchGenericMotionEvent(e); }
            @Override public boolean dispatchKeyEvent(android.view.KeyEvent e) { wake(); return super.dispatchKeyEvent(e); }
        };
        view.setOrientation(LinearLayout.VERTICAL);
        view.setBackgroundColor(0xB8000000);
        view.setClickable(true); // taps between the rows don't reach the picture behind
        view.setVisibility(View.GONE);

        LinearLayout head = new LinearLayout(a);
        head.setGravity(Gravity.CENTER_VERTICAL);
        head.setPadding(dp(8), dp(8), dp(4), dp(8));
        HorizontalScrollView hs = new HorizontalScrollView(a);
        hs.setHorizontalScrollBarEnabled(false);
        LinearLayout tr = new LinearLayout(a);
        tabs = new TextView[ch.tabs.length];
        for (int i = 0; i < tabs.length; i++) {
            final int n = i;
            TextView t = new TextView(a);
            t.setText(ch.tabs[i]);
            t.setTextSize(13);
            t.setTypeface(Typeface.DEFAULT_BOLD);
            t.setPadding(dp(14), dp(8), dp(14), dp(8));
            t.setFocusable(true);
            t.setOnClickListener(v -> { ch.tab = n; paintTabs(); rows.notifyDataSetChanged(); toCurrent(); });
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            lp.rightMargin = dp(6);
            tr.addView(t, lp);
            tabs[i] = t;
        }
        hs.addView(tr);
        head.addView(hs, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        ImageView x = new ImageView(a);
        x.setImageResource(R.drawable.ic_n_back);
        x.setRotation(180);
        x.setPadding(dp(12), dp(12), dp(12), dp(12));
        x.setFocusable(true);
        x.setContentDescription(bn ? "তালিকা বন্ধ করুন" : "Close the list");
        x.setOnClickListener(v -> close());
        head.addView(x, new LinearLayout.LayoutParams(dp(48), dp(48)));
        view.addView(head);

        list = new ListView(a);
        list.setDivider(null);
        list.setCacheColorHint(Color.TRANSPARENT);
        list.setSelector(new ColorDrawable(0x33FFFFFF));
        list.setAdapter(rows);
        list.setOnItemClickListener((p, v, i, id) -> host.pick(ch.at[ch.tab][i]));
        // the remote has no way to the heart in a row: hold OK
        list.setOnItemLongClickListener((p, v, i, id) -> { heart(ch.at[ch.tab][i]); return ch.fav >= 0; });
        view.addView(list, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));
        TextView none = new TextView(a);
        none.setText(bn ? "এখনো কোনো পছন্দের চ্যানেল নেই। অন্য তালিকায় চ্যানেলের পাশের ♥ চাপুন (রিমোটে OK চেপে ধরুন)।"
                : "No favourite channels yet. Press the ♥ beside a channel in another list (on a remote: hold OK).");
        none.setTextColor(0xCCFFFFFF);
        none.setTextSize(14);
        none.setGravity(Gravity.CENTER);
        none.setPadding(dp(24), 0, dp(24), 0);
        view.addView(none, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f));
        list.setEmptyView(none); // shown in the list's place while it is empty
        paintTabs();
    }

    FrameLayout.LayoutParams params() {
        int w = Math.min(dp(320), a.getResources().getDisplayMetrics().widthPixels * 7 / 10);
        return new FrameLayout.LayoutParams(w, ViewGroup.LayoutParams.MATCH_PARENT, Gravity.END);
    }

    boolean open() { return view.getVisibility() == View.VISIBLE; }

    void show() {
        rows.notifyDataSetChanged();
        view.setVisibility(View.VISIBLE);
        view.setTranslationX(dp(320));
        view.animate().translationX(0).setDuration(180).start();
        toCurrent();
        list.requestFocus();
        wake();
    }

    /** nobody touches the list for this long: it goes away by itself (#173) */
    static final int IDLE_MS = 5000;
    private final Runnable idle = this::close;
    private void wake() {
        view.removeCallbacks(idle);
        android.view.accessibility.AccessibilityManager am = (android.view.accessibility.AccessibilityManager) a.getSystemService(android.content.Context.ACCESSIBILITY_SERVICE);
        if (am == null || !am.isTouchExplorationEnabled()) view.postDelayed(idle, IDLE_MS); // a screen reader needs its time
    }

    void close() {
        view.removeCallbacks(idle);
        if (!open()) return;
        view.setVisibility(View.GONE);
        host.closed();
    }

    /** another channel plays: move the mark */
    void moved() {
        rows.notifyDataSetChanged();
        int r = ch.row();
        if (r >= 0 && (r < list.getFirstVisiblePosition() || r > list.getLastVisiblePosition())) toCurrent();
    }

    void destroy() { view.removeCallbacks(idle); net.shutdownNow(); }

    void heart(int c) {
        if (ch.fav < 0) return;
        boolean on = ch.toggleFav(c);
        rows.notifyDataSetChanged();
        host.fav(c, on);
    }

    private void toCurrent() {
        int r = ch.row();
        list.post(() -> list.setSelectionFromTop(Math.max(0, r), r < 0 ? 0 : Math.max(0, list.getHeight() / 2 - dp(30))));
    }

    private void paintTabs() {
        for (int i = 0; i < tabs.length; i++) {
            boolean on = i == ch.tab;
            GradientDrawable g = new GradientDrawable();
            g.setCornerRadius(dp(18));
            g.setColor(on ? Color.WHITE : 0x26FFFFFF);
            tabs[i].setBackground(g);
            tabs[i].setTextColor(on ? 0xFF111111 : 0xE6FFFFFF);
        }
    }

    private final class Rows extends BaseAdapter {
        @Override public int getCount() { return ch.at[ch.tab].length; }
        @Override public Object getItem(int i) { return ch.at[ch.tab][i]; }
        @Override public long getItemId(int i) { return i; }

        @Override public View getView(int i, View old, ViewGroup parent) {
            LinearLayout row = (LinearLayout) old;
            if (row == null) {
                row = new LinearLayout(a);
                row.setGravity(Gravity.CENTER_VERTICAL);
                row.setPadding(dp(12), dp(8), dp(4), dp(8));
                ImageView logo = new ImageView(a);
                logo.setScaleType(ImageView.ScaleType.FIT_CENTER);
                logo.setPadding(dp(4), dp(3), dp(4), dp(3));
                row.addView(logo, new LinearLayout.LayoutParams(dp(64), dp(42)));
                TextView name = new TextView(a);
                name.setTextColor(Color.WHITE);
                name.setTextSize(15);
                name.setMaxLines(2);
                name.setEllipsize(TextUtils.TruncateAt.END);
                name.setPadding(dp(12), 0, 0, 0);
                row.addView(name, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
                ImageView heart = new ImageView(a);
                heart.setPadding(dp(11), dp(11), dp(11), dp(11));
                heart.setFocusable(false); // a focusable child would take the row's own press away
                row.addView(heart, new LinearLayout.LayoutParams(dp(44), dp(44)));
            }
            int c = ch.at[ch.tab][i];
            boolean on = c == ch.cur;
            row.setBackgroundColor(on ? 0xCCE50914 : Color.TRANSPARENT);
            TextView name = (TextView) row.getChildAt(1);
            name.setText(ch.names[c]);
            name.setTypeface(on ? Typeface.DEFAULT_BOLD : Typeface.DEFAULT);
            logo((ImageView) row.getChildAt(0), ch.logos[c]);
            ImageView heart = (ImageView) row.getChildAt(2);
            boolean fav = ch.isFav(c);
            heart.setVisibility(ch.fav < 0 ? View.GONE : View.VISIBLE);
            heart.setImageResource(fav ? R.drawable.ic_n_heart : R.drawable.ic_n_heart_off);
            heart.setColorFilter(fav ? (on ? Color.WHITE : 0xFFF43F5E) : 0x99FFFFFF);
            heart.setContentDescription(fav ? (bn ? "পছন্দ থেকে সরান" : "Remove from Favourites") : (bn ? "পছন্দে যোগ করুন" : "Add to Favourites"));
            heart.setOnClickListener(v -> heart(c));
            return row;
        }
    }

    // ── logos: small, in memory only; a channel without one shows an empty box ──
    private void logo(ImageView v, String url) {
        v.setTag(url);
        Bitmap had = url == null || url.isEmpty() ? NONE : logos.get(url);
        draw(v, had == null ? NONE : had);
        if (had != null || net.isShutdown()) return;
        net.execute(() -> {
            if (!url.equals(v.getTag())) return; // scrolled past already
            Bitmap b = load(url);
            a.runOnUiThread(() -> {
                logos.put(url, b);
                if (url.equals(v.getTag())) draw(v, b);
            });
        });
    }

    private void draw(ImageView v, Bitmap b) {
        GradientDrawable g = new GradientDrawable();
        g.setCornerRadius(dp(8));
        g.setColor(b == NONE ? 0x26FFFFFF : Color.WHITE);
        v.setBackground(g);
        v.setImageBitmap(b == NONE ? null : b);
    }

    private static Bitmap load(String url) {
        if (!url.startsWith("http://") && !url.startsWith("https://")) return NONE;
        HttpURLConnection c = null;
        try {
            c = (HttpURLConnection) new URL(url).openConnection();
            c.setConnectTimeout(5000);
            c.setReadTimeout(5000);
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            try (InputStream in = c.getInputStream()) {
                byte[] buf = new byte[16384];
                int n;
                while ((n = in.read(buf)) > 0) {
                    out.write(buf, 0, n);
                    if (out.size() > 2_000_000) return NONE;
                }
            }
            byte[] d = out.toByteArray();
            BitmapFactory.Options o = new BitmapFactory.Options();
            o.inJustDecodeBounds = true;
            BitmapFactory.decodeByteArray(d, 0, d.length, o);
            o.inJustDecodeBounds = false;
            o.inSampleSize = 1;
            while (o.outWidth / o.inSampleSize > 400 || o.outHeight / o.inSampleSize > 300) o.inSampleSize *= 2;
            Bitmap b = BitmapFactory.decodeByteArray(d, 0, d.length, o);
            return b == null ? NONE : b;
        } catch (Throwable e) {
            return NONE;
        } finally {
            if (c != null) c.disconnect();
        }
    }

    private int dp(int v) { return Math.round(v * a.getResources().getDisplayMetrics().density); }
}
