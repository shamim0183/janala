package net.janala.app;

import android.app.Activity;
import android.app.Dialog;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.StateListDrawable;
import android.text.TextUtils;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.TextView;

import java.util.List;

/**
 * The player controls of Janala Next, rebuilt for the Android app so both of its engines (VLC and
 * ExoPlayer) look and work the same as Next:
 *   top:    ←  title  ·  [HD 1080p]  [audio & subtitles]  [fill screen]
 *   middle: (⟲10)  ( ▶ )  (10⟳)  — see-through round buttons
 *   bottom: 0:00 ━━━━●──── 1:52:10  [⏭ Next]
 * plus a white loading ring and dark bottom sheets for the menus. The activity supplies a Host.
 */
final class NextChrome {
    static final int BRAND = 0xFFE50914;

    interface Host {
        void back();
        void playPause();
        void skip(int seconds);
        void seekTo(long ms);
        void quality();
        void tracks();
        void fill();
        void next();
        /** the controls were touched: keep them on screen a while longer */
        void touched();
    }

    interface Pick { void run(int which); }

    /** one row of a bottom sheet: a section header (not tappable) or a choice */
    static final class Row {
        final String text;
        final boolean header, on;
        final Runnable action;
        Row(String text, boolean header, boolean on, Runnable action) { this.text = text; this.header = header; this.on = on; this.action = action; }
        static Row header(String t) { return new Row(t, true, false, null); }
        static Row item(String t, boolean on, Runnable a) { return new Row(t, false, on, a); }
    }

    private final Activity a;
    private final Host host;
    final FrameLayout view;
    private final ImageView playBtn, fillBtn;
    private final TextView timeNow, timeLen, qualityBtn;
    private final SeekBar bar;
    private final ProgressBar ring;
    private final View rew, fwd;
    private long lengthMs = 0;
    private boolean dragging = false;

    NextChrome(Activity a, Host host, String title, String qualityLabel, boolean hasNext, boolean live) {
        this.a = a;
        this.host = host;
        view = new FrameLayout(a);
        // dark at the top and bottom, clear in the middle (like Next)
        View shadeTop = new View(a);
        shadeTop.setBackground(new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[] { 0xDD000000, 0x00000000 }));
        view.addView(shadeTop, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(120), Gravity.TOP));
        View shadeBottom = new View(a);
        shadeBottom.setBackground(new GradientDrawable(GradientDrawable.Orientation.BOTTOM_TOP, new int[] { 0xDD000000, 0x00000000 }));
        view.addView(shadeBottom, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(130), Gravity.BOTTOM));

        // ── top row ──
        LinearLayout top = new LinearLayout(a);
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.setPadding(dp(16), dp(10), dp(16), 0);
        top.addView(icon(R.drawable.ic_n_back, 26, "Back", v -> host.back()));
        TextView name = text(title == null ? "" : title, 17, true);
        name.setSingleLine(true);
        name.setEllipsize(TextUtils.TruncateAt.END);
        name.setPadding(dp(8), 0, dp(8), 0);
        top.addView(name, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        if (live) {
            TextView l = text("LIVE", 12, true);
            l.setPadding(dp(8), dp(2), dp(8), dp(2));
            l.setBackground(round(BRAND, dp(6)));
            top.addView(l);
            qualityBtn = null;
        } else {
            qualityBtn = text(qualityLabel == null || qualityLabel.isEmpty() ? "Quality" : qualityLabel, 15, true);
            android.graphics.drawable.Drawable d = a.getDrawable(R.drawable.ic_n_hd);
            if (d != null) d.setBounds(0, 0, dp(22), dp(22));
            qualityBtn.setCompoundDrawablesRelative(d, null, null, null);
            qualityBtn.setCompoundDrawablePadding(dp(8));
            qualityBtn.setGravity(Gravity.CENTER_VERTICAL);
            qualityBtn.setPadding(dp(10), dp(10), dp(12), dp(10));
            qualityBtn.setBackground(focusBg(false));
            qualityBtn.setFocusable(true);
            qualityBtn.setContentDescription("Quality");
            qualityBtn.setOnClickListener(v -> host.quality());
            top.addView(qualityBtn);
        }
        top.addView(icon(R.drawable.ic_n_subs, 24, "Audio & subtitles", v -> host.tracks()));
        fillBtn = icon(R.drawable.ic_n_fit, 24, "Fill screen", v -> host.fill());
        top.addView(fillBtn);
        view.addView(top, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.TOP));

        // ── middle: ⟲10 ▶ 10⟳ ──
        LinearLayout mid = new LinearLayout(a);
        mid.setGravity(Gravity.CENTER);
        rew = round(R.drawable.ic_n_replay10, 34, "Back 10 seconds", v -> host.skip(-10));
        playBtn = round(R.drawable.ic_n_play, 54, "Play / Pause", v -> host.playPause());
        fwd = round(R.drawable.ic_n_forward10, 34, "Forward 10 seconds", v -> host.skip(10));
        if (!live) mid.addView(rew);
        mid.addView(playBtn);
        if (!live) mid.addView(fwd);
        ((LinearLayout.LayoutParams) playBtn.getLayoutParams()).setMargins(dp(36), 0, dp(36), 0);
        view.addView(mid, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER));

        // ── bottom: time ━━●── length  ⏭ Next ──
        LinearLayout bottom = new LinearLayout(a);
        bottom.setGravity(Gravity.CENTER_VERTICAL);
        bottom.setPadding(dp(24), 0, dp(20), dp(14));
        timeNow = text("0:00", 13, false);
        timeLen = text("", 13, false);
        timeLen.setTextColor(0xB3FFFFFF);
        bar = new SeekBar(a);
        bar.setMax(1000);
        bar.setPadding(dp(16), dp(12), dp(16), dp(12));
        bar.setProgressTintList(ColorStateList.valueOf(BRAND));
        bar.setProgressBackgroundTintList(ColorStateList.valueOf(0x3DFFFFFF));
        bar.setSecondaryProgressTintList(ColorStateList.valueOf(0x3DFFFFFF));
        GradientDrawable thumb = new GradientDrawable();
        thumb.setShape(GradientDrawable.OVAL);
        thumb.setColor(BRAND);
        thumb.setSize(dp(16), dp(16));
        bar.setThumb(thumb);
        bar.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar s, int p, boolean user) {
                if (user && lengthMs > 0) timeNow.setText(fmt(lengthMs * p / 1000));
            }
            @Override public void onStartTrackingTouch(SeekBar s) { dragging = true; host.touched(); }
            @Override public void onStopTrackingTouch(SeekBar s) {
                dragging = false;
                if (lengthMs > 0) host.seekTo(lengthMs * s.getProgress() / 1000);
                host.touched();
            }
        });
        bottom.addView(timeNow);
        bottom.addView(bar, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        bottom.addView(timeLen);
        if (hasNext) {
            TextView n = text("Next", 15, false);
            android.graphics.drawable.Drawable d = a.getDrawable(R.drawable.ic_n_next);
            if (d != null) d.setBounds(0, 0, dp(22), dp(22));
            n.setCompoundDrawablesRelative(d, null, null, null);
            n.setCompoundDrawablePadding(dp(6));
            n.setGravity(Gravity.CENTER_VERTICAL);
            n.setPadding(dp(10), dp(8), dp(10), dp(8));
            n.setBackground(focusBg(false));
            n.setFocusable(true);
            n.setOnClickListener(v -> host.next());
            LinearLayout.LayoutParams nlp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            nlp.leftMargin = dp(8);
            bottom.addView(n, nlp);
        }
        if (!live) view.addView(bottom, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM));

        ring = new ProgressBar(a);
        ring.setIndeterminate(true);
        ring.setIndeterminateTintList(ColorStateList.valueOf(Color.WHITE));
        ring.setVisibility(View.GONE);
    }

    /** the loading ring sits on the video, outside the controls, so it shows while they are hidden */
    ProgressBar ring() { return ring; }

    View playButton() { return playBtn; }

    void setPlaying(boolean playing) {
        playBtn.setImageResource(playing ? R.drawable.ic_n_pause : R.drawable.ic_n_play);
    }

    void setBuffering(boolean on) {
        ring.setVisibility(on ? View.VISIBLE : View.GONE);
        playBtn.setVisibility(on ? View.INVISIBLE : View.VISIBLE);
    }

    void setFilled(boolean filled) {
        fillBtn.setImageResource(filled ? R.drawable.ic_n_fill : R.drawable.ic_n_fit);
    }

    void setTime(long nowMs, long lenMs) {
        if (lenMs > 0 && lenMs != lengthMs) {
            lengthMs = lenMs;
            timeLen.setText(fmt(lenMs));
        }
        if (!dragging) {
            timeNow.setText(fmt(nowMs));
            if (lengthMs > 0) bar.setProgress((int) (1000L * nowMs / lengthMs));
        }
    }

    boolean dragging() { return dragging; }

    // ── a dark bottom sheet like Next's menus ──
    void sheet(String title, List<Row> rows) {
        host.touched();
        Dialog d = new Dialog(a);
        d.requestWindowFeature(Window.FEATURE_NO_TITLE);
        LinearLayout col = new LinearLayout(a);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setPadding(0, dp(10), 0, dp(14));
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(0xFF16161F);
        bg.setCornerRadii(new float[] { dp(22), dp(22), dp(22), dp(22), 0, 0, 0, 0 });
        col.setBackground(bg);
        View grip = new View(a);
        grip.setBackground(round(0x40FFFFFF, dp(3)));
        LinearLayout.LayoutParams glp = new LinearLayout.LayoutParams(dp(40), dp(5));
        glp.gravity = Gravity.CENTER_HORIZONTAL;
        glp.bottomMargin = dp(8);
        col.addView(grip, glp);
        TextView h = text(title, 17, true);
        h.setPadding(dp(22), dp(6), dp(22), dp(8));
        col.addView(h);
        LinearLayout list = new LinearLayout(a);
        list.setOrientation(LinearLayout.VERTICAL);
        View first = null;
        for (Row r : rows) {
            if (r.header) {
                TextView t = text(r.text.toUpperCase(java.util.Locale.ROOT), 12, true);
                t.setTextColor(0x8CFFFFFF);
                t.setLetterSpacing(0.08f);
                t.setPadding(dp(22), dp(14), dp(22), dp(6));
                list.addView(t);
                continue;
            }
            LinearLayout item = new LinearLayout(a);
            item.setGravity(Gravity.CENTER_VERTICAL);
            item.setPadding(dp(22), dp(13), dp(22), dp(13));
            item.setBackground(focusBg(false));
            item.setFocusable(true);
            item.setClickable(true);
            TextView t = text(r.text, 15, r.on);
            t.setTextColor(r.on ? Color.WHITE : 0xD9FFFFFF);
            item.addView(t, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
            if (r.on) {
                ImageView c = new ImageView(a);
                c.setImageResource(R.drawable.ic_n_check);
                c.setImageTintList(ColorStateList.valueOf(BRAND));
                item.addView(c, new LinearLayout.LayoutParams(dp(22), dp(22)));
            }
            final Runnable act = r.action;
            item.setOnClickListener(v -> { d.dismiss(); if (act != null) act.run(); host.touched(); });
            list.addView(item);
            if (first == null || r.on) first = item;
        }
        ScrollView sc = new ScrollView(a);
        sc.addView(list);
        col.addView(sc, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        d.setContentView(col);
        Window w = d.getWindow();
        if (w != null) {
            w.setBackgroundDrawable(new ColorDrawable(Color.TRANSPARENT));
            w.setGravity(Gravity.BOTTOM);
            int sw = a.getResources().getDisplayMetrics().widthPixels;
            w.setLayout(Math.min(sw, dp(560)), ViewGroup.LayoutParams.WRAP_CONTENT);
            WindowManager.LayoutParams lp = w.getAttributes();
            lp.dimAmount = 0.5f;
            w.setAttributes(lp);
            w.addFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND);
            // keep the video full screen while the sheet is open
            w.getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
        }
        d.setOnDismissListener(x -> host.touched());
        d.show();
        if (first != null) first.requestFocus(); // TV remote starts on the current choice
    }

    /** a simple list sheet: labels, the current one ticked */
    void pick(String title, String[] labels, int current, Pick p) {
        java.util.ArrayList<Row> rows = new java.util.ArrayList<>();
        for (int i = 0; i < labels.length; i++) {
            final int w = i;
            rows.add(Row.item(labels[i], i == current, () -> p.run(w)));
        }
        sheet(title, rows);
    }

    // ── helpers ──
    static String fmt(long ms) {
        long s = Math.max(0, ms / 1000);
        long h = s / 3600, m = (s % 3600) / 60, ss = s % 60;
        return h > 0 ? String.format(java.util.Locale.US, "%d:%02d:%02d", h, m, ss) : String.format(java.util.Locale.US, "%d:%02d", m, ss);
    }

    private int dp(int v) { return Math.round(v * a.getResources().getDisplayMetrics().density); }

    private TextView text(String s, int sp, boolean bold) {
        TextView t = new TextView(a);
        t.setText(s);
        t.setTextColor(Color.WHITE);
        t.setTextSize(sp);
        if (bold) t.setTypeface(Typeface.DEFAULT_BOLD);
        return t;
    }

    private static GradientDrawable round(int color, float r) {
        GradientDrawable g = new GradientDrawable();
        g.setColor(color);
        g.setCornerRadius(r);
        return g;
    }

    /** white ring when a TV remote focuses a control, nothing otherwise */
    private StateListDrawable focusBg(boolean oval) {
        StateListDrawable sl = new StateListDrawable();
        GradientDrawable f = new GradientDrawable();
        if (oval) f.setShape(GradientDrawable.OVAL); else f.setCornerRadius(dp(12));
        f.setColor(0x33FFFFFF);
        f.setStroke(dp(2), Color.WHITE);
        sl.addState(new int[] { android.R.attr.state_focused }, f);
        sl.addState(new int[] {}, new ColorDrawable(Color.TRANSPARENT));
        return sl;
    }

    /** plain icon button (top row) */
    private ImageView icon(int res, int sizeDp, String desc, View.OnClickListener l) {
        ImageView v = new ImageView(a);
        v.setImageResource(res);
        int pad = dp(12);
        v.setPadding(pad, pad, pad, pad);
        v.setBackground(focusBg(true));
        v.setFocusable(true);
        v.setContentDescription(desc);
        v.setOnClickListener(l);
        v.setLayoutParams(new LinearLayout.LayoutParams(dp(sizeDp) + 2 * pad, dp(sizeDp) + 2 * pad));
        return v;
    }

    /** see-through round button (middle row): icon size + 10 dp padding, like Next's _Round */
    private ImageView round(int res, int iconDp, String desc, View.OnClickListener l) {
        ImageView v = new ImageView(a);
        v.setImageResource(res);
        int pad = dp(10);
        v.setPadding(pad, pad, pad, pad);
        StateListDrawable sl = new StateListDrawable();
        GradientDrawable on = new GradientDrawable();
        on.setShape(GradientDrawable.OVAL);
        on.setColor(0x80000000);
        on.setStroke(dp(2), Color.WHITE);
        GradientDrawable off = new GradientDrawable();
        off.setShape(GradientDrawable.OVAL);
        off.setColor(0x59000000);
        sl.addState(new int[] { android.R.attr.state_focused }, on);
        sl.addState(new int[] {}, off);
        v.setBackground(sl);
        v.setFocusable(true);
        v.setContentDescription(desc);
        v.setOnClickListener(l);
        v.setLayoutParams(new LinearLayout.LayoutParams(dp(iconDp) + 2 * pad, dp(iconDp) + 2 * pad));
        return v;
    }
}
