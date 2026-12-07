package net.janala.app;

import android.content.ComponentName;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;

import androidx.activity.result.ActivityResult;

import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.ActivityCallback;
import com.getcapacitor.annotation.CapacitorPlugin;

import org.json.JSONObject;

/** Opens Janala's player (VLC engine, ExoPlayer as fallback) and returns where the viewer stopped (for "Continue watching"). */
@CapacitorPlugin(name = "NativePlayer")
public class NativePlayerPlugin extends Plugin {
    @PluginMethod
    public void play(PluginCall call) {
        String url = call.getString("url");
        if (url == null || !(url.startsWith("http://") || url.startsWith("https://"))) {
            call.reject("Invalid url");
            return;
        }
        String engine = call.getString("engine", "vlc");
        // the viewer's own player app (Settings → Player)
        if ("mx".equals(engine) || "vlcapp".equals(engine) || "ask".equals(engine)) {
            playExternal(call, engine, url);
            return;
        }
        // VLC engine plays almost everything; "exo" asks for the older ExoPlayer screen
        boolean exo = "exo".equals(engine);
        Intent i = new Intent(getContext(), exo ? JanalaPlayerActivity.class : JanalaVlcActivity.class);
        i.putExtra("url", url);
        i.putExtra("title", call.getString("title", ""));
        i.putExtra("hasNext", Boolean.TRUE.equals(call.getBoolean("hasNext", false)));
        i.putExtra("lang", call.getString("lang", "en"));
        i.putExtra("startMs", (long) (call.getDouble("startSec", 0.0) * 1000));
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
        startActivityForResult(call, i, "onDone");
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
        if (call == null) return;
        JSObject ret = new JSObject();
        Intent d = result.getData();
        ret.put("position", d == null ? 0 : d.getLongExtra("position", 0) / 1000.0);
        ret.put("duration", d == null ? 0 : d.getLongExtra("duration", 0) / 1000.0);
        ret.put("reason", d == null ? "back" : d.getStringExtra("reason"));
        call.resolve(ret);
    }
}
