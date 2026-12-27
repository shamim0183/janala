package net.janala.app;

import android.content.Context;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;

/**
 * A phone, WhatsApp or Messenger call pauses the video, and it goes on when the call ends. Android tells every app that asked
 * for the sound (audio focus) when another one needs it, so no permission to read calls is needed. Main thread only.
 * The same file is in Janala Next: apps/flutter/tool/android/SoundFocus.java on the flutter branch.
 */
final class SoundFocus implements AudioManager.OnAudioFocusChangeListener {
    interface Player {
        boolean playing();
        void pause();
        void play();
    }

    private final AudioManager am;
    private final Player player;
    private final Handler ui = new Handler(Looper.getMainLooper());
    private AudioFocusRequest request; // Android 8+
    private boolean asked, shown = true;
    /** paused by a call, not by the viewer */
    private boolean paused;
    /** the call ended while another app was in front */
    private boolean goOn;

    SoundFocus(Context c, Player player) {
        am = (AudioManager) c.getApplicationContext().getSystemService(Context.AUDIO_SERVICE);
        this.player = player;
    }

    /** the player started or stopped, whoever did it */
    void playing(boolean on) {
        android.util.Log.i("LiveTest", "RESULT focus playing=" + on + " asked=" + asked + " paused=" + paused);
        if (am == null) return;
        if (on) {
            paused = goOn = false;
            if (!asked) asked = ask();
        } else if (!paused) {
            leave();
        }
    }

    /** the player's screen is visible (also as the small picture-in-picture window) */
    void shown(boolean on) {
        shown = on;
        if (on && goOn) resume();
    }

    void leave() {
        paused = goOn = false;
        if (!asked) return;
        asked = false;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) am.abandonAudioFocusRequest(request);
        else am.abandonAudioFocus(this);
    }

    private boolean ask() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            if (request == null) request = new AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                .setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MOVIE).build())
                .setOnAudioFocusChangeListener(this, ui).build();
            return am.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED;
        }
        return am.requestAudioFocus(this, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED;
    }

    @Override public void onAudioFocusChange(int change) {
        android.util.Log.i("LiveTest", "RESULT focus change " + change + " playing=" + player.playing());
        switch (change) {
            case AudioManager.AUDIOFOCUS_LOSS_TRANSIENT: // a call rings, or a voice assistant listens
                goOn = false;
                if (!player.playing()) break;
                paused = true; // before pause(): it reports back through playing(false)
                player.pause();
                break;
            case AudioManager.AUDIOFOCUS_LOSS: // another app plays now, for good
                boolean was = player.playing();
                leave();
                if (was) player.pause();
                break;
            case AudioManager.AUDIOFOCUS_GAIN:
                if (!paused) break;
                if (shown) resume(); else goOn = true;
                break;
            default: // a short notification sound: Android lowers our sound by itself
        }
    }

    private void resume() {
        paused = goOn = false;
        player.play();
    }
}
