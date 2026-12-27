package net.janala.app;

import android.content.ComponentName;
import android.content.Intent;
import android.database.Cursor;
import android.net.Uri;
import android.os.Bundle;
import android.provider.OpenableColumns;

import androidx.activity.result.ActivityResult;

import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.ActivityCallback;
import com.getcapacitor.annotation.CapacitorPlugin;

import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.lang.ref.WeakReference;

/** Opens Janala's player (VLC engine, ExoPlayer as fallback) and returns where the viewer stopped (for "Continue watching"). */
@CapacitorPlugin(name = "NativePlayer")
public class NativePlayerPlugin extends Plugin {
    @PluginMethod
    public void play(PluginCall call) {
        String url = call.getString("url");
        // http(s): the servers; content://: a video picked from this phone (My videos)
        boolean local = url != null && url.startsWith("content://");
        if (url == null || !(url.startsWith("http://") || url.startsWith("https://") || local)) {
            call.reject("Invalid url");
            return;
        }
        // another app couldn't read our content:// grant: always Janala's own player for local files
        String engine = local ? "vlc" : call.getString("engine", "vlc");
        // the viewer's own player app (Settings → Player)
        if ("mx".equals(engine) || "vlcapp".equals(engine) || "ask".equals(engine)) {
            playExternal(call, engine, url);
            return;
        }
        // VLC engine plays almost everything; "exo" asks for the older ExoPlayer screen
        boolean exo = "exo".equals(engine);
        Intent i = new Intent(getContext(), exo ? JanalaPlayerActivity.class : JanalaVlcActivity.class);
        i.putExtra("url", url);
        // which video this is (the app's progress key): the viewer's own subtitle is kept per video (#91)
        i.putExtra("key", call.getString("key", url));
        i.putExtra("title", call.getString("title", ""));
        // language order / blocked languages (#16), "eng,ben" style; empty = the player's old defaults
        for (String k : new String[] { "audioLangs", "audioBlock", "subLangs", "subBlock" }) i.putExtra(k, call.getString(k, ""));
        i.putExtra("hasNext", Boolean.TRUE.equals(call.getBoolean("hasNext", false)));
        // live TV: another server has this channel too, so a copy that fails or keeps stalling can close (the page opens the next)
        i.putExtra("liveAlt", Boolean.TRUE.equals(call.getBoolean("liveAlt", false)));
        i.putExtra("lang", call.getString("lang", "en"));
        i.putExtra("startMs", (long) (call.getDouble("startSec", 0.0) * 1000));
        // Settings → default speed (#148); 1 = normal
        i.putExtra("speed", call.getDouble("speed", 1.0).floatValue());
        JSArray subs = call.getArray("subs", new JSArray());
        i.putExtra("subs", subs.toString());
        // other versions of the same video (4K / 1080p / 720p …): the player lists them, a pick comes back as "quality:N"
        try {
            JSArray q = call.getArray("qualities", new JSArray());
            String[] ql = new String[q.length()];
            for (int k = 0; k < ql.length; k++) ql[k] = q.getString(k);
            i.putExtra("qualities", ql);
        } catch (Exception ignored) {
        }
        i.putExtra("qualityCur", call.getInt("qualityCur", 0));
        // live TV: the channels to move through inside the player (#173)
        final LiveChans chans = exo ? null : LiveChans.parse(call.getObject("live"));
        // Android saves the call's data when the page behind the player stops, and closes the app when that is over 1 MB
        call.getData().remove("live");
        // a player still open (PiP window) closes first and saves its spot, then this one opens (#92)
        PlayerSlot.replaceThen(() -> {
            LiveChans.put(chans);
            startActivityForResult(call, i, "onDone");
        });
    }

    /** the video that was open when the app was closed, once; empty = none */
    @PluginMethod
    public void lastSpot(PluginCall call) { call.resolve(LastSpot.take(getContext())); }

    private static WeakReference<NativePlayerPlugin> self = new WeakReference<>(null);

    @Override public void load() { self = new WeakReference<>(this); }

    /** the live player's questions to the page (LivePlayerTest answers them itself) */
    interface Page {
        /**
         * The address to play now, answered with liveOpen. why = null: the viewer picked this channel (playedMs: how long the one
         * before it showed a picture). Otherwise the copy that
         * plays failed: the next one, or an empty address when none is left.
         */
        void ask(String key, int n, String why, long playedMs);
    }

    /** a heart pressed in the full-screen list: the page keeps the favourites */
    static void fav(String key, boolean on) {
        NativePlayerPlugin p = self.get();
        if (p == null) return;
        JSObject o = new JSObject();
        o.put("key", key);
        o.put("on", on);
        p.notifyListeners("liveFav", o);
    }

    static Page page = (key, n, why, playedMs) -> {
        NativePlayerPlugin p = self.get();
        if (p == null) return;
        JSObject o = new JSObject();
        o.put("key", key);
        o.put("n", n);
        if (why != null) o.put("why", why);
        o.put("playedMs", playedMs);
        p.notifyListeners("liveTune", o);
    };

    /**
     * The page behind the full-screen live player still finds the next channel's address and checks channels. Android stops
     * a page nobody sees after about two minutes (measured: a 4 s timer took 100 to 160 s, later no answer at all), so the
     * page is told that it is on screen as long as the player is.
     */
    static void pageAwake(boolean on) {
        NativePlayerPlugin p = self.get();
        if (p == null || p.getBridge() == null || (p.getActivity() instanceof MainActivity && ((MainActivity) p.getActivity()).pageGone)) return;
        android.webkit.WebView w = p.getBridge().getWebView();
        if (w != null) w.post(() -> w.dispatchWindowVisibilityChanged(on ? android.view.View.VISIBLE : android.view.View.GONE));
    }

    /**
     * The page's background music (bgMusic.ts) stops while a player is open. Android gives the sound to whoever asked last, so
     * music that starts behind the player would pause the video, just as another app's would (SoundFocus).
     */
    static void pageQuiet(boolean on) {
        NativePlayerPlugin p = self.get();
        if (p == null || p.getBridge() == null || (p.getActivity() instanceof MainActivity && ((MainActivity) p.getActivity()).pageGone)) return;
        android.webkit.WebView w = p.getBridge().getWebView();
        if (w != null) w.post(() -> w.evaluateJavascript("dispatchEvent(new CustomEvent('janala-player',{detail:" + on + "}))", null));
    }

    @PluginMethod
    public void liveOpen(PluginCall call) {
        String url = call.getString("url");
        JanalaVlcActivity a = JanalaVlcActivity.front.get();
        if (a != null && "".equals(url)) {
            int n = call.getInt("n", 0);
            a.runOnUiThread(() -> a.liveNone(n));
        } else if (a != null && url != null && (url.startsWith("http://") || url.startsWith("https://"))) {
            int n = call.getInt("n", 0);
            boolean alt = Boolean.TRUE.equals(call.getBoolean("liveAlt", false));
            a.runOnUiThread(() -> a.liveOpen(n, url, alt));
        }
        call.resolve();
    }

    // ── backup file (#148): saved where the viewer chooses ──
    private String textToSave;

    @PluginMethod
    public void saveText(PluginCall call) {
        Intent i = new Intent(Intent.ACTION_CREATE_DOCUMENT);
        i.addCategory(Intent.CATEGORY_OPENABLE);
        i.setType("application/json");
        i.putExtra(Intent.EXTRA_TITLE, call.getString("name", "janala-backup.json"));
        // not left in the call: Android saves its data while the file picker is open (1 MB at most)
        textToSave = call.getString("text");
        call.getData().remove("text");
        try {
            startActivityForResult(call, i, "onTextPlace");
        } catch (Exception e) {
            call.reject("No file picker on this device", "unsupported");
        }
    }

    @ActivityCallback
    private void onTextPlace(PluginCall call, ActivityResult result) {
        if (call == null) return;
        Uri u = result.getData() == null ? null : result.getData().getData();
        String text = textToSave;
        textToSave = null;
        if (u == null) {
            call.reject("cancelled", "cancel");
            return;
        }
        // "wt": choosing an older, longer backup must not leave its end behind the new one
        try (OutputStream os = getContext().getContentResolver().openOutputStream(u, "wt")) {
            if (os == null || text == null) throw new Exception("nothing to write");
            os.write(text.getBytes(java.nio.charset.StandardCharsets.UTF_8));
        } catch (Exception e) {
            call.reject("Could not save the file", "failed");
            return;
        }
        call.resolve();
    }

    private static final String MX_PRO = "com.mxtech.videoplayer.pro", MX_FREE = "com.mxtech.videoplayer.ad", VLC = "org.videolan.vlc";

    private boolean installed(String pkg) {
        try {
            getContext().getPackageManager().getPackageInfo(pkg, 0);
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    /** MX Player / VLC app / Android's "Open with": starts where the viewer left off and reports back where they stopped. */
    private void playExternal(PluginCall call, String engine, String url) {
        Intent i = new Intent(Intent.ACTION_VIEW);
        i.setDataAndType(Uri.parse(url), url.contains(".m3u8") ? "application/x-mpegURL" : "video/*");
        String title = call.getString("title", "Janala");
        long startMs = (long) (call.getDouble("startSec", 0.0) * 1000);
        i.putExtra("title", title);
        i.putExtra("android.intent.extra.TITLE", title);
        i.putExtra("return_result", true); // MX: send back the position
        try {
            JSArray subs = call.getArray("subs", new JSArray());
            int n = subs.length();
            if (n > 0) {
                Uri[] su = new Uri[n];
                String[] sn = new String[n];
                for (int k = 0; k < n; k++) {
                    JSONObject o = subs.getJSONObject(k);
                    su[k] = Uri.parse(o.getString("url"));
                    sn[k] = o.optString("label", "Subtitle " + (k + 1));
                }
                i.putExtra("subs", su);           // MX: all subtitles
                i.putExtra("subs.name", sn);
                i.putExtra("subtitles_location", su[0].toString()); // VLC: one
            }
        } catch (Exception ignored) {
        }
        if ("mx".equals(engine)) {
            String pkg = installed(MX_PRO) ? MX_PRO : (installed(MX_FREE) ? MX_FREE : null);
            if (pkg == null) {
                call.reject("MX Player is not installed", "missing");
                return;
            }
            i.setPackage(pkg);
            i.putExtra("position", (int) startMs); // MX: int ms
        } else if ("vlcapp".equals(engine)) {
            if (!installed(VLC)) {
                call.reject("VLC is not installed", "missing");
                return;
            }
            i.setComponent(new ComponentName(VLC, "org.videolan.vlc.gui.video.VideoPlayerActivity"));
            i.putExtra("position", startMs); // VLC: long ms
            i.putExtra("from_start", false);
        } else {
            i = Intent.createChooser(i, title);
        }
        try {
            startActivityForResult(call, i, "onExternal");
        } catch (Exception e) {
            call.reject("No video player installed", "missing");
        }
    }

    @ActivityCallback
    private void onExternal(PluginCall call, ActivityResult result) {
        if (call == null) return;
        double pos = 0, dur = 0;
        String reason = "back";
        Intent d = result.getData();
        Bundle b = d == null ? null : d.getExtras();
        if (b != null) {
            Object p = b.get("position"), du = b.get("duration");      // MX (int ms)
            if (p == null) p = b.get("extra_position");                  // VLC (long ms)
            if (du == null) du = b.get("extra_duration");
            if (p instanceof Number) pos = ((Number) p).longValue() / 1000.0;
            if (du instanceof Number) dur = ((Number) du).longValue() / 1000.0;
            if ("playback_completion".equals(b.getString("end_by"))) reason = "ended";
        }
        JSObject ret = new JSObject();
        ret.put("position", pos);
        ret.put("duration", dur);
        ret.put("reason", reason);
        call.resolve(ret);
    }

    @ActivityCallback
    private void onDone(PluginCall call, ActivityResult result) {
        PlayerSlot.resultDelivered(); // a new video waiting for this player to close can start now
        if (call == null) return; // the page was started again meanwhile: LastSpot still has it
        Intent d = result.getData();
        // the page behind the player is dead: the new one asks LastSpot
        if (getActivity() instanceof MainActivity && ((MainActivity) getActivity()).pageGone) return;
        if (d != null) LastSpot.clear(getContext());
        JSObject ret = new JSObject();
        ret.put("position", d == null ? 0 : d.getLongExtra("position", 0) / 1000.0);
        ret.put("duration", d == null ? 0 : d.getLongExtra("duration", 0) / 1000.0);
        ret.put("reason", d == null ? "back" : d.getStringExtra("reason"));
        call.resolve(ret);
    }

    // ── My videos: "Open with Janala" from another app ──────────────────────────────────
    /** a video another app asked us to open; kept until the web app takes it ("pendingVideo") */
    private static volatile JSObject pendingVideo;

    static void captureVideoIntent(android.app.Activity a, Intent i) {
        if (i == null || !Intent.ACTION_VIEW.equals(i.getAction())) return;
        Uri u = i.getData();
        if (u == null || !("content".equals(u.getScheme()) || "file".equals(u.getScheme()))) return;
        String type = i.getType() != null ? i.getType() : a.getContentResolver().getType(u);
        if (type == null || !type.startsWith("video/")) return;
        try {
            if ((i.getFlags() & Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION) != 0) {
                a.getContentResolver().takePersistableUriPermission(u, Intent.FLAG_GRANT_READ_URI_PERMISSION);
            }
        } catch (Exception ignored) {
        }
        String name = null;
        Long size = null;
        try (Cursor c = a.getContentResolver().query(u, new String[]{OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE}, null, null, null)) {
            if (c != null && c.moveToFirst()) {
                int ni = c.getColumnIndex(OpenableColumns.DISPLAY_NAME), si = c.getColumnIndex(OpenableColumns.SIZE);
                if (ni >= 0) name = c.getString(ni);
                if (si >= 0 && !c.isNull(si)) size = c.getLong(si);
            }
        } catch (Exception ignored) {
        }
        JSObject v = new JSObject();
        v.put("uri", u.toString());
        v.put("name", name != null ? name : (u.getLastPathSegment() != null ? u.getLastPathSegment() : "Video"));
        if (size != null) v.put("size", size);
        pendingVideo = v;
        i.setData(null); // handled: not again after a rotation
    }

    @PluginMethod
    public void pendingVideo(PluginCall call) {
        JSObject v = pendingVideo;
        pendingVideo = null;
        call.resolve(v != null ? v : new JSObject());
    }

    // ── My videos: pick a video / subtitle from this phone ───────────────────────────────
    /** the system picker for a video: no copy (content:// + a lasting read grant) */
    @PluginMethod
    public void pickVideo(PluginCall call) {
        Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        i.addCategory(Intent.CATEGORY_OPENABLE);
        i.setType("video/*");
        i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
        try {
            startActivityForResult(call, i, "onVideoPicked");
        } catch (Exception e) {
            call.reject("No file picker on this device", "unsupported"); // some Android TVs
        }
    }

    @ActivityCallback
    private void onVideoPicked(PluginCall call, ActivityResult result) {
        if (call == null) return;
        Intent d = result.getData();
        Uri u = d == null ? null : d.getData();
        if (u == null) {
            call.reject("cancelled", "cancel");
            return;
        }
        try {
            getContext().getContentResolver().takePersistableUriPermission(u, Intent.FLAG_GRANT_READ_URI_PERMISSION);
        } catch (Exception ignored) {
        }
        JSObject ret = new JSObject();
        ret.put("uri", u.toString());
        String[] ns = nameAndSize(u);
        ret.put("name", ns[0] != null ? ns[0] : "Video");
        if (ns[1] != null) ret.put("size", Long.parseLong(ns[1]));
        call.resolve(ret);
    }

    /** 48 at once: a server check asks 40, and one whose name lookup hangs must not stop the rest */
    private static final java.util.concurrent.ThreadPoolExecutor ASKS = new java.util.concurrent.ThreadPoolExecutor(
        48, 48, 20, java.util.concurrent.TimeUnit.SECONDS, new java.util.concurrent.LinkedBlockingQueue<>());
    static { ASKS.allowCoreThreadTimeOut(true); }

    /** the start of a live server's answer, see LiveAsk */
    @PluginMethod
    public void ask(PluginCall call) {
        String url = call.getString("url", "");
        java.util.Map<String, String> send = new java.util.HashMap<>();
        JSObject h = call.getObject("headers", new JSObject());
        for (java.util.Iterator<String> i = h.keys(); i.hasNext(); ) {
            String k = i.next();
            send.put(k, h.optString(k));
        }
        ASKS.execute(() -> {
            try {
                LiveAsk r = LiveAsk.go(url, call.getString("method", "GET"), send, call.getInt("timeoutMs", 4000), call.getInt("maxBytes", 4096));
                JSObject hs = new JSObject();
                for (java.util.Map.Entry<String, String> e : r.headers.entrySet()) hs.put(e.getKey(), e.getValue());
                call.resolve(new JSObject().put("status", r.status).put("url", r.url).put("headers", hs).put("text", r.text));
            } catch (Exception e) {
                call.reject(String.valueOf(e.getMessage()), "no-answer");
            }
        });
    }

    /** a subtitle file: small, so it is copied into the app (VLC reads a plain file best) */
    @PluginMethod
    public void pickSubtitle(PluginCall call) {
        Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        i.addCategory(Intent.CATEGORY_OPENABLE);
        i.setType("*/*"); // phones have no MIME type for .srt / .ass
        try {
            startActivityForResult(call, i, "onSubtitlePicked");
        } catch (Exception e) {
            call.reject("No file picker on this device", "unsupported");
        }
    }

    @ActivityCallback
    private void onSubtitlePicked(PluginCall call, ActivityResult result) {
        if (call == null) return;
        Intent d = result.getData();
        Uri u = d == null ? null : d.getData();
        if (u == null) {
            call.reject("cancelled", "cancel");
            return;
        }
        String name = nameAndSize(u)[0];
        if (name == null) name = "subtitle.srt";
        try {
            File dir = new File(getContext().getFilesDir(), "subs");
            if (!dir.exists()) dir.mkdirs();
            String safe = name.replaceAll("[^A-Za-z0-9._-]", "_");
            File out = new File(dir, System.currentTimeMillis() + "_" + safe);
            try (InputStream in = getContext().getContentResolver().openInputStream(u); OutputStream os = new FileOutputStream(out)) {
                if (in == null) throw new Exception("unreadable");
                byte[] buf = new byte[16384];
                long total = 0;
                int n;
                while ((n = in.read(buf)) > 0) {
                    total += n;
                    if (total > 8L * 1024 * 1024) throw new Exception("too big for a subtitle");
                    os.write(buf, 0, n);
                }
            }
            JSObject ret = new JSObject();
            ret.put("uri", Uri.fromFile(out).toString());
            ret.put("name", name);
            call.resolve(ret);
        } catch (Exception e) {
            call.reject("Could not read that file", "unsupported");
        }
    }

    private String[] nameAndSize(Uri u) {
        String name = null, size = null;
        try (Cursor c = getContext().getContentResolver().query(u, new String[]{OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE}, null, null, null)) {
            if (c != null && c.moveToFirst()) {
                int ni = c.getColumnIndex(OpenableColumns.DISPLAY_NAME), si = c.getColumnIndex(OpenableColumns.SIZE);
                if (ni >= 0) name = c.getString(ni);
                if (si >= 0 && !c.isNull(si)) size = String.valueOf(c.getLong(si));
            }
        } catch (Exception ignored) {
        }
        if (name == null) name = u.getLastPathSegment();
        return new String[]{name, size};
    }
}
