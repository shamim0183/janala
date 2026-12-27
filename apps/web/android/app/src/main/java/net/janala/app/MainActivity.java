package net.janala.app;

import android.app.UiModeManager;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.os.Bundle;
import android.os.SystemClock;
import android.webkit.RenderProcessGoneDetail;
import android.webkit.WebSettings;
import android.webkit.WebView;
import com.getcapacitor.BridgeActivity;
import com.getcapacitor.WebViewListener;

public class MainActivity extends BridgeActivity {
    @Override
    public void onCreate(Bundle savedInstanceState) {
        ProblemLog.install(this); // before anything else, so a crash at start is kept too
        registerPlugin(ProblemsPlugin.class);
        registerPlugin(ExternalPlayerPlugin.class);
        registerPlugin(NativePlayerPlugin.class);
        registerPlugin(ScreenPlugin.class);
        registerPlugin(ApkUpdatePlugin.class);
        registerPlugin(DownloadsPlugin.class);
        registerPlugin(MatchNotifyPlugin.class);
        registerPlugin(QrScanPlugin.class);
        super.onCreate(savedInstanceState);
        NativePlayerPlugin.captureVideoIntent(this, getIntent());
        this.bridge.addWebViewListener(new WebViewListener() {
            @Override public boolean onRenderProcessGone(WebView w, RenderProcessGoneDetail d) { return pageEnded(d.didCrash()); }
        });
        // intro sound + auto-play next video without an extra tap
        WebSettings ws = this.bridge.getWebView().getSettings();
        ws.setMediaPlaybackRequiresUserGesture(false);
        // Android TV boxes often look like phones to the web app: say so in the user agent so it
        // switches to the TV layout and remote-control navigation
        UiModeManager ui = (UiModeManager) getSystemService(UI_MODE_SERVICE);
        boolean tv = (ui != null && ui.getCurrentModeType() == Configuration.UI_MODE_TYPE_TELEVISION)
            || getPackageManager().hasSystemFeature(PackageManager.FEATURE_LEANBACK);
        if (tv && !ws.getUserAgentString().contains("Android TV")) {
            ws.setUserAgentString(ws.getUserAgentString() + " Android TV");
            this.bridge.getWebView().reload();
        }
    }

    // ── the page's own process ended ──
    // Android runs the page in a process of its own and ends it when memory is short, mostly while a player is on top of it;
    // it can also crash. Unless the app says that it copes, Android then closes the whole app, the playing video too.
    /** the page is dead and has to be built again */
    boolean pageGone = false;
    private boolean resumed = false;
    private static long lastEnd = -60_000;

    private boolean pageEnded(boolean crashed) {
        JanalaVlcActivity a = JanalaVlcActivity.front.get();
        boolean video = a != null && !a.isFinishing();
        // out of memory while in the background is normal
        if (crashed || resumed || video) ProblemLog.note(this, "crash", crashed ? "android: the page's process crashed" : "android: the page's process closed, memory full", "");
        long now = SystemClock.elapsedRealtime();
        boolean again = resumed && now - lastEnd < 20_000; // it dies at every start: no endless loop, the app closes as before
        lastEnd = now;
        if (again) return false;
        pageGone = true;
        if (resumed) getWindow().getDecorView().post(this::newPage);
        return true;
    }

    private void newPage() {
        if (pageGone && !isFinishing() && !isDestroyed()) recreate();
    }

    @Override public void onResume() {
        super.onResume();
        resumed = true;
        // a player was on top: only now, so the video is never disturbed (LastSpot keeps its place for the new page)
        if (pageGone) getWindow().getDecorView().post(this::newPage);
    }

    @Override public void onPause() {
        resumed = false;
        super.onPause();
    }

    /** "Open with Janala" while the app is already running */
    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        NativePlayerPlugin.captureVideoIntent(this, intent);
    }
}
