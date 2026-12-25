package net.janala.app;

import android.app.Activity;
import android.app.Dialog;
import android.content.res.ColorStateList;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.os.Build;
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
 * The player controls for the Android app (both engines, VLC and ExoPlayer), laid out like the
 * Janala PC player:
 *   top:     ←  title  (LIVE)
 *   bottom:  ━━━━━━━━●──────────────────────  (seek bar, full width)
 *            ⟲10  [▶]  10⟳   9:49 / 1:30:06          [1×] [HD 1080p] [Subtitles / Audio] [Fill] [Next ⏭]
 * plus a white loading ring and dark bottom sheets for the menus. English unless the app is in বাংলা.
 * The activity supplies a Host.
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
        /** audio and subtitles have their own buttons (#120) */
        default void audio() { tracks(); }
        default void subtitles() { tracks(); }
        void fill();
        void next();
        /** playback speed menu */
        void speed();
        /** the controls were touched: keep them on screen a while longer */
        void touched();
        /** 🔒 screen lock switched on / off (phones): hide / show the controls */
        void locked(boolean on);
        /** Picture-in-Picture (phones only) */
        void pip();
        /** phones, films / own videos: turn upright ↔ sideways */
        default void rotate() {}
        /** the video's chapters (plan 12): shown only when it has some */
        default void chapters() {}
        /** live TV: the channel before (-1) / after (1), and the channel list at the side (#173) */
        default void channel(int by) {}
        default void channels() {}
        /** "Skip intro" pressed */
        default void skipIntro() {}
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
    private final boolean bn;
    final FrameLayout view;

    // 🔒 screen lock against stray touches (phones). lockLayer sits above everything; while locked a tap
    // shows "Tap to unlock" for 3 s and nothing else reacts.
    boolean locked;
    final FrameLayout lockLayer;
    private LinearLayout unlockPill;
    private final Runnable hideUnlock = () -> { if (unlockPill != null) unlockPill.setVisibility(View.GONE); };
    private final ImageView playBtn;
    private final TextView name, time, qualityBtn, fillBtn, speedBtn, audioBtn, subsBtn;
    private final SeekBar bar;
    private final ProgressBar ring;
    private long lengthMs = 0;
    private boolean dragging = false;

    NextChrome(Activity a, Host host, String title, String qualityLabel, boolean hasNext, boolean live) {
        this(a, host, title, qualityLabel, hasNext, live, false);
    }

    NextChrome(Activity a, Host host, String title, String qualityLabel, boolean hasNext, boolean live, boolean bn) {
        this(a, host, title, qualityLabel, hasNext, live, bn, false);
    }

    /** channels: live TV with a channel list to move through */
    NextChrome(Activity a, Host host, String title, String qualityLabel, boolean hasNext, boolean live, boolean bn, boolean channels) {
        this.a = a;
        this.host = host;
        this.bn = bn;
        view = new FrameLayout(a);
        View shadeTop = new View(a);
        shadeTop.setBackground(new GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, new int[] { 0xCC000000, 0x00000000 }));
        view.addView(shadeTop, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(96), Gravity.TOP));
        View shadeBottom = new View(a);
        shadeBottom.setBackground(new GradientDrawable(GradientDrawable.Orientation.BOTTOM_TOP, new int[] { 0xEE000000, 0x00000000 }));
        view.addView(shadeBottom, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(150), Gravity.BOTTOM));

        // ── top: ← title (LIVE) ──
        LinearLayout top = new LinearLayout(a);
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.setPadding(dp(14), dp(8), dp(16), 0);
        top.addView(icon(R.drawable.ic_n_back, 26, "Back", v -> host.back()));
        name = text(title == null ? "" : title, 18, true);
        name.setSingleLine(true);
        name.setEllipsize(TextUtils.TruncateAt.END);
        name.setPadding(dp(8), 0, dp(8), 0);
        top.addView(name, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        boolean tv = (a.getResources().getConfiguration().uiMode & Configuration.UI_MODE_TYPE_MASK) == Configuration.UI_MODE_TYPE_TELEVISION
            || a.getPackageManager().hasSystemFeature("android.software.leanback");
        if (!tv) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                    && a.getPackageManager().hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)) {
                ImageView pipBtn = icon(R.drawable.ic_p_pip, 24, "Picture-in-picture", v -> host.pip());
                pipBtn.setPadding(dp(8), dp(8), dp(8), dp(8));
                top.addView(pipBtn);
            }
            if (!live) {
                ImageView rotBtn = icon(R.drawable.ic_p_rotate, 24, L("ঘোরান", "Rotate"), v -> { host.rotate(); host.touched(); });
                rotBtn.setPadding(dp(8), dp(8), dp(8), dp(8));
                top.addView(rotBtn);
            }
            ImageView lockBtn = icon(R.drawable.ic_p_lock, 24, "Lock screen", v -> lock());
            lockBtn.setPadding(dp(8), dp(8), dp(8), dp(8));
            top.addView(lockBtn);
        }
        if (live) {
            TextView l = text("LIVE", 12, true);
            l.setPadding(dp(8), dp(2), dp(8), dp(2));
            l.setBackground(round(BRAND, dp(6)));
            top.addView(l);
        }
        view.addView(top, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.TOP));

        lockLayer = new FrameLayout(a);
        unlockPill = new LinearLayout(a);
        unlockPill.setGravity(Gravity.CENTER_VERTICAL);
        unlockPill.setPadding(dp(20), dp(12), dp(22), dp(12));
        unlockPill.setBackground(round(0xCC000000, dp(26)));
        ImageView ul = new ImageView(a);
        ul.setImageResource(R.drawable.ic_p_unlock);
        ul.setColorFilter(Color.WHITE);
        unlockPill.addView(ul, new LinearLayout.LayoutParams(dp(22), dp(22)));
        TextView ut = text("Tap to unlock", 15, true);
        ut.setPadding(dp(10), 0, 0, 0);
        unlockPill.addView(ut);
        unlockPill.setContentDescription("Unlock screen");
        unlockPill.setOnClickListener(v -> unlock());
        unlockPill.setVisibility(View.GONE);
        FrameLayout.LayoutParams pl = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
        pl.bottomMargin = dp(56);
        lockLayer.addView(unlockPill, pl);

        // ── bottom: seek bar, then the control row ──
        LinearLayout bottom = new LinearLayout(a);
        bottom.setOrientation(LinearLayout.VERTICAL);
        bottom.setPadding(dp(14), 0, dp(14), dp(12));
        bar = new SeekBar(a);
        bar.setMax(1000);
        bar.setPadding(dp(8), dp(10), dp(8), dp(10));
        bar.setProgressTintList(ColorStateList.valueOf(BRAND));
        bar.setProgressBackgroundTintList(ColorStateList.valueOf(0x40FFFFFF));
        bar.setSecondaryProgressTintList(ColorStateList.valueOf(0x40FFFFFF));
        GradientDrawable thumb = new GradientDrawable();
        thumb.setShape(GradientDrawable.OVAL);
        thumb.setColor(Color.WHITE);
        thumb.setSize(dp(14), dp(14));
        bar.setThumb(thumb);
        bar.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar s, int p, boolean user) {
                if (user && lengthMs > 0) time.setText(fmt(lengthMs * p / 1000) + " / " + fmt(lengthMs));
            }
            @Override public void onStartTrackingTouch(SeekBar s) { dragging = true; host.touched(); }
            @Override public void onStopTrackingTouch(SeekBar s) {
                dragging = false;
                if (lengthMs > 0) host.seekTo(lengthMs * s.getProgress() / 1000);
                host.touched();
            }
        });
        // phones: the option buttons get a line of their own above the seek bar and wrap when it is full, so
        // "Fit" and "Next" are never pushed off the right edge (#120). TV / big tablets keep one line.
        ViewGroup opts = null;
        if (!tv && !live && a.getResources().getConfiguration().smallestScreenWidthDp < 720) {
            opts = new WrapRow(a, dp(6));
            opts.setPadding(0, 0, 0, dp(2));
            bottom.addView(opts, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
            shadeBottom.getLayoutParams().height = dp(230);
        }
        if (!live) bottom.addView(bar, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        LinearLayout row = new LinearLayout(a);
        row.setGravity(Gravity.CENTER_VERTICAL);
        if (!live) row.addView(icon(R.drawable.ic_n_replay10, 24, "Back 10 seconds", v -> host.skip(-10)));
        if (channels) {
            ImageView prev = icon(R.drawable.ic_n_next, 24, L("আগের চ্যানেল", "Previous channel"), v -> host.channel(-1));
            prev.setRotation(180);
            row.addView(prev);
        }
        // the play button: a white rounded square with a dark icon, like the PC player
        playBtn = new ImageView(a);
        playBtn.setImageResource(R.drawable.ic_n_play);
        playBtn.setImageTintList(ColorStateList.valueOf(0xFF111111));
        int pp = dp(10);
        playBtn.setPadding(pp, pp, pp, pp);
        StateListDrawable pb = new StateListDrawable();
        GradientDrawable pbOn = round(Color.WHITE, dp(12));
        pbOn.setStroke(dp(3), BRAND);
        pb.addState(new int[] { android.R.attr.state_focused }, pbOn);
        pb.addState(new int[] {}, round(Color.WHITE, dp(12)));
        playBtn.setBackground(pb);
        playBtn.setFocusable(true);
        playBtn.setContentDescription("Play / Pause");
        playBtn.setOnClickListener(v -> host.playPause());
        LinearLayout.LayoutParams plp = new LinearLayout.LayoutParams(dp(48), dp(48));
        plp.setMargins(dp(6), 0, dp(6), 0);
        row.addView(playBtn, plp);
        if (!live) row.addView(icon(R.drawable.ic_n_forward10, 24, "Forward 10 seconds", v -> host.skip(10)));
        if (channels) row.addView(icon(R.drawable.ic_n_next, 24, L("পরের চ্যানেল", "Next channel"), v -> host.channel(1)));
        time = text(live ? "" : "0:00", 14, false);
        time.setTextColor(0xE6FFFFFF);
        time.setPadding(dp(10), 0, dp(6), 0);
        // the time takes what the buttons leave free (a long chapter name is cut, never the buttons)
        time.setSingleLine(true);
        time.setEllipsize(TextUtils.TruncateAt.END);
        row.addView(time, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        if (opts == null) opts = row;
        speedBtn = live ? null : pill(0, "1×", "Speed", v -> host.speed());
        if (speedBtn != null) opts.addView(speedBtn);
        qualityBtn = live ? null : pill(R.drawable.ic_n_hd, qualityLabel == null || qualityLabel.isEmpty() ? "Quality" : qualityLabel, "Quality", v -> host.quality());
        if (qualityBtn != null) opts.addView(qualityBtn);
        // the most used button of live TV: at the right edge under the thumb (#173); on a TV next to ⏭, fewest presses away
        TextView list = channels ? pill(R.drawable.ic_n_list, L("চ্যানেল", "Channels"), "Channel list", v -> host.channels()) : null;
        if (list != null && tv) opts.addView(list);
        audioBtn = pill(R.drawable.ic_n_audio, L("অডিও", "Audio"), "Audio", v -> host.audio());
        subsBtn = pill(R.drawable.ic_n_subs, L("সাবটাইটেল", "Subtitles"), "Subtitles", v -> host.subtitles());
        opts.addView(audioBtn);
        opts.addView(subsBtn);
        if (live) setLiveTracks(false, false); // most channels have nothing to choose (#173); see JanalaVlcActivity.trackButtons
        chaptersBtn = pill(0, L("চ্যাপ্টার", "Chapters"), "Chapters", v -> host.chapters());
        chaptersBtn.setVisibility(View.GONE); // only for videos with chapters
        opts.addView(chaptersBtn);
        fillBtn = pill(R.drawable.ic_n_fill, "Fit", "Picture size: Fit, Crop, Stretch, 16:9, 4:3, 100%", v -> host.fill());
        opts.addView(fillBtn);
        if (hasNext) opts.addView(pill(R.drawable.ic_n_next, L("পরের পর্ব", "Next"), "Next episode", v -> host.next()));
        if (list != null && !tv) opts.addView(list);
        bottom.addView(row, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT));
        view.addView(bottom, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM));

        ring = new ProgressBar(a);
        ring.setIndeterminate(true);
        ring.setIndeterminateTintList(ColorStateList.valueOf(Color.WHITE));
        ring.setVisibility(View.GONE);
    }

    private String L(String bnText, String en) { return bn ? bnText : en; }

    /** live TV: Audio only when there is a choice, Subtitles only when the channel has some */
    void setLiveTracks(boolean audio, boolean subs) {
        // the remote stands on a button that goes away: on to Play, or Android would jump to the first button of the screen
        if (!audio && audioBtn.hasFocus() || !subs && subsBtn.hasFocus()) playBtn.requestFocus();
        audioBtn.setVisibility(audio ? View.VISIBLE : View.GONE);
        subsBtn.setVisibility(subs ? View.VISIBLE : View.GONE);
    }

    boolean audioShown() { return audioBtn.getVisibility() == View.VISIBLE; }
    boolean subsShown() { return subsBtn.getVisibility() == View.VISIBLE; }
    View audioButton() { return audioBtn; }

    // ── chapters + Skip intro (plan 12) ──
    private TextView chaptersBtn;
    private long[] marks = new long[0];

    /** "Skip intro": the player adds it to its own root, so it shows while these controls are hidden */
    TextView makeSkipIntro() {
        TextView t = pill(0, L("ইন্ট্রো বাদ দিন ⏭", "Skip intro ⏭"), "Skip intro", v -> host.skipIntro());
        t.setTextSize(16);
        t.setVisibility(View.GONE);
        return t;
    }

    /** chapter starts known: the Chapters button and small marks on the seek bar (two or more chapters) */
    void setChapters(long[] startsMs, long lenMs) {
        marks = startsMs == null ? new long[0] : startsMs;
        if (lenMs > 0) lengthMs = lenMs;
        boolean show = marks.length >= 2;
        chaptersBtn.setVisibility(show ? View.VISIBLE : View.GONE);
        if (show && !ticksSet) {
            ticksSet = true;
            android.graphics.drawable.Drawable ticks = new android.graphics.drawable.Drawable() {
                private final android.graphics.Paint p = new android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG);
                @Override public void draw(android.graphics.Canvas c) {
                    if (lengthMs <= 0 || marks.length < 2) return;
                    p.setColor(0xCCFFFFFF);
                    android.graphics.Rect b = getBounds();
                    float l = b.left + bar.getPaddingLeft(), w = b.width() - bar.getPaddingLeft() - bar.getPaddingRight();
                    float cy = b.exactCenterY(), r = dp(2);
                    for (long m : marks) if (m > 0 && m < lengthMs) c.drawRect(l + w * m / lengthMs - r / 2, cy - r * 2, l + w * m / lengthMs + r / 2, cy + r * 2, p);
                }
                @Override public void setAlpha(int a) { }
                @Override public void setColorFilter(android.graphics.ColorFilter f) { }
                @Override public int getOpacity() { return android.graphics.PixelFormat.TRANSLUCENT; }
            };
            android.graphics.drawable.Drawable old = bar.getBackground();
            bar.setBackground(old == null ? ticks : new android.graphics.drawable.LayerDrawable(new android.graphics.drawable.Drawable[] { old, ticks }));
        }
        bar.invalidate();
    }
    private boolean ticksSet = false;
    /** the chapter playing now, shown next to the time like YouTube ("" = none) */
    private String chapterName = "";
    void setChapterName(String n) { chapterName = n == null ? "" : (n.length() > 28 ? n.substring(0, 27) + "…" : n); }

    /** the loading ring sits on the video, outside the controls, so it shows while they are hidden */
    ProgressBar ring() { return ring; }

    View playButton() { return playBtn; }

    void setTitle(String title) { name.setText(title); }

    void setPlaying(boolean playing) {
        playBtn.setImageResource(playing ? R.drawable.ic_n_pause : R.drawable.ic_n_play);
    }

    void setBuffering(boolean on) {
        ring.setVisibility(on ? View.VISIBLE : View.GONE);
    }

    void lock() {
        locked = true;
        host.locked(true);
    }

    void unlock() {
        locked = false;
        lockLayer.removeCallbacks(hideUnlock);
        unlockPill.setVisibility(View.GONE);
        host.locked(false);
    }

    /** while locked: a tap / Back shows the unlock button for 3 s */
    void showUnlock() {
        unlockPill.setVisibility(View.VISIBLE);
        lockLayer.removeCallbacks(hideUnlock);
        lockLayer.postDelayed(hideUnlock, 3000);
    }

    void setFilled(boolean filled) { setScaleMode(filled ? "Crop" : "Fit", filled); }

    /** The button shows the current picture mode (Fit / Crop / Stretch / 16:9 / 4:3 / 100%); tap for the next one. */
    void setScaleMode(String name, boolean fills) {
        fillBtn.setText(name);
        setIcon(fillBtn, fills ? R.drawable.ic_n_fit : R.drawable.ic_n_fill);
    }

    void setSpeed(float rate) {
        if (speedBtn != null) speedBtn.setText((rate == Math.rint(rate) ? String.valueOf((int) rate) : String.valueOf(rate)) + "×");
    }

    void setTime(long nowMs, long lenMs) {
        if (lenMs > 0) lengthMs = lenMs;
        if (!dragging) {
            time.setText((lengthMs > 0 ? fmt(nowMs) + " / " + fmt(lengthMs) : fmt(nowMs)) + (chapterName.isEmpty() || a.getResources().getConfiguration().screenWidthDp < 600 ? "" : "  ·  " + chapterName));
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

    /** a dark rounded "pill" with an icon and a word, like the PC player's buttons */
    private TextView pill(int iconRes, String label, String desc, View.OnClickListener l) {
        TextView t = text(label, 14, true);
        t.setGravity(Gravity.CENTER_VERTICAL);
        t.setSingleLine(true);
        if (iconRes != 0) setIcon(t, iconRes);
        t.setCompoundDrawablePadding(dp(6));
        t.setPadding(dp(12), dp(9), dp(14), dp(9));
        StateListDrawable sl = new StateListDrawable();
        GradientDrawable on = round(0x40FFFFFF, dp(12));
        on.setStroke(dp(2), Color.WHITE);
        sl.addState(new int[] { android.R.attr.state_focused }, on);
        sl.addState(new int[] { android.R.attr.state_pressed }, round(0x40FFFFFF, dp(12)));
        sl.addState(new int[] {}, round(0x26FFFFFF, dp(12)));
        t.setBackground(sl);
        t.setFocusable(true);
        t.setClickable(true);
        t.setContentDescription(desc);
        t.setOnClickListener(l);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.leftMargin = dp(6);
        t.setLayoutParams(lp);
        return t;
    }

    private void setIcon(TextView t, int res) {
        android.graphics.drawable.Drawable d = a.getDrawable(res);
        if (d != null) d.setBounds(0, 0, dp(18), dp(18));
        t.setCompoundDrawablesRelative(d, null, null, null);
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
