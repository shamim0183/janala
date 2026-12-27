package net.janala.app;

import android.app.Activity;
import android.app.PictureInPictureParams;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.media.AudioManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.util.Rational;
import android.os.Handler;
import android.os.Looper;
import android.view.GestureDetector;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.TextView;
import android.widget.Toast;
import android.os.ParcelFileDescriptor;
import android.content.pm.ActivityInfo;
import android.media.MediaMetadataRetriever;

import org.json.JSONArray;
import org.json.JSONObject;
import org.videolan.libvlc.LibVLC;
import org.videolan.libvlc.Media;
import org.videolan.libvlc.MediaPlayer;
import org.videolan.libvlc.interfaces.IMedia;
import org.videolan.libvlc.util.VLCVideoLayout;

import java.util.ArrayList;
import java.util.List;

/**
 * Janala's player on Android phones and TVs, built on VLC's engine (libVLC): plays almost every file
 * (MKV, HEVC, AVI, AC3/DTS …) and can seek even in MKVs without an index. The controls are the same as
 * Janala Next's (NextChrome). Gestures: drag sideways = seek, right side up/down = volume, left side =
 * brightness, double-tap sides = ±10 s. If VLC can't open a file at all, ExoPlayer gets it (same result).
 */
public class JanalaVlcActivity extends Activity implements NextChrome.Host, PlayerSlot.Player {
    private LibVLC vlc;
    private MediaPlayer mp;
    private VLCVideoLayout videoLayout;
    private AudioManager audio;
    private final Handler ui = new Handler(Looper.getMainLooper());

    NextChrome chrome;
    private TextView hud;
    private boolean hasNext = false, filled = false;
    private String[] qualities = new String[0];
    private int qualityCur = 0;
    private String lang = "en";
    private long lengthMs = 0, startMs = 0;
    long lastTimeMs = 0;
    /** films and episodes only */
    private LastSpot spot;
    /** a phone call pauses the video */
    private SoundFocus sound;
    private boolean started = false, handedOver = false;
    String url;
    private String title, subsJson, videoKey;
    /** live TV: no own subtitle file */
    private boolean isLive;
    /** the file picker is open for the viewer's own subtitle (#91): no PiP meanwhile, play again after */
    private boolean picking = false, playAfterPick = false;
    /** #16: the viewer's language order / blocked languages; the own subtitle file (#91) wins over them */
    private String[] audioOrder = new String[0], audioBlock = new String[0], subOrder = new String[0], subBlock = new String[0];
    private boolean mineOn = false;
    /** a picked file's descriptor (content://), closed when the player closes */
    private ParcelFileDescriptor localFd;

    // gestures
    private int mode = 0; // 0 none, 1 seek, 2 volume, 3 brightness
    private long seekStart, seekTo;
    private float startLevel;
    private int skipSecs = 0;

    private final Runnable hideHud = () -> hud.setVisibility(View.GONE);
    private final Runnable hideControls = () -> setControls(false);
    private final Runnable resetSkip = () -> skipSecs = 0;

    // VLC reports "buffering" all through normal playback (tiny cache refills). Only a real stall —
    // the picture stops moving for 1.5 s — shows the loading ring; it goes as soon as time moves again.
    private boolean bufPending = false, bufShown = false;
    private long bufAt = -1;
    private final Runnable stall = () -> {
        bufPending = false;
        if (mp != null && mp.isPlaying() && lastTimeMs == bufAt) { bufShown = true; ring(true); }
    };

    // live TV: a copy that never starts (8 s, 12 s where the player can't ask the page), stops for 10 s, or stops 4 times in a minute is bad: the same channel from
    // the next server plays in the same open player (liveFailed). Same numbers as packages/core/src/stall.ts.
    private boolean liveAlt = false, liveMoved = false;
    private long liveSince = 0, liveTime = -1, liveFrom = 0;
    private int liveDrawn = -1;
    /** the page has no better copy for a stuttering picture: leave it, only a picture that stands still counts */
    private boolean slowOk = false;
    private final java.util.ArrayDeque<Long> liveStops = new java.util.ArrayDeque<>();
    private final Runnable liveWatch = new Runnable() {
        @Override public void run() {
            if (mp == null || isFinishing() || handedOver || isDown) return;
            long now = android.os.SystemClock.elapsedRealtime();
            // some channels send a clock that stands still while the picture is fine: new pictures count as moving too
            int drawn = -1;
            try { drawn = drawnPictures(); } catch (Throwable ignored) { }
            boolean pictures = drawn > 0 && liveDrawn >= 0 && drawn != liveDrawn;
            liveDrawn = drawn;
            if (away) {
                if (liveSince != 0) liveSince = now; // nobody watches: doesn't count
            } else if (started && !mp.isPlaying()) {
                if (liveSince != 0) liveSince = now; // paused by the viewer: doesn't count
            } else if (started && (lastTimeMs > 0 && lastTimeMs != liveTime || pictures)) {
                if (!liveMoved) liveFrom = now;
                // a short wait for the next piece of the stream is normal, a stop counts from 2 s on
                if (liveMoved && liveSince != 0 && now - liveSince >= 2000) liveStops.add(now);
                liveMoved = true;
                liveSince = 0;
            } else if (liveSince == 0) {
                liveSince = now;
            }
            liveTime = lastTimeMs;
            while (!liveStops.isEmpty() && now - liveStops.peek() > 60_000) liveStops.poll();
            // the only copy gets longer to start: there is nothing else to try
            if (liveSince != 0 && now - liveSince >= (liveMoved ? 10_000 : !liveAlt ? 20_000 : inPlace() ? 8_000 : 12_000)) {
                liveFailed("stall");
                return;
            }
            if (liveStops.size() >= 4 && liveAlt && !slowOk) {
                liveFailed("slow");
                return;
            }
            ui.postDelayed(this, 1000);
        }
    };

    private void ring(boolean on) {
        if (Looper.myLooper() != Looper.getMainLooper()) { ui.post(() -> ring(on)); return; }
        if (chrome != null) chrome.setBuffering(on);
    }

    private void clearBuffering() {
        ui.removeCallbacks(stall);
        bufPending = false;
        if (bufShown) { bufShown = false; ring(false); }
    }

    // ── live TV: other channels without leaving the player (#173) ──
    static java.lang.ref.WeakReference<JanalaVlcActivity> front = new java.lang.ref.WeakReference<>(null);
    private LiveChans chans;
    LivePanel panel;
    /** counts the channel changes; an answer for an earlier one is dropped */
    private int tuneN = 0;
    /** waiting for the new channel's address: what happens to the old one no longer matters */
    private boolean tuning = false;
    /** the page was asked for an address and hasn't answered yet */
    private boolean asked = false;
    /** no copy of this channel plays: a message instead of the picture, the player stays open */
    boolean isDown = false;
    private String failWhy = "";
    private TextView downMsg;
    /** hidden (another app, screen off): a channel that opens meanwhile waits until we are back */
    private boolean away = false, playOnReturn = false;
    private final Runnable keepPage = () -> NativePlayerPlugin.pageAwake(true);
    private final Runnable noStart = () -> { if (!started) handOver(); };
    /** how long the channel before showed a picture */
    private long watchedMs = 0;
    // a moment later, so pressing ⏭ five times opens only the fifth channel
    private final Runnable askTune = () -> NativePlayerPlugin.page.ask(chans.keys[chans.cur], tuneN, null, watchedMs);
    /** how many of this channel's own copies played because the page didn't answer; and that it was slow the last time */
    private int ownTried = 0;
    private boolean pageSlow = false;
    // The page didn't answer in time: the addresses from the list play here. Closing the player for the page to open it again
    // went full screen, small, full screen (#173). Only a page that sent no addresses still has to do that.
    private final Runnable tuneLate = () -> { if (!playOwn()) finishWith("channel:" + chans.keys[chans.cur]); };

    private boolean playOwn() {
        pageSlow = true;
        String[] own = chans.urls[chans.cur];
        if (ownTried >= own.length) return false;
        String to = own[ownTried++];
        open(to, ownTried < own.length);
        return true;
    }

    private long pictureMs() { return liveMoved ? android.os.SystemClock.elapsedRealtime() - liveFrom : 0; }

    /** the page can be asked for this channel's address */
    private boolean inPlace() { return chans != null && chans.cur >= 0; }

    private void tuneTo(int c) {
        if (chans == null || mp == null || c < 0 || c == chans.cur && !isDown) return;
        if (!tuning) watchedMs = isDown ? 0 : pictureMs();
        ownTried = 0;
        chans.cur = c;
        tuneN++;
        tuning = true;
        asked = true;
        failWhy = "";
        setDown(false);
        title = chans.names[c];
        chrome.setTitle(title);
        noTrackButtons();
        showHud(title, 2000);
        if (panel.open()) panel.moved();
        stopAsking();
        clearBuffering();
        ring(true);
        ui.postDelayed(askTune, 350);
        ui.postDelayed(tuneLate, pageSlow ? 1500 : 5350); // the page gives itself 4 s
    }

    private void stopAsking() {
        for (Runnable r : new Runnable[] { askTune, tuneLate, noAnswer, liveWatch, noStart }) ui.removeCallbacks(r);
    }

    /**
     * This copy of the channel failed: the page gives the next one (or a fresh link) and it plays here, in the open player.
     * Closing the player and opening it again for every copy looked like a player that restarts by itself (#173).
     * why: "stall" the picture stands still or never came · "slow" it stops again and again · "ended" · "vlc" can't open it
     */
    private void liveFailed(String why) {
        if (isDown || asked) return;
        if (!inPlace()) { finishWith("error:" + why); return; }
        stopAsking();
        tuneN++;
        asked = true;
        failWhy = why;
        boolean slow = "slow".equals(why);
        tuning = !slow; // a stuttering picture plays on until there is something better
        clearBuffering();
        if (!slow) ring(true);
        NativePlayerPlugin.page.ask(chans.keys[chans.cur], tuneN, why, pictureMs());
        ui.postDelayed(noAnswer, pageSlow ? 1000 : 5000);
    }
    // the page didn't answer: the copies in the list, each once, then the message; the player stays open
    private final Runnable noAnswer = () -> {
        if ("slow".equals(failWhy)) keepSlow();
        else if (!playOwn()) none();
    };

    /** nothing better than this stuttering copy: stay on it */
    private void keepSlow() {
        asked = false;
        slowOk = true;
        liveStops.clear();
        ui.removeCallbacks(liveWatch);
        ui.postDelayed(liveWatch, 1000);
    }

    /** the page's answer: no copy left */
    void liveNone(int n) {
        if (n != tuneN || !asked) return;
        pageSlow = false;
        none();
    }

    private void none() {
        if (mp == null || isFinishing() || handedOver) return;
        stopAsking();
        if ("slow".equals(failWhy)) { keepSlow(); return; }
        asked = false;
        tuning = false;
        clearBuffering();
        ring(false);
        freshPlayer(); // the dead stream is let go now, not when the player closes
        started = false;
        chrome.setPlaying(false);
        updateAutoPip(false);
        setDown(true);
        setControls(true);
    }

    private void setDown(boolean on) {
        isDown = on;
        if (downMsg != null) downMsg.setVisibility(on ? View.VISIBLE : View.GONE);
    }

    /**
     * A new player on a new picture; the old one stops on its own thread. libVLC's stop waits for the network: with a server
     * that stopped sending in the middle it waited more than 30 s (measured), and on the main thread that is Android's
     * "app isn't responding". Changing the media of the same player waits just as long, so each channel gets its own.
     */
    private boolean freshPlayer() {
        MediaPlayer p;
        try { p = new MediaPlayer(vlc); } catch (Throwable t) { finishWith("error:vlc"); return false; }
        letGo(vlc, mp, null);
        mp = p;
        FrameLayout root = (FrameLayout) videoLayout.getParent();
        root.removeView(videoLayout);
        videoLayout = new VLCVideoLayout(this);
        root.addView(videoLayout, 0, match());
        vouts = 0;
        liveDrawn = -1;
        showOn();
        return true;
    }

    /** the player draws on videoLayout */
    private void showOn() {
        mp.attachViews(videoLayout, null, true, false);
        videoLayout.addOnLayoutChangeListener((lv, l, t, r, b, ol, ot, or, ob) -> { if (b - t != ob - ot) applySubLift(); });
        ui.post(this::applySubLift);
        applyScale(false);
        mp.setEventListener(this::onVlcEvent);
    }

    /** silence the player now, stop and free it on a thread of its own (it can take very long on a hanging connection) */
    private static void letGo(LibVLC vlc, MediaPlayer p, Runnable then) {
        p.setEventListener(null);
        try { p.setVolume(0); p.detachViews(); } catch (Throwable ignored) { }
        boolean kept = vlc != null && vlc.retain();
        new Thread(() -> {
            try { p.stop(); } catch (Throwable ignored) { }
            try { p.release(); } catch (Throwable ignored) { }
            if (kept) vlc.release();
            if (then != null) then.run();
        }, "vlc-close").start();
    }

    /** the page's answer: play it in the same picture */
    void liveOpen(int n, String to, boolean alt) {
        if (n != tuneN || !asked) return;
        pageSlow = false;
        open(to, alt);
    }

    private void open(String to, boolean alt) {
        if (mp == null || vlc == null || isFinishing() || handedOver) return;
        stopAsking();
        boolean again = !failWhy.isEmpty();
        asked = false;
        tuning = false;
        setDown(false);
        url = to;
        videoKey = to;
        liveAlt = alt;
        // ExoPlayer, when it has to take over, gets this channel
        getIntent().putExtra("url", to).putExtra("key", to).putExtra("title", title).putExtra("liveAlt", alt);
        started = false;
        lastTimeMs = 0;
        lengthMs = 0;
        liveMoved = false;
        liveTime = -1;
        slowOk = false;
        liveStops.clear();
        clearBuffering();
        if (!freshPlayer()) return;
        ring(true);
        if (again) showHud(L("আবার সংযোগ হচ্ছে…", "Reconnecting…"), 2500);
        Media m = new Media(vlc, Uri.parse(to));
        m.setHWDecoderEnabled(true, false);
        mp.setMedia(m);
        m.release();
        if (away) playOnReturn = true; else mp.play();
        watchStart();
    }

    /** the channel must start and keep moving; without a page to ask, ExoPlayer gets its turn after 25 s as before */
    private void watchStart() {
        if (!inPlace()) ui.postDelayed(noStart, 25_000);
        if (!inPlace() && !liveAlt) return;
        liveSince = android.os.SystemClock.elapsedRealtime();
        ui.removeCallbacks(liveWatch);
        ui.postDelayed(liveWatch, 1000);
    }

    @Override public void channel(int by) { if (chans != null) tuneTo(chans.step(by)); }

    @Override public void channels() {
        if (panel == null) return;
        setControls(false);
        panel.show();
    }

    private String L(String bn, String en) { return "en".equals(lang) ? en : bn; }

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        PlayerSlot.opened(this); // one player at a time (#92)
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        immersive();

        Intent in = getIntent();
        url = in.getStringExtra("url");
        title = in.getStringExtra("title");
        subsJson = in.getStringExtra("subs");
        audioOrder = MyLang.list(in.getStringExtra("audioLangs"));
        audioBlock = MyLang.list(in.getStringExtra("audioBlock"));
        subOrder = MyLang.list(in.getStringExtra("subLangs"));
        subBlock = MyLang.list(in.getStringExtra("subBlock"));
        videoKey = in.getStringExtra("key");
        if (videoKey == null || videoKey.isEmpty()) videoKey = url;
        startMs = in.getLongExtra("startMs", 0);
        hasNext = in.getBooleanExtra("hasNext", false);
        liveAlt = in.getBooleanExtra("liveAlt", false);
        if (in.getStringArrayExtra("qualities") != null) qualities = in.getStringArrayExtra("qualities");
        qualityCur = in.getIntExtra("qualityCur", 0);
        if (in.getStringExtra("lang") != null) lang = in.getStringExtra("lang");
        audio = (AudioManager) getSystemService(AUDIO_SERVICE);
        chans = LiveChans.take();
        front = new java.lang.ref.WeakReference<>(this);
        boolean live = chans != null || (url != null && url.contains(".m3u8"));
        isLive = live;
        spot = live ? null : new LastSpot(this, in);
        sound = new SoundFocus(this, new SoundFocus.Player() {
            @Override public boolean playing() { return isPlaying(); }
            @Override public void pause() { mp.pause(); setControls(true); ui.removeCallbacks(hideControls); }
            @Override public void play() { if (mp != null && !isDown) mp.play(); }
        });
        // a video from this phone shot upright (camera, WhatsApp, reels): play it upright, filling the screen
        if (!live && !isTv() && url != null && (url.startsWith("content://") || url.startsWith("file://") || url.startsWith("/"))) autoOrient(url);

        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        videoLayout = new VLCVideoLayout(this);
        root.addView(videoLayout, match());

        View touch = new View(this);
        root.addView(touch, match());
        setupGestures(touch);

        chrome = new NextChrome(this, this, title, shortQuality(), hasNext, live, "bn".equals(lang), chans != null);
        // the viewer's default speed (#148), set on the player once it runs; never for live TV
        rate = live ? 1f : Math.max(0.5f, Math.min(2f, in.getFloatExtra("speed", 1f)));
        chrome.setSpeed(rate);
        int rs = dp(72);
        root.addView(chrome.ring(), new FrameLayout.LayoutParams(rs, rs, Gravity.CENTER));
        downMsg = new TextView(this);
        downMsg.setText(L("এই চ্যানেলটা এখন চলছে না\n⏮ ⏭ দিয়ে অন্য চ্যানেলে যান, বা ▶ চেপে আবার চেষ্টা করুন", "This channel isn't playing right now\nUse ⏮ ⏭ for another channel, or press ▶ to try again"));
        downMsg.setTextColor(Color.WHITE);
        downMsg.setTextSize(16);
        downMsg.setGravity(Gravity.CENTER);
        downMsg.setPadding(dp(24), 0, dp(24), 0);
        downMsg.setVisibility(View.GONE);
        root.addView(downMsg, new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.CENTER));
        root.addView(chrome.view, match());
        if (chans != null) {
            panel = new LivePanel(this, chans, "bn".equals(lang), new LivePanel.Host() {
                @Override public void pick(int c) { tuneTo(c); }
                @Override public void closed() { setControls(true); }
                @Override public void fav(int c, boolean on) { NativePlayerPlugin.fav(chans.keys[c], on); }
            });
            root.addView(panel.view, panel.params());
        }
        root.addView(chrome.lockLayer, match());
        // "Skip intro" (plan 12): bottom right, above the controls, also while they are hidden
        skipBtn = chrome.makeSkipIntro();
        FrameLayout.LayoutParams slp = new FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM | Gravity.END);
        slp.setMargins(0, 0, dp(28), dp(120));
        root.addView(skipBtn, slp);

        hud = new TextView(this);
        hud.setTextColor(Color.WHITE);
        hud.setTextSize(16);
        hud.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        hud.setGravity(Gravity.CENTER);
        hud.setPadding(dp(18), dp(10), dp(18), dp(10));
        GradientDrawable hb = new GradientDrawable();
        hb.setColor(0x99000000);
        hb.setCornerRadius(dp(20));
        hud.setBackground(hb);
        hud.setVisibility(View.GONE);
        FrameLayout.LayoutParams hlp = new FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.TOP | Gravity.CENTER_HORIZONTAL);
        hlp.topMargin = dp(80);
        root.addView(hud, hlp);
        setContentView(root);

        ArrayList<String> opts = new ArrayList<>();
        opts.add("--network-caching=2500");
        opts.add("--http-reconnect");
        opts.add("--audio-time-stretch");
        // subtitle size and colour picked in the Subtitles sheet (#127)
        opts.add("--freetype-rel-fontsize=" + SubStyle.VLC_SIZE[SubStyle.size(this)]);
        opts.add("--freetype-color=" + SubStyle.COLOR[SubStyle.color(this)]);
        opts.add("--sub-autodetect-file");
        try {
            vlc = new LibVLC(this, opts);
            mp = new MediaPlayer(vlc);
        } catch (Throwable t) {
            handOver();
            return;
        }
        subLift = SubLift.get(this);
        showOn();

        // a video picked from this phone (content://): VLC gets an open file descriptor, which always works
        Media m;
        if (url.startsWith("content://")) {
            try {
                localFd = getContentResolver().openFileDescriptor(Uri.parse(url), "r");
            } catch (Exception e) {
                localFd = null;
            }
            if (localFd == null) {
                Toast.makeText(this, L("ফাইলটা আর খোলা যাচ্ছে না। \"আমার ভিডিও\" থেকে আবার বেছে নিন।", "This file can't be opened any more. Pick it again in My videos."), Toast.LENGTH_LONG).show();
                finishWith("error:unreadable");
                return;
            }
            m = new Media(vlc, localFd.getFileDescriptor());
        } else {
            m = new Media(vlc, Uri.parse(url));
        }
        m.setHWDecoderEnabled(true, false);
        if (startMs > 0) m.addOption(":start-time=" + (startMs / 1000.0));
        mp.setMedia(m);
        m.release();
        mp.play();
        ring(true);
        setControls(true);
        watchStart();
    }

    /** the video track plays but VLC never opened a picture for it: a black screen with sound (automatic problem report) */
    private int vouts = 0;
    private void checkPicture(String when) {
        try {
            if (vouts > 0 || mp == null || mp.isReleased() || !mp.isPlaying() || isFinishing() || !hasWindowFocus()) return;
            if (mp.getVideoTracksCount() > 0 && lastTimeMs > 0) ProblemLog.note(this, "video-black", "android vlc: sound, no picture after " + when, "");
        } catch (Throwable ignored) { }
    }

    private String shortQuality() {
        if (qualities.length == 0) return "";
        String q = qualities[Math.max(0, Math.min(qualityCur, qualities.length - 1))];
        int cut = q.indexOf(" · ");
        return cut > 0 ? q.substring(0, cut) : q;
    }

    /**
     * Live TV: the Audio and Subtitles buttons follow what the channel has. Tracks come some seconds after the picture, and
     * for a moment they go away or stand there twice (a new piece of the stream, the same channel from another server): so
     * look a second after the last change, and take a button away only when it is still not needed 4 s later.
     */
    private final Runnable trackButtons = () -> trackButtons(false), trackButtonsOff = () -> trackButtons(true);
    private void trackButtons(boolean sure) {
        if (mp == null || mp.isReleased() || isFinishing()) return;
        int a = 0, s = 0;
        MediaPlayer.TrackDescription[] at = mp.getAudioTracks(), st = mp.getSpuTracks();
        if (at != null) for (MediaPlayer.TrackDescription t : at) if (t.id >= 0) a++;
        if (st != null) for (MediaPlayer.TrackDescription t : st) if (t.id >= 0) s++;
        boolean audio = a > 1, subs = s > 0, less = chrome.audioShown() && !audio || chrome.subsShown() && !subs;
        chrome.setLiveTracks(audio || !sure && chrome.audioShown(), subs || !sure && chrome.subsShown());
        ui.removeCallbacks(trackButtonsOff);
        if (less && !sure) ui.postDelayed(trackButtonsOff, 4000);
    }

    private void noTrackButtons() {
        ui.removeCallbacks(trackButtons);
        ui.removeCallbacks(trackButtonsOff);
        chrome.setLiveTracks(false, false);
    }

    // ── VLC events ──
    private void onVlcEvent(MediaPlayer.Event e) {
        if (tuning && (e.type == MediaPlayer.Event.EndReached || e.type == MediaPlayer.Event.EncounteredError || e.type == MediaPlayer.Event.Buffering)) return;
        switch (e.type) {
            case MediaPlayer.Event.Playing:
                if (!started) {
                    started = true;
                    ring(false);
                    if (rate != 1f) try { mp.setRate(rate); } catch (Exception ignored) { }
                    addSubtitles();
                    preferLanguages();
                    ui.postDelayed(() -> checkPicture("start"), 9000);
                    // chapters are known a moment after the file opens; never slows the start (plan 12)
                    if (!isLive) { ui.postDelayed(this::loadChapters, 1500); ui.postDelayed(this::loadChapters, 6000); }
                }
                if (away && isLive) { mp.pause(); break; } // it opened after the viewer had left: no sound from a hidden player
                sound.playing(true);
                chrome.setPlaying(true);
                updateAutoPip(true);
                bump();
                break;
            case MediaPlayer.Event.Paused:
                sound.playing(false);
                chrome.setPlaying(false);
                updateAutoPip(false);
                break;
            case MediaPlayer.Event.ESAdded:
            case MediaPlayer.Event.ESDeleted:
                if (!isLive) break;
                ui.removeCallbacks(trackButtons);
                ui.postDelayed(trackButtons, 1000);
                break;
            case MediaPlayer.Event.Vout:
                vouts = e.getVoutCount();
                // the video's size is known now: the PiP window can take its shape (#40)
                updateAutoPip(mp != null && mp.isPlaying());
                break;
            case MediaPlayer.Event.Buffering:
                if (started) {
                    int pct = Math.round(e.getBuffering());
                    if (pct >= 100) clearBuffering();
                    else if (bufShown) ring(true);
                    else if (!bufPending) {
                        bufPending = true;
                        bufAt = lastTimeMs;
                        ui.postDelayed(stall, 1500);
                    }
                }
                break;
            case MediaPlayer.Event.LengthChanged:
                lengthMs = e.getLengthChanged();
                chrome.setTime(lastTimeMs, lengthMs);
                break;
            case MediaPlayer.Event.TimeChanged:
                if (e.getTimeChanged() != lastTimeMs && (bufShown || bufPending)) {
                    lastTimeMs = e.getTimeChanged();
                    clearBuffering(); // the video is moving: it isn't really buffering
                }
                lastTimeMs = e.getTimeChanged();
                chrome.setTime(lastTimeMs, lengthMs);
                if (spot != null) spot.playing(lastTimeMs, lengthMs);
                updateSkip();
                break;
            case MediaPlayer.Event.EndReached:
                if (inPlace()) { liveFailed("ended"); break; }
                finishWith(hasNext ? "next" : liveAlt ? "error:ended" : "ended"); // a live channel never ends by itself
                break;
            case MediaPlayer.Event.EncounteredError:
                if (inPlace()) liveFailed("vlc");
                else if (!started && !liveAlt) handOver();
                else finishWith("error:vlc");
                break;
        }
    }

    private void addSubtitles() {
        try {
            JSONArray arr = new JSONArray(subsJson == null ? "[]" : subsJson);
            for (int i = 0; i < arr.length(); i++) {
                String url = arr.getJSONObject(i).getString("url");
                // read and repaired by us first (broken letters, old encodings, #127); the address itself if that fails
                new Thread(() -> {
                    java.io.File f = SubFix.fetch(this, url);
                    ui.post(() -> {
                        if (mp != null && !isFinishing()) mp.addSlave(0 /* subtitle */, f != null ? Uri.fromFile(f) : Uri.parse(url), false);
                    });
                }, "subfix").start();
            }
        } catch (Throwable ignored) { }
        // the viewer's own subtitle file loaded earlier for this video comes back on (#91)
        if (isLive) return;
        try {
            java.io.File mine = MySub.find(this, videoKey);
            if (mine != null) { mp.addSlave(0, Uri.fromFile(mine), true); mineOn = true; }
        } catch (Throwable ignored) { }
    }

    /** Bangla audio first, then Hindi; subtitles stay off unless the viewer picks one.
     *  With an order / blocked languages set in Settings (#16), those decide instead. */
    private void preferLanguages() {
        ui.postDelayed(() -> {
            if (mp == null) return;
            if (subOrder.length > 0 || subBlock.length > 0) applySubLangs();
            MediaPlayer.TrackDescription[] a = mp.getAudioTracks();
            if (a == null) return;
            if (audioOrder.length > 0 || audioBlock.length > 0) {
                List<MyLang.Track> l = new ArrayList<>();
                for (MediaPlayer.TrackDescription t : a) if (t.id >= 0) l.add(new MyLang.Track(t.id, MyLang.norm(t.name)));
                // no order but some blocked: Janala's usual Bangla → Hindi, minus the blocked ones
                String[] order = audioOrder.length > 0 ? audioOrder : new String[] { "ben", "hin" };
                Integer pick = MyLang.choose(l, order, audioBlock, mp.getAudioTrack());
                if (pick != null) mp.setAudioTrack(pick);
                return;
            }
            String[][] prefs = { { "bengali", "bangla", "বাংলা", "[ben", "[bn" }, { "hindi", "[hin", "[hi]" } };
            for (String[] p : prefs)
                for (MediaPlayer.TrackDescription t : a) {
                    String n = t.name == null ? "" : t.name.toLowerCase();
                    for (String k : p) if (t.id >= 0 && n.contains(k)) { mp.setAudioTrack(t.id); return; }
                }
        }, 1200);
    }

    /** subtitles in the viewer's order (#16); a blocked one the file turned on by itself goes off */
    private void applySubLangs() {
        if (mineOn) return;
        MediaPlayer.TrackDescription[] s = mp.getSpuTracks();
        if (s == null) return;
        List<MyLang.Track> l = new ArrayList<>();
        for (MediaPlayer.TrackDescription t : s) if (t.id >= 0) l.add(new MyLang.Track(t.id, MyLang.norm(t.name)));
        Integer pick = MyLang.choose(l, subOrder, subBlock, -1);
        if (pick != null) { mp.setSpuTrack(pick); return; }
        int cur = mp.getSpuTrack();
        for (MyLang.Track t : l) if (t.id == cur && java.util.Arrays.asList(subBlock).contains(t.lang)) mp.setSpuTrack(-1);
    }

    // ── chapters + Skip intro (plan 12): any error → nothing shows, the player works as before ──
    private TextView skipBtn;
    private long[] chStarts = new long[0];
    private String[] chNames = new String[0];
    /** recap / intro windows {start, end, kind} at the start, and where the end credits begin (-1 = none) */
    private java.util.List<long[]> skipWins = new ArrayList<>();
    private long creditsAt = -1;
    private int skipShownFor = -2, skipUsedMask = 0;

    private void loadChapters() {
        if (mp == null || chStarts.length > 0) return;
        try {
            MediaPlayer.Chapter[] ch = mp.getChapters(-1);
            if (ch == null || ch.length < 2) return;
            long[] st = new long[ch.length];
            String[] nm = new String[ch.length];
            for (int i = 0; i < ch.length; i++) { st[i] = ch[i].timeOffset; nm[i] = ch[i].name; }
            chStarts = st;
            chNames = nm;
            skipWins = Chapters.skips(st, nm, lengthMs);
            creditsAt = Chapters.credits(st, nm, lengthMs);
            chrome.setChapters(st, lengthMs);
        } catch (Throwable ignored) { }
    }

    /** Netflix-style: "Skip recap" / "Skip intro" inside one, "Next episode" in the end credits (never by itself) */
    private void updateSkip() {
        if (skipBtn == null) return;
        if (chStarts.length > 1) { int c = Chapters.current(chStarts, lastTimeMs); chrome.setChapterName(c >= 0 && chNames[c] != null ? chNames[c].trim() : ""); }
        int show = -1; // index in skipWins, or -3 = next episode
        for (int i = 0; i < skipWins.size(); i++) {
            long[] w = skipWins.get(i);
            if ((skipUsedMask & (1 << i)) == 0 && lastTimeMs >= w[0] && lastTimeMs < w[1] - 1500) show = i;
        }
        if (show < 0 && hasNext && creditsAt > 0 && lastTimeMs >= creditsAt && (skipUsedMask & (1 << 30)) == 0) show = -3;
        if (inPip()) show = -1;
        if (show == skipShownFor) return;
        skipShownFor = show;
        if (show == -1) { skipBtn.setVisibility(View.GONE); return; }
        skipBtn.setText(show == -3 ? L("পরের পর্ব ⏭", "Next episode ⏭")
                : skipWins.get(show)[2] == Chapters.RECAP ? L("রিক্যাপ বাদ দিন ⏭", "Skip recap ⏭") : L("ইন্ট্রো বাদ দিন ⏭", "Skip intro ⏭"));
        skipBtn.setVisibility(View.VISIBLE);
        // TV: OK presses it while the controls are hidden
        if (isTv() && chrome.view.getVisibility() != View.VISIBLE) skipBtn.requestFocus();
    }

    @Override public void skipIntro() {
        if (mp == null) return;
        int i = skipShownFor;
        if (i == -3) { skipUsedMask |= 1 << 30; next(); return; }
        if (i < 0 || i >= skipWins.size()) return;
        skipUsedMask |= 1 << i;
        long to = skipWins.get(i)[1];
        mp.setTime(to);
        lastTimeMs = to;
        updateSkip();
    }

    @Override public void chapters() {
        if (mp == null || chStarts.length < 2) return;
        int cur = Chapters.current(chStarts, lastTimeMs);
        List<NextChrome.Row> rows = new ArrayList<>();
        for (int i = 0; i < chStarts.length; i++) {
            final long at = chStarts[i];
            String n = chNames[i] == null || chNames[i].trim().isEmpty() ? L("চ্যাপ্টার ", "Chapter ") + (i + 1) : chNames[i].trim();
            rows.add(NextChrome.Row.item((i + 1) + ". " + n + "  ·  " + Chapters.time(at), i == cur, () -> { mp.setTime(at); lastTimeMs = at; chrome.setTime(at, lengthMs); bump(); }));
        }
        chrome.sheet(L("চ্যাপ্টার", "Chapters"), rows);
    }

    // ── NextChrome.Host ──
    @Override public void back() { finishWith("back"); }

    @Override public void playPause() {
        if (mp == null) return;
        if (isDown) { tuneTo(chans.cur); return; } // try this channel again
        if (mp.isPlaying()) { mp.pause(); setControls(true); ui.removeCallbacks(hideControls); }
        else { mp.play(); bump(); }
    }

    @Override public void skip(int secs) {
        if (mp == null) return;
        long t = Math.max(0, mp.getTime() + secs * 1000L);
        if (lengthMs > 0) t = Math.min(lengthMs - 1000, t);
        mp.setTime(t);
        lastTimeMs = t;
        chrome.setTime(t, lengthMs);
        bump();
    }

    @Override public void seekTo(long ms) {
        if (mp == null) return;
        mp.setTime(ms);
        lastTimeMs = ms;
    }

    @Override public void quality() {
        if (qualities.length <= 1) { showHud(L("এই ভিডিওর আর কোনো কোয়ালিটি নেই", "No other quality for this video"), 1600); return; }
        chrome.pick(L("কোয়ালিটি", "Quality"), qualities, qualityCur, w -> { if (w != qualityCur) finishWith("quality:" + w); });
    }

    /** one sheet for audio and subtitles, like Next */
    @Override public void tracks() {
        if (mp == null) return;
        List<NextChrome.Row> rows = new ArrayList<>();
        MediaPlayer.TrackDescription[] a = mp.getAudioTracks();
        int curA = mp.getAudioTrack();
        List<MediaPlayer.TrackDescription> al = new ArrayList<>();
        if (a != null) for (MediaPlayer.TrackDescription t : a) if (t.id >= 0) al.add(t);
        if (al.size() > 1) {
            rows.add(NextChrome.Row.header(L("অডিও", "Audio")));
            for (MediaPlayer.TrackDescription t : al) rows.add(NextChrome.Row.item(niceTrack(t.name), t.id == curA, () -> mp.setAudioTrack(t.id)));
        }
        MediaPlayer.TrackDescription[] s = mp.getSpuTracks();
        int curS = mp.getSpuTrack();
        rows.add(NextChrome.Row.header(L("সাবটাইটেল", "Subtitles")));
        rows.add(NextChrome.Row.item(L("বন্ধ", "Off"), curS < 0, () -> mp.setSpuTrack(-1)));
        if (s != null) for (MediaPlayer.TrackDescription t : s) if (t.id >= 0) rows.add(NextChrome.Row.item(niceTrack(t.name), t.id == curS, () -> mp.setSpuTrack(t.id)));
        addMySubRow(rows);
        chrome.sheet(L("অডিও ও সাবটাইটেল", "Audio & subtitles"), rows);
    }

    /** the Audio button (#120) */
    @Override public void audio() {
        if (mp == null) return;
        List<NextChrome.Row> rows = new ArrayList<>();
        MediaPlayer.TrackDescription[] a = mp.getAudioTracks();
        int curA = mp.getAudioTrack();
        if (a != null) for (MediaPlayer.TrackDescription t : a) if (t.id >= 0) rows.add(NextChrome.Row.item(niceTrack(t.name), t.id == curA, () -> mp.setAudioTrack(t.id)));
        if (rows.size() <= 1) rows.add(0, NextChrome.Row.header(L("এই ভিডিওতে একটাই অডিও", "This video has one audio track")));
        chrome.sheet(L("অডিও", "Audio"), rows);
    }

    /** the Subtitles button (#120): tracks + position (Higher / Lower work with the TV remote) */
    @Override public void subtitles() {
        if (mp == null) return;
        List<NextChrome.Row> rows = new ArrayList<>();
        MediaPlayer.TrackDescription[] s = mp.getSpuTracks();
        int curS = mp.getSpuTrack();
        rows.add(NextChrome.Row.item(L("বন্ধ", "Off"), curS < 0, () -> mp.setSpuTrack(-1)));
        if (s != null) for (MediaPlayer.TrackDescription t : s) if (t.id >= 0) rows.add(NextChrome.Row.item(niceTrack(t.name), t.id == curS, () -> mp.setSpuTrack(t.id)));
        addMySubRow(rows);
        addLiftRows(rows);
        addStyleRows(rows);
        chrome.sheet(L("সাবটাইটেল", "Subtitles"), rows);
    }

    // ── the viewer's own subtitle file (#91) ──
    private void addMySubRow(List<NextChrome.Row> rows) {
        if (isLive) return;
        rows.add(NextChrome.Row.item(L("নিজের সাবটাইটেল ফাইল লোড করুন… (.srt .ass .ssa .vtt)", "Load my subtitle file… (.srt .ass .ssa .vtt)"), false, this::pickMySub));
    }

    private void pickMySub() {
        if (mp == null) return;
        playAfterPick = mp.isPlaying();
        picking = true;
        updateAutoPip(false);
        if (!MySub.pick(this)) {
            picking = false;
            updateAutoPip(playAfterPick);
            showHud(L("এই ডিভাইসে ফাইল বাছাইয়ের ব্যবস্থা নেই", "This device has no file picker"), 2500);
        }
    }

    @Override protected void onActivityResult(int req, int res, Intent data) {
        if (req != MySub.REQ) { super.onActivityResult(req, res, data); return; }
        picking = false;
        Uri u = res == RESULT_OK && data != null ? data.getData() : null;
        if (u != null && mp != null) {
            String name = MySub.nameOf(this, u);
            java.io.File f = MySub.isSubName(name) ? MySub.save(this, videoKey, u, name) : null;
            if (!MySub.isSubName(name)) showHud(L(".srt, .ass, .ssa বা .vtt ফাইল বেছে নিন", "Choose a .srt, .ass, .ssa or .vtt file"), 2500);
            else if (f == null) showHud(L("ফাইলটা পড়া গেল না", "Couldn't read that file"), 2500);
            else {
                mp.addSlave(0, Uri.fromFile(f), true);
                mineOn = true;
                showHud(L("সাবটাইটেল চালু: ", "Subtitle on: ") + MySub.labelOf(f), 2500);
            }
        }
        if (mp != null && playAfterPick && !mp.isPlaying()) mp.play();
        updateAutoPip(mp != null && (playAfterPick || mp.isPlaying()));
    }

    // ── subtitle position (#120) ──
    private float subLift = 0f, liftFrom = 0f, liftY0 = -1f;

    private void addLiftRows(List<NextChrome.Row> rows) {
        rows.add(NextChrome.Row.header(L("সাবটাইটেলের জায়গা: ", "Subtitle position: ") + SubLift.label(subLift, !"en".equals(lang))));
        rows.add(NextChrome.Row.item(L("▲ উপরে", "▲ Higher"), false, () -> { setSubLift(SubLift.step(subLift, true), true); subtitles(); }));
        rows.add(NextChrome.Row.item(L("▼ নিচে", "▼ Lower"), false, () -> { setSubLift(SubLift.step(subLift, false), true); subtitles(); }));
        if (subLift > 0) rows.add(NextChrome.Row.item(L("আগের মতো", "Reset"), false, () -> { setSubLift(0f, true); subtitles(); }));
        rows.add(NextChrome.Row.header(L("অথবা ছবিতে সাবটাইটেল চেপে ধরে টানুন", "Or press and hold the subtitles and drag")));
    }

    // ── subtitle size and colour (#127): VLC takes them at start, so the video reopens at the same moment ──
    private void addStyleRows(List<NextChrome.Row> rows) {
        boolean bn = !"en".equals(lang);
        int sz = SubStyle.size(this), co = SubStyle.color(this);
        rows.add(NextChrome.Row.header(L("সাবটাইটেলের মাপ: ", "Subtitle size: ") + (bn ? SubStyle.SIZE_BN : SubStyle.SIZE_EN)[sz]));
        if (sz < SubStyle.VLC_SIZE.length - 1) rows.add(NextChrome.Row.item(L("A+ বড়", "A+ Bigger"), false, () -> restyle(sz + 1, co)));
        if (sz > 0) rows.add(NextChrome.Row.item(L("A− ছোট", "A− Smaller"), false, () -> restyle(sz - 1, co)));
        rows.add(NextChrome.Row.header(L("সাবটাইটেলের রং", "Subtitle colour")));
        for (int i = 0; i < SubStyle.COLOR.length; i++) {
            final int c = i;
            rows.add(NextChrome.Row.item((bn ? SubStyle.COLOR_BN : SubStyle.COLOR_EN)[i], i == co, () -> { if (c != co) restyle(sz, c); }));
        }
    }

    private void restyle(int size, int color) {
        SubStyle.save(this, size, color);
        showHud(L("নতুন সাবটাইটেল চালু হচ্ছে…", "Applying the new subtitle style…"), 1200);
        ui.postDelayed(() -> finishWith("reopen"), 300);
    }

    private void setSubLift(float v, boolean save) {
        subLift = SubLift.clamp(v);
        applySubLift();
        if (save) SubLift.save(this, subLift);
    }

    /** libVLC draws subtitles on their own surface inside the video layout: move that surface up */
    private void applySubLift() {
        if (videoLayout == null) return;
        int id = getResources().getIdentifier("surface_subtitles", "id", getPackageName());
        View sv = id != 0 ? videoLayout.findViewById(id) : null;
        if (sv != null) sv.setTranslationY(-subLift * videoLayout.getHeight());
    }

    // MX / VLC style picture sizes; the choice is remembered for the next video
    private static final String[] SCALE_NAMES = {"Fit", "Crop", "Stretch", "16:9", "4:3", "100%"};
    private static final MediaPlayer.ScaleType[] SCALES = {MediaPlayer.ScaleType.SURFACE_BEST_FIT, MediaPlayer.ScaleType.SURFACE_FIT_SCREEN,
        MediaPlayer.ScaleType.SURFACE_FILL, MediaPlayer.ScaleType.SURFACE_16_9, MediaPlayer.ScaleType.SURFACE_4_3, MediaPlayer.ScaleType.SURFACE_ORIGINAL};
    int scaleIdx = -1;
    /** live TV has no "100%": many channels are 1024x576 or smaller, a small box in the middle of a phone (#173) */
    private int scales() { return isLive ? SCALES.length - 1 : SCALES.length; }
    private int savedScale() {
        int i = getSharedPreferences("janala_player", MODE_PRIVATE).getInt("vlc_scale", 0);
        return i >= 0 && i < scales() ? i : 0;
    }
    private void applyScale(boolean hud) {
        if (mp == null) return;
        if (scaleIdx < 0) scaleIdx = savedScale();
        mp.setVideoScale(SCALES[scaleIdx]);
        filled = scaleIdx != 0;
        chrome.setScaleMode(SCALE_NAMES[scaleIdx], filled);
        if (hud) showHud(SCALE_NAMES[scaleIdx], 900);
    }
    @Override public void fill() {
        if (mp == null) return;
        if (scaleIdx < 0) applyScale(false);
        scaleIdx = (scaleIdx + 1) % scales();
        getSharedPreferences("janala_player", MODE_PRIVATE).edit().putInt("vlc_scale", scaleIdx).apply();
        applyScale(true);
        updateAutoPip(mp.isPlaying()); // PiP keeps the new picture size (#40)
        bump();
    }

    /** PiP window shape for the picture size the viewer chose (#40) */
    private Rational pipRatio() {
        double w = 0, h = 0;
        try {
            IMedia.VideoTrack t = mp != null ? mp.getCurrentVideoTrack() : null;
            if (t != null && t.width > 0 && t.height > 0) {
                w = t.width * (t.sarNum > 0 && t.sarDen > 0 ? (double) t.sarNum / t.sarDen : 1.0);
                h = t.height;
                if (t.orientation >= 4) { double s = w; w = h; h = s; } // LeftTop … RightBottom = turned 90°
            }
        } catch (Throwable ignored) { }
        int i = scaleIdx >= 0 ? scaleIdx : savedScale();
        View d = getWindow().getDecorView();
        return PipShape.rational(SCALE_NAMES[i], w, h, d.getWidth(), d.getHeight());
    }

    @Override public void next() { finishWith("next"); }

    // playback speed, like the PC player's 1× button
    private float rate = 1f;
    private static final float[] RATES = { 0.5f, 0.75f, 1f, 1.25f, 1.5f, 1.75f, 2f };
    @Override public void speed() {
        String[] labels = new String[RATES.length];
        int cur = 2;
        for (int i = 0; i < RATES.length; i++) {
            labels[i] = (RATES[i] == Math.rint(RATES[i]) ? String.valueOf((int) RATES[i]) : String.valueOf(RATES[i])) + "×";
            if (RATES[i] == rate) cur = i;
        }
        chrome.pick("Speed", labels, cur, w -> {
            float r = RATES[w];
            try { mp.setRate(r); } catch (Exception ignored) { return; }
            rate = r;
            chrome.setSpeed(r);
        });
    }

    @Override public void touched() {
        if (chrome.dragging()) ui.removeCallbacks(hideControls); else bump();
    }

    void setControls(boolean on) {
        if (on && (chrome.locked || inPip())) return;
        chrome.view.setVisibility(on ? View.VISIBLE : View.GONE);
        if (on) bump(); else immersive();
    }

    private void bump() {
        ui.removeCallbacks(hideControls);
        if (mp != null && mp.isPlaying()) ui.postDelayed(hideControls, 4000);
    }

    /** press and hold the picture: 2× until the finger lifts, then the speed from before */
    private void holdFast(View v) {
        try { mp.setRate(2f); } catch (Exception ignored) { return; }
        mode = 5;
        v.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS);
        smallHud(true);
        showHud("2× ▶▶", 0);
    }

    /** the "2×" note is small and close to the top edge, so it doesn't cover the picture */
    private void smallHud(boolean small) {
        hud.setTextSize(small ? 12 : 16);
        hud.setPadding(dp(small ? 10 : 18), dp(small ? 4 : 10), dp(small ? 10 : 18), dp(small ? 4 : 10));
        FrameLayout.LayoutParams p = (FrameLayout.LayoutParams) hud.getLayoutParams();
        p.topMargin = dp(small ? 16 : 80);
        hud.setLayoutParams(p);
    }

    private void endFast() {
        if (mode != 5) return;
        mode = 0;
        try { mp.setRate(rate); } catch (Exception ignored) { }
        ui.removeCallbacks(hideHud);
        hideHud.run();
        smallHud(false);
    }

    // ── gestures ──
    private void setupGestures(View v) {
        GestureDetector gd = new GestureDetector(this, new GestureDetector.SimpleOnGestureListener() {
            @Override public boolean onDown(MotionEvent e) { mode = 0; return true; }

            @Override public boolean onScroll(MotionEvent e1, MotionEvent e2, float dX, float dY) {
                if (e1 == null || mp == null) return false;
                float dx = e2.getX() - e1.getX(), dy = e2.getY() - e1.getY();
                int w = v.getWidth(), h = v.getHeight();
                if (mode == 0) {
                    if (Math.abs(dx) < 30 && Math.abs(dy) < 30) return false;
                    if (Math.abs(dx) > Math.abs(dy)) { mode = 1; seekStart = mp.getTime(); }
                    else if (e1.getX() > w / 2f) { mode = 2; startLevel = audio.getStreamVolume(AudioManager.STREAM_MUSIC); }
                    else { mode = 3; float b = getWindow().getAttributes().screenBrightness; startLevel = b < 0 ? 0.5f : b; }
                }
                if (mode == 1) {
                    float frac = dx / w;
                    double delta = Math.signum(frac) * (Math.abs(frac) < 0.5 ? Math.abs(frac) * 180_000 : 90_000 + (Math.abs(frac) - 0.5) * 900_000);
                    long dur = lengthMs > 0 ? lengthMs : Long.MAX_VALUE;
                    seekTo = Math.max(0, Math.min(dur - 1000, seekStart + (long) delta));
                    long d = seekTo - seekStart;
                    showHud(NextChrome.fmt(seekTo) + "  " + (d >= 0 ? "+" : "−") + NextChrome.fmt(Math.abs(d)), 0, 0);
                } else if (mode == 2) {
                    int max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC);
                    int vol = Math.round(Math.max(0, Math.min(max, startLevel - dy / h * max * 1.4f)));
                    audio.setStreamVolume(AudioManager.STREAM_MUSIC, vol, 0);
                    showHud(Math.round(100f * vol / max) + "%", 0, R.drawable.ic_p_volume);
                } else if (mode == 3) {
                    float b = Math.max(0.02f, Math.min(1f, startLevel - dy / h * 1.4f));
                    WindowManager.LayoutParams lp = getWindow().getAttributes();
                    lp.screenBrightness = b;
                    getWindow().setAttributes(lp);
                    showHud(Math.round(b * 100) + "%", 0, R.drawable.ic_p_bright);
                }
                return true;
            }

            @Override public boolean onDoubleTap(MotionEvent e) {
                if (mp == null) return false;
                float x = e.getX(), w = v.getWidth();
                if (x < w * 0.35f || x > w * 0.65f) {
                    boolean fwd = x > w * 0.65f;
                    skipSecs += 10;
                    skip(fwd ? 10 : -10);
                    showHud((fwd ? "+" : "−") + skipSecs + "s", 700);
                    ui.removeCallbacks(resetSkip);
                    ui.postDelayed(resetSkip, 800);
                } else playPause();
                return true;
            }

            @Override public boolean onSingleTapConfirmed(MotionEvent e) {
                if (panel != null && panel.open()) { panel.close(); return true; }
                setControls(chrome.view.getVisibility() != View.VISIBLE);
                return true;
            }

            // press and hold the subtitles, then drag them up or down (#120)
            @Override public void onLongPress(MotionEvent e) {
                if (mode != 0) return;
                if (!SubLift.onSubtitles(e.getY(), v.getHeight(), subLift)) { // anywhere else: 2× while held, like YouTube
                    if (mp != null && mp.isPlaying() && !isLive) holdFast(v);
                    return;
                }
                mode = 4;
                liftY0 = e.getY();
                liftFrom = subLift;
                v.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS);
                showHud(L("সাবটাইটেল উপরে-নিচে টানুন", "Drag the subtitles up or down"), 0);
            }
        });
        v.setOnTouchListener((view, ev) -> {
            if (inPip()) { endFast(); return false; }
            if (chrome.locked) { // 🔒 nothing reacts; a tap shows the unlock button
                if (ev.getActionMasked() == MotionEvent.ACTION_UP) chrome.showUnlock();
                return true;
            }
            boolean handled = gd.onTouchEvent(ev);
            int a = ev.getActionMasked();
            if (mode == 4 && a == MotionEvent.ACTION_MOVE) {
                setSubLift(SubLift.afterDrag(liftFrom, liftY0, ev.getY(), view.getHeight()), false);
                return true;
            }
            if ((a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_CANCEL) && mode != 0) {
                endFast();
                if (mode == 4) { SubLift.save(this, subLift); showHud(L("সাবটাইটেলের জায়গা মনে রাখা হলো", "Subtitle position saved"), 900); }
                if (mode == 1 && mp != null) { mp.setTime(seekTo); lastTimeMs = seekTo; }
                ui.post(() -> { ui.removeCallbacks(hideHud); ui.postDelayed(hideHud, 500); });
                mode = 0;
            }
            return handled;
        });
    }

    private static String niceTrack(String n) {
        if (n == null) return "";
        String l = n.toLowerCase();
        String lang = l.contains("bengali") || l.contains("bangla") || l.contains("[ben") ? "বাংলা" : l.contains("hindi") || l.contains("[hin") ? "हिन्दी" : l.contains("english") || l.contains("[eng") ? "English" : null;
        return lang == null ? n : lang + "  ·  " + n;
    }

    // ── TV remote ──
    @Override
    public boolean dispatchKeyEvent(KeyEvent e) {
        if (e.getAction() == KeyEvent.ACTION_DOWN) {
            int k = e.getKeyCode();
            if (chans != null && (k == KeyEvent.KEYCODE_CHANNEL_UP || k == KeyEvent.KEYCODE_MEDIA_NEXT)) { channel(1); return true; }
            if (chans != null && (k == KeyEvent.KEYCODE_CHANNEL_DOWN || k == KeyEvent.KEYCODE_MEDIA_PREVIOUS)) { channel(-1); return true; }
            if (panel != null && panel.open()) return super.dispatchKeyEvent(e);
            if (k == KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE || k == KeyEvent.KEYCODE_MEDIA_PLAY || k == KeyEvent.KEYCODE_MEDIA_PAUSE) { playPause(); return true; }
            if (k == KeyEvent.KEYCODE_MEDIA_FAST_FORWARD) { skip(30); return true; }
            if (k == KeyEvent.KEYCODE_MEDIA_REWIND) { skip(-30); return true; }
            if (chrome.view.getVisibility() != View.VISIBLE) {
                if ((k == KeyEvent.KEYCODE_DPAD_CENTER || k == KeyEvent.KEYCODE_ENTER) && skipBtn != null && skipBtn.getVisibility() == View.VISIBLE) { skipIntro(); return true; }
                if (k == KeyEvent.KEYCODE_DPAD_CENTER || k == KeyEvent.KEYCODE_ENTER) { playPause(); setControls(true); chrome.playButton().requestFocus(); return true; }
                if (k == KeyEvent.KEYCODE_DPAD_LEFT) { skip(-10); showHud("−10s", 600); return true; }
                if (k == KeyEvent.KEYCODE_DPAD_RIGHT) { skip(10); showHud("+10s", 600); return true; }
                if (k == KeyEvent.KEYCODE_DPAD_UP || k == KeyEvent.KEYCODE_DPAD_DOWN) { setControls(true); chrome.playButton().requestFocus(); return true; }
            } else bump();
        }
        return super.dispatchKeyEvent(e);
    }

    // ── helpers ──
    private void handOver() {
        if (handedOver) return;
        handedOver = true;
        Intent i = new Intent(this, JanalaPlayerActivity.class);
        i.putExtras(getIntent());
        i.addFlags(Intent.FLAG_ACTIVITY_FORWARD_RESULT);
        startActivity(i);
        finish();
    }

    /** another video was started (e.g. while this one sat in the PiP window): stop and hand back the spot */
    @Override public void finishReplaced() {
        if (mp != null && mp.isPlaying()) mp.pause();
        finishWith("replaced");
    }

    private void finishWith(String reason) {
        if (isFinishing()) return;
        Intent out = new Intent();
        out.putExtra("position", mp != null ? Math.max(lastTimeMs, 0) : 0L);
        out.putExtra("duration", lengthMs);
        out.putExtra("reason", reason);
        setResult(RESULT_OK, out);
        finish();
    }

    @Override public void onBackPressed() {
        if (chrome != null && chrome.locked) { chrome.showUnlock(); return; }
        if (panel != null && panel.open()) { panel.close(); return; }
        finishWith("back");
    }

    @Override public void locked(boolean on) {
        setControls(!on);
        showHud(on ? "Screen locked" : "Unlocked", 900);
    }

    private boolean portrait = false;

    /** reads the file's own size + rotation tag (Android's MediaMetadataRetriever, off the main thread) */
    private void autoOrient(final String u) {
        new Thread(() -> {
            MediaMetadataRetriever r = new MediaMetadataRetriever();
            try {
                if (u.startsWith("content://")) r.setDataSource(this, Uri.parse(u));
                else r.setDataSource(u.startsWith("file://") ? Uri.parse(u).getPath() : u);
                int w = parse(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH));
                int h = parse(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT));
                int rot = parse(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION));
                if (rot % 180 == 90) { int t = w; w = h; h = t; }
                final boolean tall = w > 0 && h > w * 1.05;
                if (tall) runOnUiThread(() -> { if (!isFinishing()) setPortrait(true); });
            } catch (Exception ignored) {
            } finally {
                try { r.release(); } catch (Exception ignored) { }
            }
        }).start();
    }

    private static int parse(String s) {
        try { return s == null ? 0 : Integer.parseInt(s.trim()); } catch (Exception e) { return 0; }
    }

    private void setPortrait(boolean on) {
        portrait = on;
        setRequestedOrientation(on ? ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT : ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
    }

    @Override public void rotate() { setPortrait(!portrait); }

    private boolean isTv() {
        return (getResources().getConfiguration().uiMode & Configuration.UI_MODE_TYPE_MASK) == Configuration.UI_MODE_TYPE_TELEVISION
                || getPackageManager().hasSystemFeature("android.software.leanback");
    }

    private boolean canPip() {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                && !isTv()
                && getPackageManager().hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE);
    }

    private boolean inPip() {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && isInPictureInPictureMode();
    }

    private void updateAutoPip(boolean playing) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && canPip()) {
            try {
                setPictureInPictureParams(new PictureInPictureParams.Builder()
                        .setAspectRatio(pipRatio())
                        .setAutoEnterEnabled(playing && !picking)
                        .build());
            } catch (Throwable ignored) { }
        }
    }

    private void enterPip() {
        if (!canPip() || isFinishing() || handedOver) return;
        ui.removeCallbacks(hideControls);
        if (panel != null) panel.view.setVisibility(View.GONE);
        chrome.view.setVisibility(View.GONE);
        chrome.lockLayer.setVisibility(View.GONE);
        hud.setVisibility(View.GONE);
        try {
            PictureInPictureParams.Builder b = new PictureInPictureParams.Builder()
                    .setAspectRatio(pipRatio());
            enterPictureInPictureMode(b.build());
        } catch (Throwable ignored) { }
    }

    @Override public void pip() { enterPip(); }

    @Override protected void onUserLeaveHint() {
        super.onUserLeaveHint();
        if (!picking && canPip() && !inPip() && mp != null && mp.isPlaying() && !isFinishing() && !handedOver) {
            enterPip();
        }
    }

    @Override public void onPictureInPictureModeChanged(boolean isInPip, Configuration newConfig) {
        super.onPictureInPictureModeChanged(isInPip, newConfig);
        // lay the picture out again for the new window size, in the chosen picture size (#40)
        ui.postDelayed(() -> { if (mp != null && scaleIdx >= 0) mp.setVideoScale(SCALES[scaleIdx]); }, 250);
        if (isInPip) {
            ui.removeCallbacks(hideControls);
            if (skipBtn != null) { skipBtn.setVisibility(View.GONE); skipShownFor = -2; }
            if (panel != null) panel.view.setVisibility(View.GONE);
            chrome.view.setVisibility(View.GONE);
            chrome.lockLayer.setVisibility(View.GONE);
            hud.setVisibility(View.GONE);
        } else {
            chrome.lockLayer.setVisibility(View.VISIBLE);
            immersive();
        }
    }

    @Override protected void onStart() {
        super.onStart();
        away = false;
        if (sound != null) sound.shown(true);
        if (chans != null) for (long ms : new long[] { 1000, 5000 }) ui.postDelayed(keepPage, ms); // once the page's own screen has gone
        if (playOnReturn && mp != null) { playOnReturn = false; mp.play(); }
        if (wasHidden) watchPicture();
    }

    @Override protected void onResume() {
        super.onResume();
        if (wasHidden) watchPicture();
        wasHidden = false;
    }

    // ── the picture after the lock screen, the subtitle file picker, Home or another app (#148) ──
    // Android takes the picture's surface away while we are hidden, and some phones swap it once more just after unlocking.
    // libVLC then switches the video track off and only the sound goes on. Giving the views back is not enough: libVLC
    // switches the track on again only when it has already noticed that the old picture is gone, and a track switched on
    // before the new surface exists never draws. So look again and again until pictures are really drawn, one step further
    // each time: views back + track on → everything attached afresh → the video opened again at the same spot.
    private boolean wasHidden;
    private long picUntil, picFrom;
    private int picStep, picDrawn;

    private void watchPicture() {
        ui.removeCallbacks(picTick);
        picUntil = android.os.SystemClock.elapsedRealtime() + 60_000;
        picFrom = -1;
        picStep = 0;
        ui.post(picTick);
    }

    private final Runnable picTick = new Runnable() {
        @Override public void run() {
            if (mp == null || mp.isReleased() || isFinishing() || handedOver || isDown) return;
            boolean done = false;
            try { done = lookAtPicture(); } catch (Throwable ignored) { }
            long now = android.os.SystemClock.elapsedRealtime();
            // the minute runs only while the video plays: it stays paused after unlocking until the viewer presses play
            if (!mp.isPlaying()) picUntil = now + 60_000;
            if (!done && now < picUntil) ui.postDelayed(this, 300);
        }
    };

    /** true = pictures are drawn again (or there is nothing left to try) */
    private boolean lookAtPicture() {
        if (tuning) return false;
        android.view.SurfaceView sv = videoLayout.findViewById(org.videolan.R.id.surface_video);
        // no surface yet: a track switched on now would never draw
        if (sv == null || !sv.getHolder().getSurface().isValid()) { picFrom = -1; return false; }
        if (!mp.getVLCVout().areViewsAttached()) {
            attachAgain();
            return false;
        }
        if (mp.getVideoTracksCount() > 0 && mp.getVideoTrack() == -1) {
            mp.setVideoTrackEnabled(true);
            sameSpot();
        }
        if (!mp.isPlaying() || !started) { picFrom = -1; return false; }
        int drawn = drawnPictures();
        if (drawn < 0) return false; // can't tell yet
        long moved = lastTimeMs - picFrom;
        if (picFrom < 0 || moved < 0 || moved > 15_000) { // the start, or a jump in the video
            picFrom = lastTimeMs;
            picDrawn = drawn;
            return false;
        }
        if (drawn != picDrawn) return true;
        if (moved < 2500) return false;
        // 2.5 s of the video went by with sound and not one picture came
        if (mp.getVideoTracksCount() == 0) return true; // only sound in this file
        picFrom = -1;
        if (picStep++ == 0) {
            attachAgain();
            return false;
        }
        if (picStep == 2) {
            openAgain();
            return false;
        }
        ProblemLog.note(this, "video-black", "android vlc: sound, no picture after coming back", "");
        return true;
    }

    boolean isPlaying() { return mp != null && mp.isPlaying(); }

    /** how many pictures libVLC has drawn from this video so far; -1 = unknown */
    int drawnPictures() {
        org.videolan.libvlc.interfaces.IMedia m = mp.getMedia();
        if (m == null) return -1;
        try {
            org.videolan.libvlc.interfaces.IMedia.Stats st = ((Media) m).getStats();
            return st == null || st.playedAbuffers == 0 && st.displayedPictures == 0 ? -1 : st.displayedPictures;
        } finally {
            m.release();
        }
    }

    private void attachAgain() {
        mp.detachViews(); // clears the old view listeners
        mp.attachViews(videoLayout, null, true, false);
        applyScale(false);
        ui.post(this::applySubLift);
        vouts = 0;
        sameSpot();
    }

    /** jump to the same spot, so the picture is there at once instead of at the next key frame */
    private void sameSpot() {
        if (!isLive && started && lengthMs > 0)
            ui.postDelayed(() -> { if (mp != null && !mp.isReleased() && mp.isSeekable() && lastTimeMs > 0) mp.setTime(lastTimeMs); }, 400);
    }

    /** the last resort: open the same video afresh where it was, with the sound and subtitles that were chosen */
    private void openAgain() {
        long at = isLive ? 0 : lastTimeMs;
        int sound = mp.getAudioTrack(), subs = mp.getSpuTrack();
        if (inPlace()) { liveFailed("stall"); return; } // live: a fresh link on a fresh picture
        Media m;
        if (localFd != null) {
            try {
                android.os.ParcelFileDescriptor fd = getContentResolver().openFileDescriptor(Uri.parse(url), "r");
                if (fd == null) return;
                mp.stop();
                localFd.close();
                localFd = fd;
            } catch (java.io.IOException | SecurityException e) {
                return;
            }
            m = new Media(vlc, localFd.getFileDescriptor());
        } else {
            m = new Media(vlc, Uri.parse(url));
        }
        m.setHWDecoderEnabled(true, false);
        if (at > 0) m.addOption(":start-time=" + (at / 1000.0));
        started = false;
        vouts = 0;
        ring(true);
        mp.setMedia(m);
        m.release();
        attachAgain();
        mp.play();
        ui.removeCallbacks(noStart);
        ui.postDelayed(noStart, 25_000);
        // after the player has chosen its own (preferLanguages)
        if (!isLive) ui.postDelayed(() -> {
            if (mp == null || mp.isReleased()) return;
            if (sound > 0) mp.setAudioTrack(sound);
            mp.setSpuTrack(subs);
        }, 4000);
    }

    @Override protected void onPause() {
        super.onPause();
        if (!inPip() && mp != null && mp.isPlaying()) mp.pause();
        if (spot != null && mp != null && !isFinishing()) spot.keep(lastTimeMs, lengthMs);
    }

    @Override protected void onStop() {
        super.onStop();
        wasHidden = true;
        away = true;
        if (sound != null) sound.shown(false);
        ui.removeCallbacks(keepPage);
        if (chans != null && !isFinishing()) NativePlayerPlugin.pageAwake(false); // Home, screen off: the page rests too
        ui.removeCallbacks(picTick);
        if (mp != null && mp.isPlaying()) mp.pause();
    }

    @Override protected void onDestroy() {
        ui.removeCallbacksAndMessages(null);
        if (sound != null) sound.leave();
        if (panel != null) panel.destroy();
        ParcelFileDescriptor fd = localFd;
        Runnable closeFile = () -> { if (fd != null) try { fd.close(); } catch (Exception ignored) { } };
        if (mp != null) letGo(vlc, mp, closeFile); else closeFile.run();
        mp = null;
        localFd = null;
        if (vlc != null) { vlc.release(); vlc = null; }
        PlayerSlot.closed(this);
        super.onDestroy();
    }

    private void immersive() {
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
    }

    private void showHud(String text, long keepMs) { showHud(text, keepMs, 0); }

    private void showHud(String text, long keepMs, int icon) {
        if (Looper.myLooper() != Looper.getMainLooper()) { ui.post(() -> showHud(text, keepMs, icon)); return; }
        Drawable d = icon != 0 ? getDrawable(icon) : null;
        if (d != null) d.setBounds(0, 0, dp(24), dp(24));
        hud.setCompoundDrawablesRelative(d, null, null, null);
        hud.setCompoundDrawablePadding(dp(8));
        hud.setText(text);
        hud.setVisibility(View.VISIBLE);
        ui.removeCallbacks(hideHud);
        if (keepMs > 0) ui.postDelayed(hideHud, keepMs);
    }

    private static FrameLayout.LayoutParams match() {
        return new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT);
    }

    private int dp(int v) { return Math.round(v * getResources().getDisplayMetrics().density); }
}
