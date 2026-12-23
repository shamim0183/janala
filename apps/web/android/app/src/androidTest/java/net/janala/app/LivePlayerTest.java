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
        String[] keys = new String[channels.length], names = new String[channels.length], logos = new String[channels.length], urls = new String[channels.length];
        int[] at = new int[channels.length];
        for (int i = 0; i < at.length; i++) { keys[i] = "" + i; names[i] = "Channel " + i; logos[i] = ""; urls[i] = streams.url(channels[i][0]); at[i] = i; }
        LiveChans.put(new LiveChans(keys, names, logos, urls, new String[] { "All" }, new int[][] { at }, 0));
        Intent i = new Intent(in.getTargetContext(), JanalaVlcActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .putExtra("url", streams.url(channels[0][0])).putExtra("title", names[0]).putExtra("lang", "en").putExtra("liveAlt", channels[0].length > 1);
        if (opener != null) {
            i.setFlags(0);
            Instrumentation.ActivityMonitor mon = in.addMonitor(JanalaVlcActivity.class.getName(), null, false);
            in.runOnMainSync(() -> opener.startActivityForResult(i, 77));
            player = (JanalaVlcActivity) in.waitForMonitor(mon);
        } else player = (JanalaVlcActivity) in.startActivitySync(i);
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
        open(new String[] { "good" }, new String[] { "slow" }, new String[] { "dead" });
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

    private String out(String cmd) throws Exception {
        ParcelFileDescriptor p = in.getUiAutomation().executeShellCommand(cmd);
        java.io.ByteArrayOutputStream o = new java.io.ByteArrayOutputStream();
        try (InputStream s = new ParcelFileDescriptor.AutoCloseInputStream(p)) { byte[] b = new byte[8192]; for (int n; (n = s.read(b)) > 0; ) o.write(b, 0, n); }
        return o.toString();
    }
    @Test public void thePageBehindThePlayer_1fromPage() throws Exception { behind(true); }
    @Test public void thePageBehindThePlayer_2newTask() throws Exception { behind(false); }
    private MainActivity opener;
    private void behind(boolean fromPage) throws Exception {
        Log.i("LiveTest", "RESULT opened from the page: " + fromPage);
        MainActivity page = (MainActivity) in.startActivitySync(new Intent(in.getTargetContext(), MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        SystemClock.sleep(10_000);
        android.webkit.WebView w = page.getBridge().getWebView();
        in.runOnMainSync(() -> w.evaluateJavascript("window.__n=0;setInterval(()=>__n++,1000);0", null));
        opener = fromPage ? page : null;
        open(new String[] { "good" });
        Log.i("LiveTest", "RESULT tasks " + page.getTaskId() + " " + player.getTaskId());
        long from = SystemClock.uptimeMillis();
        for (int i = 0; i < 11; i++) {
            SystemClock.sleep(15_000);
            long at = SystemClock.uptimeMillis();
            in.runOnMainSync(() -> w.evaluateJavascript("document.visibilityState+' '+__n+' '+location.href", v -> Log.i("LiveTest", "RESULT asked at " + (at - from) / 1000 + " s, answered after " + (SystemClock.uptimeMillis() - at) + " ms: " + v)));
            Runtime r = Runtime.getRuntime();
            Log.i("LiveTest", "RESULT heap " + ((r.totalMemory() - r.freeMemory()) >> 20) + " of " + (r.maxMemory() >> 20) + " MB, page destroyed: " + page.isDestroyed());
        }
        Log.i("LiveTest", "RESULT " + out("uptime").trim() + " renderer policy " + w.getRendererRequestedPriority() + " " + w.getRendererPriorityWaivedWhenNotVisible());
        in.runOnMainSync(page::finish);
    }

    private void shell(String cmd) throws Exception {
        ParcelFileDescriptor p = in.getUiAutomation().executeShellCommand(cmd);
        try (InputStream s = new ParcelFileDescriptor.AutoCloseInputStream(p)) { while (s.read() >= 0) { /* until done */ } }
    }
}
