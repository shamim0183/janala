package net.janala.app;

import android.app.Activity;
import android.os.Handler;
import android.os.Looper;

import java.lang.ref.WeakReference;

/**
 * One Janala player at a time (issue #92). A player left in the picture-in-picture window kept playing when the
 * viewer started another video, so both played together. Now the plugin asks the old player to save its spot and
 * close first, and only then opens the new one. Waiting for the old player's result also keeps Capacitor from
 * handing that result to the new video's call.
 */
final class PlayerSlot {
    /** a player screen that can be closed for a new video */
    interface Player {
        /** pause, report the position (reason "replaced") and finish */
        void finishReplaced();
    }

    private static final Handler ui = new Handler(Looper.getMainLooper());
    private static WeakReference<Activity> current = new WeakReference<>(null);
    private static Runnable pending;
    private static final Runnable RUN = PlayerSlot::runPending;

    private PlayerSlot() { }

    static void opened(Activity a) {
        current = new WeakReference<>(a);
        NativePlayerPlugin.pageQuiet(true);
    }

    static void closed(Activity a) {
        if (current.get() == a) {
            current = new WeakReference<>(null);
            NativePlayerPlugin.pageQuiet(false);
        }
        // the result normally comes first; this covers a player that closed without one
        if (pending != null) ui.postDelayed(RUN, 300);
    }

    /** the old player's result reached the plugin: the new video can start now */
    static void resultDelivered() {
        ui.post(RUN);
    }

    /** close a player that is still open (e.g. in the PiP window), then run {@code then} on the main thread */
    static void replaceThen(Runnable then) {
        ui.post(() -> {
            Activity a = current.get();
            if (a == null || a.isFinishing() || a.isDestroyed() || !(a instanceof Player)) {
                current = new WeakReference<>(null);
                then.run();
                return;
            }
            runPending(); // an older request that never ran: start it now rather than lose it
            pending = then;
            try { ((Player) a).finishReplaced(); } catch (Throwable e) { a.finish(); }
            ui.postDelayed(RUN, 3000); // never leave the viewer waiting
        });
    }

    private static void runPending() {
        ui.removeCallbacks(RUN);
        Runnable r = pending;
        pending = null;
        if (r != null) r.run();
    }
}
