package net.janala.app;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertSame;
import static org.junit.Assert.assertTrue;

import android.app.Instrumentation;
import android.content.Intent;
import android.os.Handler;
import android.os.Looper;
import android.os.ParcelFileDescriptor;
import android.os.SystemClock;
import android.util.Log;

import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;

import org.junit.After;
import org.junit.Before;
import org.junit.Test;
import org.junit.runner.RunWith;

import org.videolan.libvlc.LibVLC;
import org.videolan.libvlc.Media;
import org.videolan.libvlc.MediaPlayer;

import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.atomic.AtomicLong;

/**
 * The full-screen live player with real libVLC against channels that fail in every way seen so far (#173). In all of them the
 * player must stay open and the app must keep answering: Android says "app isn't responding" after 5 s.
 */
@RunWith(AndroidJUnit4.class)
public class LivePlayerTest {
    private static final long MAX_FREEZE_MS = 2500;
    private final Instrumentation in = InstrumentationRegistry.getInstrumentation();
    private final Handler ui = new Handler(Looper.getMainLooper());
    private final AtomicLong freeze = new AtomicLong();
    private volatile boolean measuring = true;
    private FakeStreams streams;
    private String[][] copies;
    private JanalaVlcActivity player;
    /** the page's part: which copies were asked for */
    private final List<String> opened = new ArrayList<>();
    private int alt;
    private volatile boolean pageSilent = false;

    @Before public void start() throws Exception {
        streams = new FakeStreams(in.getContext().getAssets());
        NativePlayerPlugin.page = (key, n, why, playedMs) -> {
            if (pageSilent) return;
            int c = Integer.parseInt(key);
            alt = why == null ? 0 : alt + 1;
            String to = alt < copies[c].length ? streams.url(copies[c][alt]) : "";
            Log.i("LiveTest", "ask " + key + " why=" + why + " played=" + playedMs + " -> " + to);
            ui.postDelayed(() -> {
                JanalaVlcActivity p = JanalaVlcActivity.front.get(); // [player] isn't set yet when the first copy fails at once
                if (to.isEmpty()) p.liveNone(n);
                else { opened.add(to); p.liveOpen(n, to, alt + 1 < copies[c].length); }
            }, 200);
        };
        shell("input keyevent KEYCODE_WAKEUP");
        shell("wm dismiss-keyguard");
        Thread t = new Thread(() -> {
            while (measuring) {
                long at = SystemClock.uptimeMillis();
                Object done = new Object();
                boolean[] ran = new boolean[1];
                ui.post(() -> { synchronized (done) { ran[0] = true; done.notifyAll(); } });
                synchronized (done) { while (!ran[0] && measuring) try { done.wait(500); } catch (InterruptedException e) { return; } }
                long took = SystemClock.uptimeMillis() - at;
                if (took > freeze.get()) freeze.set(took);
                SystemClock.sleep(50);
            }
        }, "freeze-watch");
        t.setDaemon(true);
        t.start();
    }

    @After public void stop() throws Exception {
        measuring = false;
        if (player != null) in.runOnMainSync(player::finish);
        streams.close();
    }

    /** each channel: the kinds of its copies */
    private void open(String[]... channels) {
        copies = channels;
        String[] keys = new String[channels.length], names = new String[channels.length], logos = new String[channels.length];
        String[][] urls = new String[channels.length][];
        int[] at = new int[channels.length];
        for (int i = 0; i < at.length; i++) { keys[i] = "" + i; names[i] = "Channel " + i; logos[i] = ""; urls[i] = new String[channels[i].length]; at[i] = i; for (int j = 0; j < urls[i].length; j++) urls[i][j] = streams.url(channels[i][j]); }
        LiveChans.put(new LiveChans(keys, names, logos, urls, new String[] { "All" }, new int[][] { at }, 0));
        Intent i = new Intent(in.getTargetContext(), JanalaVlcActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .putExtra("url", streams.url(channels[0][0])).putExtra("title", names[0]).putExtra("lang", "en").putExtra("liveAlt", channels[0].length > 1);
        player = (JanalaVlcActivity) in.startActivitySync(i);
        freeze.set(0); // opening the engine the first time is slow on an emulator
    }

    private interface Check { boolean ok(); }

    private void waitFor(String what, int seconds, Check c) {
        long end = SystemClock.uptimeMillis() + seconds * 1000L;
        boolean[] ok = new boolean[1];
        while (!ok[0] && SystemClock.uptimeMillis() < end) {
            in.runOnMainSync(() -> ok[0] = c.ok());
            if (!ok[0]) SystemClock.sleep(200);
        }
        if (!ok[0]) try {
            Log.i("LiveTest", "RESULT FAIL " + what + " player playing=" + player.isPlaying() + " drawn=" + player.drawnPictures() + " url=" + player.url + " front=" + (player == JanalaVlcActivity.front.get()));
            ParcelFileDescriptor d = in.getUiAutomation().executeShellCommand("dumpsys audio");
            java.io.BufferedReader r = new java.io.BufferedReader(new java.io.InputStreamReader(new ParcelFileDescriptor.AutoCloseInputStream(d)));
            for (String l; (l = r.readLine()) != null; ) if (l.contains("ocus")) Log.i("LiveTest", "RESULT dump " + l);
        } catch (Exception e) { Log.i("LiveTest", "RESULT " + e); }
        assertTrue(what + " (within " + seconds + " s)", ok[0]);
    }

    private void waitPicture(String kind) {
        waitFor(kind + " plays", 40, () -> player.url.equals(streams.url(kind)) && player.drawnPictures() > 10);
    }

    private void stillOpen() {
        assertSame("the player was not opened again", player, JanalaVlcActivity.front.get());
        assertFalse("the player stays open", player.isFinishing());
        Log.i("LiveTest", "RESULT longest freeze " + freeze.get() + " ms");
        assertTrue("the app froze for " + freeze.get() + " ms", freeze.get() < MAX_FREEZE_MS);
    }

    @Test public void hangingCopy_nextServerPlaysInTheSamePlayer() {
        open(new String[] { "hang", "good" });
        waitPicture("hang");
        waitPicture("good");
        stillOpen();
    }

    @Test public void droppedCopy_nextServerPlaysInTheSamePlayer() {
        open(new String[] { "drop", "good" });
        waitPicture("good");
        stillOpen();
    }

    @Test public void deadChannel_saysSo_andAnotherChannelPlays() {
        open(new String[] { "dead", "silent", "dead" }, new String[] { "good" });
        waitFor("the message", 40, () -> player.isDown);
        assertEquals(2, opened.size());
        stillOpen();
        in.runOnMainSync(() -> player.channel(1));
        waitPicture("good");
        assertFalse(player.isDown);
        stillOpen();
    }

    /** Android slows down the page behind the player: full screen, small, full screen (#173) */
    @Test public void thePageDoesNotAnswer_thePlayerStaysOpen() {
        open(new String[] { "good" }, new String[] { "dead", "slow" }, new String[] { "dead" });
        waitPicture("good");
        pageSilent = true;
        in.runOnMainSync(() -> player.channel(1));
        waitPicture("slow");
        stillOpen();
        in.runOnMainSync(() -> player.channel(1));
        waitFor("the message", 40, () -> player.isDown);
        stillOpen();
    }

    @Test public void slowChannel_isGivenTime() {
        open(new String[] { "slow" });
        waitPicture("slow");
        assertEquals(0, opened.size());
        stillOpen();
    }

    @Test public void switchingAwayFromAHangingChannel_doesNotWaitForIt() {
        open(new String[] { "hang" }, new String[] { "good" });
        waitPicture("hang");
        waitFor("it hangs", 20, () -> streams.stuck.get() > 0);
        SystemClock.sleep(4000);
        in.runOnMainSync(() -> player.channel(1));
        waitPicture("good");
        stillOpen();
    }

    @Test public void closingAHangingChannel_doesNotFreezeTheApp() {
        open(new String[] { "hang" });
        waitPicture("hang");
        waitFor("it hangs", 20, () -> streams.stuck.get() > 0);
        SystemClock.sleep(4000);
        in.runOnMainSync(player::finish);
        waitFor("closed", 10, player::isDestroyed);
        SystemClock.sleep(1500);
        Log.i("LiveTest", "RESULT longest freeze " + freeze.get() + " ms");
        assertTrue("the app froze for " + freeze.get() + " ms", freeze.get() < MAX_FREEZE_MS);
    }

    /** the reason for all this: libVLC's own stop on such a stream, measured away from the main thread */
    @Test public void libVlcStop_onAHangingStream_takesLongerThanAndroidAllows() throws Exception {
        LibVLC vlc = new LibVLC(in.getTargetContext(), new ArrayList<>(java.util.Arrays.asList("--network-caching=2500", "--http-reconnect")));
        MediaPlayer p = new MediaPlayer(vlc);
        Media m = new Media(vlc, android.net.Uri.parse(streams.url("hang")));
        p.setMedia(m);
        m.release();
        p.play();
        long end = SystemClock.uptimeMillis() + 40_000;
        while (streams.stuck.get() == 0 && SystemClock.uptimeMillis() < end) SystemClock.sleep(200);
        SystemClock.sleep(4000);
        AtomicLong took = new AtomicLong(-1);
        long at = SystemClock.uptimeMillis();
        Thread t = new Thread(() -> { p.stop(); took.set(SystemClock.uptimeMillis() - at); });
        t.start();
        t.join(12_000);
        Log.i("LiveTest", "RESULT libVLC stop on a hanging stream: " + (took.get() < 0 ? "still waiting after 12 s" : took.get() + " ms"));
        assertTrue("stop took only " + took.get() + " ms: libVLC may be fixed, letGo() may be simpler now", took.get() < 0 || took.get() > 5000);
    }

    @Test public void lockAndUnlock_thePictureComesBack() throws Exception {
        open(new String[] { "good" });
        waitPicture("good");
        shell("input keyevent KEYCODE_SLEEP");
        SystemClock.sleep(4000);
        shell("input keyevent KEYCODE_WAKEUP");
        shell("wm dismiss-keyguard");
        SystemClock.sleep(2000);
        in.runOnMainSync(player::playPause);
        int[] had = new int[1];
        in.runOnMainSync(() -> had[0] = player.drawnPictures());
        waitFor("new pictures after unlocking", 30, () -> player.drawnPictures() > had[0] + 10);
        assertFalse(player.isFinishing());
    }

    /** Audio and Subtitles are there only for a channel that has a choice; the remote never stands on nothing (#173) */
    @Test public void trackButtons_followTheChannel() {
        open(new String[] { "good" }, new String[] { "multi" });
        waitPicture("good");
        for (int i = 0; i < 40; i++) { // over several joins in the stream
            in.runOnMainSync(() -> assertFalse("one audio, no subtitle: no buttons", player.chrome.audioShown() || player.chrome.subsShown()));
            SystemClock.sleep(250);
        }
        in.runOnMainSync(() -> player.channel(1));
        waitPicture("multi");
        waitFor("both buttons come", 15, () -> player.chrome.audioShown() && player.chrome.subsShown());
        for (int i = 0; i < 40; i++) {
            in.runOnMainSync(() -> assertTrue("the buttons stay", player.chrome.audioShown() && player.chrome.subsShown()));
            SystemClock.sleep(250);
        }
        in.runOnMainSync(() -> {
            player.setControls(true);
            player.chrome.audioButton().setFocusableInTouchMode(true); // the emulator is a phone
            player.chrome.playButton().setFocusableInTouchMode(true);
            assertTrue(player.chrome.audioButton().requestFocus());
            player.channel(-1);
            assertFalse("gone with the channel", player.chrome.audioShown() || player.chrome.subsShown());
            assertTrue("the remote is on Play", player.chrome.playButton().hasFocus());
        });
        waitPicture("good");
        stillOpen();
    }

    /** "100%" kept from a film made a 1024x576 channel a small box; the list goes away when nobody touches it (#173) */
    @Test public void savedOriginalSize_isNotUsedForLive_andTheListHidesWhenIdle() {
        android.content.SharedPreferences sp = in.getTargetContext().getSharedPreferences("janala_player", android.content.Context.MODE_PRIVATE);
        sp.edit().putInt("vlc_scale", 5).commit();
        try {
            open(new String[] { "good" });
            waitPicture("good");
            in.runOnMainSync(() -> {
                assertTrue("whole screen, not 100%: " + player.scaleIdx, player.scaleIdx == 0);
                for (int i = 0; i < 5; i++) player.fill();
                assertTrue("the size button skips 100%: " + player.scaleIdx, player.scaleIdx == 0);
                player.panel.show();
            });
            SystemClock.sleep(LivePanel.IDLE_MS - 3000);
            in.runOnMainSync(() -> {
                assertTrue("still open", player.panel.open());
                android.view.MotionEvent e = android.view.MotionEvent.obtain(0, SystemClock.uptimeMillis(), android.view.MotionEvent.ACTION_CANCEL, 5, 5, 0);
                player.panel.view.dispatchTouchEvent(e);
                e.recycle();
            });
            SystemClock.sleep(LivePanel.IDLE_MS - 3000);
            in.runOnMainSync(() -> assertTrue("a touch starts the wait again", player.panel.open()));
            SystemClock.sleep(4500);
            in.runOnMainSync(() -> assertFalse("hidden after the wait", player.panel.open()));
        } finally {
            sp.edit().remove("vlc_scale").commit();
        }
    }

    /** the channel check meets addresses that are an endless stream: only the start may be read */
    @Test public void askingAnEndlessStream_ends() throws Exception {
        java.util.Map<String, String> none = java.util.Collections.emptyMap();
        for (String kind : new String[] { "endless", "endless-slow", "endless-video", "good" }) {
            long at = SystemClock.uptimeMillis();
            LiveAsk r = LiveAsk.go(streams.url(kind), "GET", none, 4000, 524288);
            long took = SystemClock.uptimeMillis() - at;
            Log.i("LiveTest", "RESULT asked \"" + kind + "\": " + r.status + ", " + r.text.length() + " characters after " + took + " ms");
            assertTrue(kind + " took " + took + " ms", took < 10_000);
            assertTrue(kind, r.status == 200 && r.text.length() <= 524288);
            if (kind.equals("endless-video")) assertTrue("video is not text", r.text.isEmpty());
            if (kind.equals("good")) assertTrue(r.text, r.text.startsWith("#EXTM3U") && r.text.endsWith(".ts\n"));
        }
    }

    /** Android stops a page nobody sees after about two minutes; the player's page must go on */
    @Test public void thePageBehindThePlayer_goesOn() throws Exception {
        MainActivity page = (MainActivity) in.startActivitySync(new Intent(in.getTargetContext(), MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        SystemClock.sleep(10_000);
        android.webkit.WebView w = page.getBridge().getWebView();
        open(new String[] { "good" });
        SystemClock.sleep(150_000);
        in.runOnMainSync(() -> w.evaluateJavascript("(()=>{const a=Date.now();let n=0;const f=()=>++n<5?setTimeout(f,1000):window.__took=Date.now()-a;setTimeout(f,1000)})()", null));
        SystemClock.sleep(10_000);
        java.util.concurrent.CountDownLatch l = new java.util.concurrent.CountDownLatch(1);
        String[] took = new String[1];
        in.runOnMainSync(() -> w.evaluateJavascript("document.visibilityState+' '+window.__took", v -> { took[0] = v; l.countDown(); }));
        boolean answered = l.await(60, java.util.concurrent.TimeUnit.SECONDS);
        Log.i("LiveTest", "RESULT five waits of 1 s behind the player: " + (answered ? took[0] : "no answer in 60 s"));
        Runtime m = Runtime.getRuntime();
        long mb = (m.totalMemory() - m.freeMemory()) >> 20;
        Log.i("LiveTest", "RESULT memory used " + mb + " of " + (m.maxMemory() >> 20) + " MB, page closed by Android: " + page.isDestroyed());
        in.runOnMainSync(page::finish);
        assertTrue("the page answers", answered);
        assertTrue(took[0], took[0].matches("\"visible [5-8]\\d{3}\""));
    }

    /** after a stop of the internet the channel's list goes on much later: VLC closed the whole app (vlc-fix.gradle) */
    @Test public void theListJumpsAhead_theAppStaysOpen() {
        open(new String[] { "jump" });
        waitPicture("jump");
        SystemClock.sleep(25_000); // the list has jumped
        int drawn = player.drawnPictures();
        waitFor("the picture moves again", 40, () -> player.drawnPictures() != drawn && player.isPlaying());
        stillOpen();
    }

    /** the same gap in the list, made by the viewer: a live channel paused for longer than its list is */
    @Test public void aLongPause_theChannelGoesOn() {
        open(new String[] { "good" });
        waitPicture("good");
        in.runOnMainSync(player::playPause);
        waitFor("paused", 5, () -> !player.isPlaying());
        SystemClock.sleep(25_000);
        in.runOnMainSync(player::playPause);
        SystemClock.sleep(5000);
        int drawn = player.drawnPictures();
        waitFor("the picture moves again", 40, () -> player.drawnPictures() != drawn && player.isPlaying());
        stillOpen();
    }

    /** Android ends the page's process when memory is short, or it crashes: the video goes on, then the page starts again */
    @Test public void thePagesProcessIsClosed_theVideoGoesOn() throws Exception { pageEnds("chrome://kill"); }

    @Test public void thePageCrashes_theVideoGoesOn() throws Exception { pageEnds("chrome://crash"); }

    private void pageEnds(String how) throws Exception {
        MainActivity page = (MainActivity) in.startActivitySync(new Intent(in.getTargetContext(), MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        SystemClock.sleep(8000);
        open(new String[] { "good" });
        waitPicture("good");
        in.runOnMainSync(() -> page.getBridge().getWebView().loadUrl(how));
        waitFor("the app knows", 20, () -> page.pageGone);
        int drawn = player.drawnPictures();
        waitFor("the picture moves", 20, () -> player.drawnPictures() > drawn + 20);
        stillOpen();
        in.runOnMainSync(player::finish);
        MainActivity[] now = new MainActivity[1];
        waitFor("a new page", 30, () -> {
            for (android.app.Activity a : androidx.test.runner.lifecycle.ActivityLifecycleMonitorRegistry.getInstance().getActivitiesInStage(androidx.test.runner.lifecycle.Stage.RESUMED))
                if (a instanceof MainActivity && a != page) now[0] = (MainActivity) a;
            return now[0] != null;
        });
        String[] text = { "" };
        for (int i = 0; i < 40 && text[0].length() < 20; i++) {
            in.runOnMainSync(() -> now[0].getBridge().getWebView().evaluateJavascript("document.body.innerText", v -> text[0] = "" + v));
            SystemClock.sleep(500);
        }
        Log.i("LiveTest", "RESULT the page after " + how + ": " + text[0].length() + " characters");
        in.runOnMainSync(now[0]::finish);
        assertTrue("the new page shows something: " + text[0], text[0].length() >= 20);
    }

    /** a call takes the sound for a while (every calling app does), another player takes it for good */
    @Test public void aCallPausesTheVideo_andItGoesOnAfterIt() {
        open(new String[] { "good" });
        waitPicture("good");
        android.media.AudioManager am = (android.media.AudioManager) in.getTargetContext().getSystemService(android.content.Context.AUDIO_SERVICE);
        android.media.AudioManager.OnAudioFocusChangeListener other = c -> { };
        am.requestAudioFocus(other, android.media.AudioManager.STREAM_RING, android.media.AudioManager.AUDIOFOCUS_GAIN_TRANSIENT);
        waitFor("paused by the call", 5, () -> !player.isPlaying());
        SystemClock.sleep(3000);
        waitFor("still paused", 1, () -> !player.isPlaying());
        am.abandonAudioFocus(other);
        waitFor("goes on after the call", 10, () -> player.isPlaying());
        am.requestAudioFocus(other, android.media.AudioManager.STREAM_MUSIC, android.media.AudioManager.AUDIOFOCUS_GAIN);
        waitFor("paused by another player", 5, () -> !player.isPlaying());
        am.abandonAudioFocus(other);
        SystemClock.sleep(3000);
        waitFor("the viewer starts it again, not the app", 1, () -> !player.isPlaying());
        in.runOnMainSync(player::playPause);
        waitFor("the viewer starts it", 10, () -> player.isPlaying());
        // the viewer paused before the call: it stays paused after it
        in.runOnMainSync(player::playPause);
        waitFor("paused by the viewer", 5, () -> !player.isPlaying());
        am.requestAudioFocus(other, android.media.AudioManager.STREAM_RING, android.media.AudioManager.AUDIOFOCUS_GAIN_TRANSIENT);
        SystemClock.sleep(1000);
        am.abandonAudioFocus(other);
        SystemClock.sleep(3000);
        waitFor("stays paused", 1, () -> !player.isPlaying());
        stillOpen();
    }

<<<<<<< HEAD
    @Test public void zRealCall() {
        open(new String[] { "good" });
        waitPicture("good");
        Log.i("LiveTest", "RESULT CALLME");
        waitFor("paused by the call", 40, () -> !player.isPlaying());
        Log.i("LiveTest", "RESULT PAUSED BY CALL");
        SystemClock.sleep(6000);
        waitFor("still paused", 1, () -> !player.isPlaying());
        Log.i("LiveTest", "RESULT HANGUP");
        waitFor("goes on", 40, () -> player.isPlaying());
        Log.i("LiveTest", "RESULT GOES ON");
        stillOpen();
    }

=======
>>>>>>> ai/android-player-crash
    private void shell(String cmd) throws Exception {
        ParcelFileDescriptor p = in.getUiAutomation().executeShellCommand(cmd);
        try (InputStream s = new ParcelFileDescriptor.AutoCloseInputStream(p)) { while (s.read() >= 0) { /* until done */ } }
    }
}
