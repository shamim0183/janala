package net.janala.app;

import android.app.Activity;
import android.app.PictureInPictureParams;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.media.AudioManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.util.Rational;
import android.view.GestureDetector;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.TextView;

import androidx.annotation.OptIn;
import androidx.media3.common.C;
import androidx.media3.common.Format;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MimeTypes;
import androidx.media3.common.PlaybackException;
import androidx.media3.common.Player;
import androidx.media3.common.TrackSelectionOverride;
import androidx.media3.common.Tracks;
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
 * Janala's second engine (Media3 / ExoPlayer): used when VLC can't open a file. Same Janala Next
 * controls as the VLC player (NextChrome), same gestures, same result back to the app.
 */
@OptIn(markerClass = UnstableApi.class)
public class JanalaPlayerActivity extends Activity implements NextChrome.Host, PlayerSlot.Player {
    private ExoPlayer player;
    private PlayerView view;
    private NextChrome chrome;
    private boolean triedOnce = false, filled = false, hasNext = false;
    /** the viewer's own subtitle file (#91): per video; picker open → no PiP, play again after */
    private String videoKey;
    private boolean isLive, picking = false, playAfterPick = false, selectMine = false;
    /** #16: language order / blocked languages from Settings; checked once when the tracks are known */
    private String[] audioOrder = new String[0], audioBlock = new String[0], subOrder = new String[0], subBlock = new String[0];
    private boolean langDone = false, mineOn = false;
    private String[] qualities = new String[0];
    private int qualityCur = 0;
    private TextView hud;
    private AudioManager audio;
    private int mode = 0; // 0 none, 1 seek, 2 volume, 3 brightness
    private long seekStart, seekTo;
    private float startLevel;
    private int skipSecs = 0;
    private final android.os.Handler ui = new android.os.Handler(android.os.Looper.getMainLooper());
    private final Runnable hideHud = () -> { if (hud != null) hud.setVisibility(View.GONE); };
    private final Runnable hideControls = () -> setControls(false);
    private final Runnable resetSkip = () -> skipSecs = 0;
    /** films and episodes only */
    private LastSpot spot;
    /** a phone call pauses the video */
    private SoundFocus sound;
    /** the seek bar and time follow the video twice a second */
    private final Runnable tick = new Runnable() {
        @Override public void run() {
            if (player != null && chrome != null) {
                long d = player.getDuration();
                chrome.setTime(player.getCurrentPosition(), d == C.TIME_UNSET ? 0 : d);
                if (spot != null && player.isPlaying()) spot.playing(player.getCurrentPosition(), d == C.TIME_UNSET ? 0 : d);
            }
            ui.postDelayed(this, 500);
        }
    };

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        PlayerSlot.opened(this); // one player at a time (#92)
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        immersive();

        Intent in = getIntent();
        String url = in.getStringExtra("url");
        String title = in.getStringExtra("title");
        long startMs = in.getLongExtra("startMs", 0);
        hasNext = in.getBooleanExtra("hasNext", false);
        if (in.getStringArrayExtra("qualities") != null) qualities = in.getStringArrayExtra("qualities");
        qualityCur = in.getIntExtra("qualityCur", 0);
        boolean live = url != null && url.contains(".m3u8");
        isLive = live;
        audioOrder = MyLang.list(in.getStringExtra("audioLangs"));
        audioBlock = MyLang.list(in.getStringExtra("audioBlock"));
        subOrder = MyLang.list(in.getStringExtra("subLangs"));
        subBlock = MyLang.list(in.getStringExtra("subBlock"));
        videoKey = in.getStringExtra("key");
        spot = live ? null : new LastSpot(this, in);
        sound = new SoundFocus(this, new SoundFocus.Player() {
            @Override public boolean playing() { return player != null && player.getPlayWhenReady(); }
            @Override public void pause() { player.pause(); setControls(true); }
            @Override public void play() { if (player != null) player.play(); }
        });
        if (videoKey == null || videoKey.isEmpty()) videoKey = url;

        DefaultRenderersFactory renderers = new DefaultRenderersFactory(this)
                .setEnableDecoderFallback(true)
                .setExtensionRendererMode(DefaultRenderersFactory.EXTENSION_RENDERER_MODE_PREFER);
        player = new ExoPlayer.Builder(this, renderers).setSeekBackIncrementMs(10_000).setSeekForwardIncrementMs(10_000).build();
        // prefer Bangla, then Hindi / English audio when the file has several
        player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon()
                .setPreferredAudioLanguages("bn", "ben", "hi", "en")
                .setPreferredTextLanguages("en", "bn")
                .build());
        // the viewer's order from Settings (#16) replaces those defaults
        if (audioOrder.length > 0) player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon().setPreferredAudioLanguages(audioOrder).build());
        if (subOrder.length > 0) player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon().setPreferredTextLanguages(subOrder).build());

        view = new PlayerView(this);
        view.setBackgroundColor(Color.BLACK);
        view.setPlayer(player);
        view.setUseController(false); // our own controls (NextChrome) instead of Media3's
        view.setShowBuffering(PlayerView.SHOW_BUFFERING_NEVER);
        view.setResizeMode(AspectRatioFrameLayout.RESIZE_MODE_FIT);
        view.setKeepScreenOn(true);
        setSubLift(SubLift.get(this), false); // the remembered subtitle position (#120)
        applySubStyle(); // size and colour (#127)
        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        root.addView(view, match());

        chrome = new NextChrome(this, this, title, shortQuality(), hasNext, live, false);
        scaleIdx = Math.max(0, Math.min(SCALES.length - 1, getSharedPreferences("janala_player", MODE_PRIVATE).getInt("exo_scale", 0)));
        int rs = dp(72);
        root.addView(chrome.ring(), new FrameLayout.LayoutParams(rs, rs, Gravity.CENTER));
        root.addView(chrome.view, match());
        root.addView(chrome.lockLayer, match());
        applyScale(false);

        hud = new TextView(this);
        hud.setTextColor(Color.WHITE);
        hud.setTextSize(16);
        hud.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        hud.setGravity(Gravity.CENTER);
        hud.setPadding(dp(18), dp(10), dp(18), dp(10));
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(0x99000000);
        bg.setCornerRadius(dp(20));
        hud.setBackground(bg);
        hud.setVisibility(View.GONE);
        FrameLayout.LayoutParams hlp = new FrameLayout.LayoutParams(FrameLayout.LayoutParams.WRAP_CONTENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.TOP | Gravity.CENTER_HORIZONTAL);
        hlp.topMargin = dp(80);
        root.addView(hud, hlp);
        setContentView(root);
        audio = (AudioManager) getSystemService(AUDIO_SERVICE);
        setupGestures();

        MediaItem.Builder item = new MediaItem.Builder().setUri(Uri.parse(url));
        if (live) item.setMimeType(MimeTypes.APPLICATION_M3U8);
        List<MediaItem.SubtitleConfiguration> subs = new ArrayList<>();
        try {
            JSONArray arr = new JSONArray(in.getStringExtra("subs") == null ? "[]" : in.getStringExtra("subs"));
            for (int i = 0; i < arr.length(); i++) {
                JSONObject s = arr.getJSONObject(i);
                String su = s.getString("url");
                String lower = su.toLowerCase();
                String mime = lower.endsWith(".vtt") ? MimeTypes.TEXT_VTT : (lower.endsWith(".ass") || lower.endsWith(".ssa")) ? MimeTypes.TEXT_SSA : MimeTypes.APPLICATION_SUBRIP;
                subs.add(new MediaItem.SubtitleConfiguration.Builder(Uri.parse(su)).setMimeType(mime).setLabel(s.optString("label", "Subtitle")).build());
            }
        } catch (Exception ignored) { }
        // the viewer's own subtitle file loaded earlier for this video comes back on (#91)
        if (!live) {
            java.io.File mine = MySub.find(this, videoKey);
            if (mine != null) { subs.add(mySubConfig(mine)); selectMine = true; mineOn = true; }
        }
        item.setSubtitleConfigurations(subs);

        player.addListener(new Player.Listener() {
            @Override public void onPlayerError(PlaybackException error) {
                if (!triedOnce) { triedOnce = true; player.prepare(); player.play(); return; }
                finishWith("error:" + error.getErrorCodeName());
            }
            @Override public void onPlaybackStateChanged(int s) {
                chrome.setBuffering(s == Player.STATE_BUFFERING);
                if (s == Player.STATE_ENDED) finishWith(hasNext ? "next" : "ended");
                if (s == Player.STATE_READY) ui.postDelayed(checkSeekable, 2500);
            }
            @Override public void onVideoSizeChanged(androidx.media3.common.VideoSize s) {
                updateAutoPip(player != null && player.isPlaying()); // PiP takes the video's shape (#40)
            }
            @Override public void onTracksChanged(Tracks tracks) {
                if (selectMine) selectMyTrack(tracks);
                if (!langDone && !tracks.getGroups().isEmpty()) { langDone = true; avoidBlocked(tracks); }
                if (isLive && !tracks.getGroups().isEmpty()) chrome.setLiveTracks(choices(tracks, C.TRACK_TYPE_AUDIO) > 1, choices(tracks, C.TRACK_TYPE_TEXT) > 0);
            }
            @Override public void onPlayWhenReadyChanged(boolean on, int reason) { sound.playing(on); }
            @Override public void onIsPlayingChanged(boolean playing) {
                chrome.setPlaying(playing);
                updateAutoPip(playing);
                if (playing) bump(); else ui.removeCallbacks(hideControls);
            }
        });
        player.setMediaItem(item.build(), startMs);
        player.prepare();
        player.play();
        if (!live) {
            // the viewer's default speed (#148)
            rate = Math.max(0.5f, Math.min(2f, in.getFloatExtra("speed", 1f)));
            if (rate != 1f) player.setPlaybackSpeed(rate);
            chrome.setSpeed(rate);
        }
        chrome.setBuffering(true);
        setControls(true);
        ui.post(tick);
    }

    private String shortQuality() {
        if (qualities.length == 0) return "";
        String q = qualities[Math.max(0, Math.min(qualityCur, qualities.length - 1))];
        int cut = q.indexOf(" · ");
        return cut > 0 ? q.substring(0, cut) : q;
    }

    /** Some files (MKV without an index, servers without byte ranges) can't be seeked by ExoPlayer:
     *  hand over to the VLC player at the same spot instead. */
    private boolean handedOver = false;
    private final Runnable checkSeekable = () -> {
        if (handedOver || player == null || isFinishing()) return;
        if (player.isCurrentMediaItemLive()) return;
        if (!player.isCurrentMediaItemSeekable()) {
            handedOver = true;
            showHud("Can't seek in this file — opening it again…", 0);
            ui.postDelayed(() -> finishWith("unseekable"), 1200);
        }
    };

    // ── NextChrome.Host ──
    @Override public void back() { finishWith("back"); }

    @Override public void playPause() {
        if (player == null) return;
        if (player.isPlaying()) { player.pause(); setControls(true); } else { player.play(); bump(); }
    }

    @Override public void skip(int secs) {
        if (player == null) return;
        if (secs > 0) player.seekForward(); else player.seekBack();
        bump();
    }

    @Override public void seekTo(long ms) { if (player != null) player.seekTo(ms); }

    @Override public void quality() {
        if (qualities.length <= 1) { showHud("No other quality for this video", 1600); return; }
        chrome.pick("Quality", qualities, qualityCur, w -> { if (w != qualityCur) finishWith("quality:" + w); });
    }

    @Override public void tracks() {
        if (player == null) return;
        List<NextChrome.Row> rows = new ArrayList<>();
        List<NextChrome.Row> audioRows = trackRows(C.TRACK_TYPE_AUDIO);
        if (audioRows.size() > 1) { rows.add(NextChrome.Row.header("Audio")); rows.addAll(audioRows); }
        List<NextChrome.Row> textRows = trackRows(C.TRACK_TYPE_TEXT);
        boolean anyOn = false;
        for (NextChrome.Row r : textRows) anyOn |= r.on;
        rows.add(NextChrome.Row.header("Subtitles"));
        rows.add(NextChrome.Row.item("Off", !anyOn, () -> player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon().setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true).build())));
        rows.addAll(textRows);
        addMySubRow(rows);
        chrome.sheet("Audio & subtitles", rows);
    }

    /** the Audio button (#120) */
    @Override public void audio() {
        if (player == null) return;
        List<NextChrome.Row> rows = trackRows(C.TRACK_TYPE_AUDIO);
        if (rows.size() <= 1) rows.add(0, NextChrome.Row.header("This video has one audio track"));
        chrome.sheet("Audio", rows);
    }

    /** the Subtitles button (#120): tracks + position (Higher / Lower work with the TV remote) */
    @Override public void subtitles() {
        if (player == null) return;
        List<NextChrome.Row> rows = new ArrayList<>();
        List<NextChrome.Row> textRows = trackRows(C.TRACK_TYPE_TEXT);
        boolean anyOn = false;
        for (NextChrome.Row r : textRows) anyOn |= r.on;
        rows.add(NextChrome.Row.item("Off", !anyOn, () -> player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon().setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true).build())));
        rows.addAll(textRows);
        addMySubRow(rows);
        addStyleRows(rows);
        rows.add(NextChrome.Row.header("Subtitle position: " + SubLift.label(subLift, false)));
        rows.add(NextChrome.Row.item("▲ Higher", false, () -> { setSubLift(SubLift.step(subLift, true), true); subtitles(); }));
        rows.add(NextChrome.Row.item("▼ Lower", false, () -> { setSubLift(SubLift.step(subLift, false), true); subtitles(); }));
        if (subLift > 0) rows.add(NextChrome.Row.item("Reset", false, () -> { setSubLift(0f, true); subtitles(); }));
        rows.add(NextChrome.Row.header("Or press and hold the subtitles and drag"));
        chrome.sheet("Subtitles", rows);
    }

    // ── subtitle size and colour (#127), same choices as the VLC player ──
    private void addStyleRows(List<NextChrome.Row> rows) {
        int sz = SubStyle.size(this), co = SubStyle.color(this);
        rows.add(NextChrome.Row.header("Subtitle size: " + SubStyle.SIZE_EN[sz]));
        if (sz < SubStyle.SCALE.length - 1) rows.add(NextChrome.Row.item("A+ Bigger", false, () -> { SubStyle.save(this, sz + 1, co); applySubStyle(); subtitles(); }));
        if (sz > 0) rows.add(NextChrome.Row.item("A− Smaller", false, () -> { SubStyle.save(this, sz - 1, co); applySubStyle(); subtitles(); }));
        rows.add(NextChrome.Row.header("Subtitle colour"));
        for (int i = 0; i < SubStyle.COLOR.length; i++) {
            final int c = i;
            rows.add(NextChrome.Row.item(SubStyle.COLOR_EN[i], i == co, () -> { SubStyle.save(this, sz, c); applySubStyle(); subtitles(); }));
        }
    }

    private void applySubStyle() {
        if (view == null || view.getSubtitleView() == null) return;
        androidx.media3.ui.SubtitleView sv = view.getSubtitleView();
        androidx.media3.ui.CaptionStyleCompat d = androidx.media3.ui.CaptionStyleCompat.DEFAULT;
        sv.setStyle(new androidx.media3.ui.CaptionStyleCompat(0xFF000000 | SubStyle.COLOR[SubStyle.color(this)], d.backgroundColor, d.windowColor, d.edgeType, d.edgeColor, null));
        sv.setFractionalTextSize(androidx.media3.ui.SubtitleView.DEFAULT_TEXT_SIZE_FRACTION * SubStyle.SCALE[SubStyle.size(this)]);
    }

    // ── subtitle position (#120) ──
    private float subLift = 0f, liftFrom = 0f, liftY0 = -1f;

    private void setSubLift(float v, boolean save) {
        subLift = SubLift.clamp(v);
        if (view != null && view.getSubtitleView() != null) view.getSubtitleView().setBottomPaddingFraction(0.08f + subLift);
        if (save) SubLift.save(this, subLift);
    }

    // ── the viewer's own subtitle file (#91) ──
    private static final String MY_SUB_ID = "mysub";

    private MediaItem.SubtitleConfiguration mySubConfig(java.io.File f) {
        String n = f.getName().toLowerCase(java.util.Locale.ROOT);
        String mime = n.endsWith(".vtt") ? MimeTypes.TEXT_VTT : (n.endsWith(".ass") || n.endsWith(".ssa")) ? MimeTypes.TEXT_SSA : MimeTypes.APPLICATION_SUBRIP;
        return new MediaItem.SubtitleConfiguration.Builder(Uri.fromFile(f)).setId(MY_SUB_ID).setMimeType(mime)
                .setLabel(MySub.labelOf(f)).setSelectionFlags(C.SELECTION_FLAG_DEFAULT).build();
    }

    /** turn the viewer's own subtitle on once its track shows up */
    private void selectMyTrack(Tracks tracks) {
        for (Tracks.Group g : tracks.getGroups()) {
            if (g.getType() != C.TRACK_TYPE_TEXT) continue;
            for (int i = 0; i < g.length; i++) {
                String id = g.getTrackFormat(i).id;
                if (id == null || !id.endsWith(MY_SUB_ID)) continue;
                selectMine = false;
                player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon()
                        .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                        .setOverrideForType(new TrackSelectionOverride(g.getMediaTrackGroup(), i))
                        .build());
                return;
            }
        }
    }

    /** #16: a blocked audio language the player chose by itself → the first one that isn't; a blocked subtitle → off */
    private void avoidBlocked(Tracks tracks) {
        if (audioBlock.length == 0 && subBlock.length == 0) return;
        java.util.List<String> ab = java.util.Arrays.asList(audioBlock), sb = java.util.Arrays.asList(subBlock);
        Tracks.Group okAudio = null; int okIdx = -1; boolean audioBlocked = false, subBlocked = false;
        for (Tracks.Group g : tracks.getGroups()) {
            for (int i = 0; i < g.length; i++) {
                Format f = g.getTrackFormat(i);
                String l = MyLang.norm(f.language, f.label);
                if (g.getType() == C.TRACK_TYPE_AUDIO) {
                    if (g.isTrackSelected(i) && ab.contains(l)) audioBlocked = true;
                    if (okAudio == null && g.isTrackSupported(i) && !ab.contains(l)) { okAudio = g; okIdx = i; }
                } else if (g.getType() == C.TRACK_TYPE_TEXT && g.isTrackSelected(i) && sb.contains(l) && !mineOn) subBlocked = true;
            }
        }
        androidx.media3.common.TrackSelectionParameters.Builder b = player.getTrackSelectionParameters().buildUpon();
        if (audioBlocked && okAudio != null) b.setOverrideForType(new TrackSelectionOverride(okAudio.getMediaTrackGroup(), okIdx));
        if (subBlocked) b.setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true);
        if (audioBlocked && okAudio != null || subBlocked) player.setTrackSelectionParameters(b.build());
    }

    private void addMySubRow(List<NextChrome.Row> rows) {
        if (isLive) return;
        rows.add(NextChrome.Row.item("Load my subtitle file… (.srt .ass .ssa .vtt)", false, this::pickMySub));
    }

    private void pickMySub() {
        if (player == null) return;
        playAfterPick = player.isPlaying();
        picking = true;
        updateAutoPip(false);
        if (!MySub.pick(this)) {
            picking = false;
            updateAutoPip(playAfterPick);
            showHud("This device has no file picker", 2500);
        }
    }

    @Override protected void onActivityResult(int req, int res, Intent data) {
        if (req != MySub.REQ) { super.onActivityResult(req, res, data); return; }
        picking = false;
        Uri u = res == RESULT_OK && data != null ? data.getData() : null;
        MediaItem cur = player == null ? null : player.getCurrentMediaItem();
        if (u != null && cur != null) {
            String name = MySub.nameOf(this, u);
            java.io.File f = MySub.isSubName(name) ? MySub.save(this, videoKey, u, name) : null;
            if (!MySub.isSubName(name)) showHud("Choose a .srt, .ass, .ssa or .vtt file", 2500);
            else if (f == null) showHud("Couldn't read that file", 2500);
            else {
                // same video, same spot, with the new subtitle added (an earlier own one is replaced)
                List<MediaItem.SubtitleConfiguration> subs = new ArrayList<>();
                if (cur.localConfiguration != null)
                    for (MediaItem.SubtitleConfiguration sc : cur.localConfiguration.subtitleConfigurations)
                        if (!MY_SUB_ID.equals(sc.id)) subs.add(sc);
                subs.add(mySubConfig(f));
                selectMine = true;
                mineOn = true;
                long pos = player.getCurrentPosition();
                player.setMediaItem(cur.buildUpon().setSubtitleConfigurations(subs).build(), pos);
                player.prepare();
                showHud("Subtitle on: " + MySub.labelOf(f), 2500);
            }
        }
        if (player != null && playAfterPick) player.play();
        updateAutoPip(player != null && (playAfterPick || player.isPlaying()));
    }

    private static int choices(Tracks tracks, int type) {
        int n = 0;
        for (Tracks.Group g : tracks.getGroups()) {
            if (g.getType() != type) continue;
            for (int i = 0; i < g.length; i++) {
                Format f = g.getTrackFormat(i);
                // ExoPlayer lists a nameless caption track for every live stream, also when there is none
                boolean guess = "application/cea-608".equals(f.sampleMimeType) && f.language == null && f.label == null;
                if (g.isTrackSupported(i) && !guess) n++;
            }
        }
        return n;
    }

    private List<NextChrome.Row> trackRows(int type) {
        List<NextChrome.Row> out = new ArrayList<>();
        int n = 0;
        for (Tracks.Group g : player.getCurrentTracks().getGroups()) {
            if (g.getType() != type) continue;
            for (int i = 0; i < g.length; i++) {
                if (!g.isTrackSupported(i)) continue;
                Format f = g.getTrackFormat(i);
                n++;
                String lang = langName(f.language);
                String label = f.label != null && !f.label.isEmpty() ? f.label + (lang != null && !f.label.contains(lang) ? " (" + lang + ")" : "") : lang != null ? lang : (type == C.TRACK_TYPE_AUDIO ? "Audio " : "Subtitle ") + n;
                if (type == C.TRACK_TYPE_AUDIO && f.channelCount > 0) label += f.channelCount >= 6 ? "  · 5.1" : f.channelCount == 2 ? "  · Stereo" : "";
                final Tracks.Group group = g;
                final int idx = i;
                out.add(NextChrome.Row.item(label, g.isTrackSelected(i), () -> player.setTrackSelectionParameters(player.getTrackSelectionParameters().buildUpon()
                        .setTrackTypeDisabled(type, false)
                        .setOverrideForType(new TrackSelectionOverride(group.getMediaTrackGroup(), idx))
                        .build())));
            }
        }
        return out;
    }

    private static String langName(String code) {
        if (code == null || code.isEmpty() || code.equals("und")) return null;
        switch (code) {
            case "bn": case "ben": return "Bangla";
            case "hi": case "hin": return "हिन्दी";
            case "en": case "eng": return "English";
            default:
                String n = new java.util.Locale(code).getDisplayLanguage(java.util.Locale.ENGLISH);
                return n == null || n.isEmpty() ? code : n;
        }
    }

    private static final String[] SCALE_NAMES = {"Fit", "Crop", "Stretch"};
    private static final int[] SCALES = {AspectRatioFrameLayout.RESIZE_MODE_FIT, AspectRatioFrameLayout.RESIZE_MODE_ZOOM, AspectRatioFrameLayout.RESIZE_MODE_FILL};
    private int scaleIdx = 0;
    private void applyScale(boolean hud) {
        view.setResizeMode(SCALES[scaleIdx]);
        filled = scaleIdx != 0;
        chrome.setScaleMode(SCALE_NAMES[scaleIdx], filled);
        if (hud) showHud(SCALE_NAMES[scaleIdx], 900);
    }
    @Override public void fill() {
        scaleIdx = (scaleIdx + 1) % SCALES.length;
        getSharedPreferences("janala_player", MODE_PRIVATE).edit().putInt("exo_scale", scaleIdx).apply();
        applyScale(true);
        if (player != null) updateAutoPip(player.isPlaying()); // PiP keeps the new picture size (#40)
        bump();
    }

    /** PiP window shape for the picture size the viewer chose (#40) */
    private Rational pipRatio() {
        double w = 0, h = 0;
        if (player != null) {
            androidx.media3.common.VideoSize v = player.getVideoSize();
            if (v.width > 0 && v.height > 0) {
                w = v.width * (v.pixelWidthHeightRatio > 0 ? v.pixelWidthHeightRatio : 1f);
                h = v.height;
                if (v.unappliedRotationDegrees % 180 == 90) { double s = w; w = h; h = s; }
            }
        }
        View d = getWindow().getDecorView();
        return PipShape.rational(SCALE_NAMES[scaleIdx], w, h, d.getWidth(), d.getHeight());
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
            try { player.setPlaybackSpeed(r); } catch (Exception ignored) { return; }
            rate = r;
            chrome.setSpeed(r);
        });
    }

    @Override public void touched() {
        if (chrome.dragging()) ui.removeCallbacks(hideControls); else bump();
    }

    private void setControls(boolean on) {
        if (on && (chrome.locked || inPip())) return;
        chrome.view.setVisibility(on ? View.VISIBLE : View.GONE);
        if (on) bump(); else immersive();
    }

    private void bump() {
        ui.removeCallbacks(hideControls);
        if (player != null && player.isPlaying()) ui.postDelayed(hideControls, 4000);
    }

    private void showHud(String text, long keepMs) {
        hud.setText(text);
        hud.setVisibility(View.VISIBLE);
        ui.removeCallbacks(hideHud);
        if (keepMs > 0) ui.postDelayed(hideHud, keepMs);
    }

    /** press and hold the picture: 2× until the finger lifts, then the speed from before */
    private void holdFast(View v) {
        try { player.setPlaybackSpeed(2f); } catch (Exception ignored) { return; }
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
        try { player.setPlaybackSpeed(rate); } catch (Exception ignored) { }
        ui.removeCallbacks(hideHud);
        hideHud.run();
        smallHud(false);
    }

    /** drag sideways = seek, right side up/down = volume, left side = brightness, double-tap sides = ±10 s */
    private void setupGestures() {
        GestureDetector gd = new GestureDetector(this, new GestureDetector.SimpleOnGestureListener() {
            @Override public boolean onDown(MotionEvent e) { mode = 0; return true; }

            @Override public boolean onScroll(MotionEvent e1, MotionEvent e2, float distanceX, float distanceY) {
                if (e1 == null || player == null) return false;
                float dx = e2.getX() - e1.getX(), dy = e2.getY() - e1.getY();
                int w = view.getWidth(), h = view.getHeight();
                if (mode == 0) {
                    if (Math.abs(dx) < 30 && Math.abs(dy) < 30) return false;
                    if (Math.abs(dx) > Math.abs(dy)) { mode = 1; seekStart = player.getCurrentPosition(); }
                    else if (e1.getX() > w / 2f) { mode = 2; startLevel = audio.getStreamVolume(AudioManager.STREAM_MUSIC); }
                    else { mode = 3; float b = getWindow().getAttributes().screenBrightness; startLevel = b < 0 ? 0.5f : b; }
                }
                if (mode == 1) {
                    float frac = dx / w;
                    double delta = Math.signum(frac) * (Math.abs(frac) < 0.5 ? Math.abs(frac) * 180_000 : 90_000 + (Math.abs(frac) - 0.5) * 900_000);
                    long dur = player.getDuration() > 0 ? player.getDuration() : Long.MAX_VALUE;
                    seekTo = Math.max(0, Math.min(dur - 1000, seekStart + (long) delta));
                    long d = seekTo - seekStart;
                    showHud(NextChrome.fmt(seekTo) + "  " + (d >= 0 ? "+" : "−") + NextChrome.fmt(Math.abs(d)), 0);
                } else if (mode == 2) {
                    int max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC);
                    int v = Math.round(Math.max(0, Math.min(max, startLevel - dy / h * max * 1.4f)));
                    audio.setStreamVolume(AudioManager.STREAM_MUSIC, v, 0);
                    showHud("Volume " + Math.round(100f * v / max) + "%", 0);
                } else if (mode == 3) {
                    float b = Math.max(0.02f, Math.min(1f, startLevel - dy / h * 1.4f));
                    WindowManager.LayoutParams lp = getWindow().getAttributes();
                    lp.screenBrightness = b;
                    getWindow().setAttributes(lp);
                    showHud("Brightness " + Math.round(b * 100) + "%", 0);
                }
                return true;
            }

            @Override public boolean onDoubleTap(MotionEvent e) {
                if (player == null) return false;
                float x = e.getX(), w = view.getWidth();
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
                setControls(chrome.view.getVisibility() != View.VISIBLE);
                return true;
            }

            // press and hold the subtitles, then drag them up or down (#120)
            @Override public void onLongPress(MotionEvent e) {
                if (mode != 0) return;
                if (!SubLift.onSubtitles(e.getY(), view.getHeight(), subLift)) { // anywhere else: 2× while held, like YouTube
                    if (player != null && player.isPlaying() && !player.isCurrentMediaItemLive()) holdFast(view);
                    return;
                }
                mode = 4;
                liftY0 = e.getY();
                liftFrom = subLift;
                view.performHapticFeedback(android.view.HapticFeedbackConstants.LONG_PRESS);
                showHud("Drag the subtitles up or down", 0);
            }
        });
        view.setOnTouchListener((v, ev) -> {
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
                if (mode == 4) { SubLift.save(this, subLift); showHud("Subtitle position saved", 900); }
                if (mode == 1 && player != null) player.seekTo(seekTo);
                ui.removeCallbacks(hideHud);
                ui.postDelayed(hideHud, 500);
                mode = 0;
            }
            return handled;
        });
    }

    @Override
    public boolean dispatchKeyEvent(KeyEvent e) {
        if (e.getAction() == KeyEvent.ACTION_DOWN) {
            int k = e.getKeyCode();
            if (k == KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE || k == KeyEvent.KEYCODE_MEDIA_PLAY || k == KeyEvent.KEYCODE_MEDIA_PAUSE) { playPause(); return true; }
            if (chrome.view.getVisibility() != View.VISIBLE) {
                if (k == KeyEvent.KEYCODE_DPAD_CENTER || k == KeyEvent.KEYCODE_ENTER) { playPause(); setControls(true); chrome.playButton().requestFocus(); return true; }
                if (k == KeyEvent.KEYCODE_DPAD_LEFT) { skip(-10); showHud("−10s", 600); return true; }
                if (k == KeyEvent.KEYCODE_DPAD_RIGHT) { skip(10); showHud("+10s", 600); return true; }
                if (k == KeyEvent.KEYCODE_DPAD_UP || k == KeyEvent.KEYCODE_DPAD_DOWN) { setControls(true); chrome.playButton().requestFocus(); return true; }
            } else bump();
        }
        return super.dispatchKeyEvent(e);
    }

    /** another video was started (e.g. while this one sat in the PiP window): stop and hand back the spot */
    @Override public void finishReplaced() {
        if (player != null) player.pause();
        finishWith("replaced");
    }

    private void finishWith(String reason) {
        if (isFinishing()) return;
        Intent out = new Intent();
        if (player != null) {
            out.putExtra("position", player.getCurrentPosition());
            out.putExtra("duration", player.getDuration() == C.TIME_UNSET ? 0 : player.getDuration());
        }
        out.putExtra("reason", reason);
        setResult(RESULT_OK, out);
        finish();
    }

    @Override public void onBackPressed() {
        if (chrome != null && chrome.locked) { chrome.showUnlock(); return; }
        finishWith("back");
    }

    @Override public void locked(boolean on) {
        setControls(!on);
        showHud(on ? "Screen locked" : "Unlocked", 900);
    }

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
        chrome.view.setVisibility(View.GONE);
        chrome.lockLayer.setVisibility(View.GONE);
        hud.setVisibility(View.GONE);
        try {
            PictureInPictureParams.Builder b = new PictureInPictureParams.Builder()
                    .setAspectRatio(pipRatio());
            enterPictureInPictureMode(b.build());
        } catch (Throwable ignored) { }
    }

    private boolean portrait = false;

    /** phones: turn upright ↔ sideways (same button as the VLC player) */

    @Override public void rotate() {

        portrait = !portrait;

        setRequestedOrientation(portrait ? android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_PORTRAIT : android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);

    }


    @Override public void pip() { enterPip(); }

    @Override protected void onUserLeaveHint() {
        super.onUserLeaveHint();
        if (!picking && canPip() && !inPip() && player != null && player.isPlaying() && !isFinishing() && !handedOver) {
            enterPip();
        }
    }

    @Override public void onPictureInPictureModeChanged(boolean isInPip, Configuration newConfig) {
        super.onPictureInPictureModeChanged(isInPip, newConfig);
        if (isInPip) {
            ui.removeCallbacks(hideControls);
            chrome.view.setVisibility(View.GONE);
            chrome.lockLayer.setVisibility(View.GONE);
            hud.setVisibility(View.GONE);
        } else {
            chrome.lockLayer.setVisibility(View.VISIBLE);
            immersive();
        }
    }

    @Override protected void onPause() {
        super.onPause();
        if (!inPip() && player != null) player.pause();
        if (spot != null && player != null && !isFinishing()) spot.keep(player.getCurrentPosition(), player.getDuration() == C.TIME_UNSET ? 0 : player.getDuration());
    }

    @Override protected void onStop() {
        super.onStop();
        if (sound != null) sound.shown(false);
        if (player != null) player.pause();
    }

    @Override protected void onStart() {
        super.onStart();
        if (sound != null) sound.shown(true);
    }

    @Override protected void onDestroy() {
        ui.removeCallbacksAndMessages(null);
        if (sound != null) sound.leave();
        if (player != null) { player.release(); player = null; }
        PlayerSlot.closed(this);
        super.onDestroy();
    }

    private void immersive() {
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
    }

    private static FrameLayout.LayoutParams match() {
        return new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT);
    }

    private int dp(int v) { return Math.round(v * getResources().getDisplayMetrics().density); }
}
