package net.janala.app;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import android.view.KeyEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;

import androidx.annotation.OptIn;
import androidx.media3.common.C;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MimeTypes;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.exoplayer.DefaultRenderersFactory;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.ui.AspectRatioFrameLayout;
import androidx.media3.ui.PlayerView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;

/**
 * Janala's own full-screen player for Android phones and Android TV (Media3 / ExoPlayer, free & open source).
 * Plays MKV / MP4 / HLS, HEVC where the device supports it, and lets the viewer switch the audio
 * language and subtitles that are INSIDE the file (gear and CC buttons), plus .srt/.vtt files from the server.
 */
@OptIn(markerClass = UnstableApi.class)
public class JanalaPlayerActivity extends Activity {
    private ExoPlayer player;
    private PlayerView view;
    private boolean triedOnce = false;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);

        Intent in = getIntent();
        String url = in.getStringExtra("url");
        String title = in.getStringExtra("title");
        long startMs = in.getLongExtra("startMs", 0);

        DefaultRenderersFactory renderers = new DefaultRenderersFactory(this)
                .setEnableDecoderFallback(true)
                .setExtensionRendererMode(DefaultRenderersFactory.EXTENSION_RENDERER_MODE_PREFER);
        player = new ExoPlayer.Builder(this, renderers)
                .setSeekBackIncrementMs(10_000)
                .setSeekForwardIncrementMs(10_000)
                .build();
        // prefer Bangla, then English audio/subtitles when the file has several
        player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon()
                .setPreferredAudioLanguages("bn", "ben", "hi", "en")
                .setPreferredTextLanguages("en", "bn")
                .build());

        view = new PlayerView(this);
        view.setBackgroundColor(Color.BLACK);
        view.setPlayer(player);
        view.setShowSubtitleButton(true);
        view.setShowNextButton(false);
        view.setShowPreviousButton(false);
        view.setShowFastForwardButton(true);
        view.setShowRewindButton(true);
        view.setControllerShowTimeoutMs(3500);
        view.setResizeMode(AspectRatioFrameLayout.RESIZE_MODE_FIT);
        view.setKeepScreenOn(true);
        setContentView(view, new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));

        MediaItem.Builder item = new MediaItem.Builder().setUri(Uri.parse(url));
        if (url != null && url.contains(".m3u8")) item.setMimeType(MimeTypes.APPLICATION_M3U8);
        List<MediaItem.SubtitleConfiguration> subs = new ArrayList<>();
        try {
            JSONArray arr = new JSONArray(in.getStringExtra("subs") == null ? "[]" : in.getStringExtra("subs"));
            for (int i = 0; i < arr.length(); i++) {
                JSONObject s = arr.getJSONObject(i);
                String su = s.getString("url");
                String lower = su.toLowerCase();
                String mime = lower.endsWith(".vtt") ? MimeTypes.TEXT_VTT : (lower.endsWith(".ass") || lower.endsWith(".ssa")) ? MimeTypes.TEXT_SSA : MimeTypes.APPLICATION_SUBRIP;
                subs.add(new MediaItem.SubtitleConfiguration.Builder(Uri.parse(su)).setMimeType(mime).setLabel(s.optString("label", "Subtitle"))
                        .setSelectionFlags(i == 0 ? C.SELECTION_FLAG_DEFAULT : 0).build());
            }
        } catch (Exception ignored) { }
        item.setSubtitleConfigurations(subs);
        if (title != null) item.setMediaMetadata(new androidx.media3.common.MediaMetadata.Builder().setTitle(title).build());

        player.addListener(new Player.Listener() {
            @Override public void onPlayerError(PlaybackException error) {
                if (!triedOnce) { triedOnce = true; player.prepare(); player.play(); return; }
                finishWith("error:" + error.getErrorCodeName());
            }
            @Override public void onPlaybackStateChanged(int s) {
                if (s == Player.STATE_ENDED) finishWith("ended");
            }
        });
        player.setMediaItem(item.build(), startMs);
        player.prepare();
        player.play();
    }

    @Override
    public boolean dispatchKeyEvent(KeyEvent e) {
        // TV remote: OK / play-pause keys work even when the controls are hidden
        if (e.getAction() == KeyEvent.ACTION_DOWN && !view.isControllerFullyVisible()) {
            int k = e.getKeyCode();
            if (k == KeyEvent.KEYCODE_DPAD_CENTER || k == KeyEvent.KEYCODE_ENTER || k == KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE) {
                if (player.isPlaying()) player.pause(); else player.play();
                view.showController();
                return true;
            }
            if (k == KeyEvent.KEYCODE_DPAD_LEFT) { player.seekBack(); view.showController(); return true; }
            if (k == KeyEvent.KEYCODE_DPAD_RIGHT) { player.seekForward(); view.showController(); return true; }
        }
        return view.dispatchKeyEvent(e) || super.dispatchKeyEvent(e);
    }

    private void finishWith(String reason) {
        Intent out = new Intent();
        if (player != null) {
            out.putExtra("position", player.getCurrentPosition());
            out.putExtra("duration", player.getDuration() == C.TIME_UNSET ? 0 : player.getDuration());
        }
        out.putExtra("reason", reason);
        setResult(RESULT_OK, out);
        finish();
    }

    @Override public void onBackPressed() { finishWith("back"); }

    @Override protected void onPause() { super.onPause(); if (player != null) player.pause(); }

    @Override protected void onDestroy() {
        if (player != null) { player.release(); player = null; }
        super.onDestroy();
    }
}
