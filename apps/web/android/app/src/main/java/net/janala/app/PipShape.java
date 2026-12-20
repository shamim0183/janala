package net.janala.app;

import android.util.Rational;

/**
 * The shape of the picture-in-picture window (issue #40). It used to be 16:9 for every video, so a picture
 * looked squeezed or stretched there. Now the window keeps the picture size the viewer chose in the player:
 * Fit / 100% → the video's own shape (no bars, nothing stretched); Crop / Stretch → the full-screen shape, so the
 * small window shows the same picture as full screen; 16:9 and 4:3 → that shape.
 */
final class PipShape {
    /** Android refuses PiP shapes wider than 2.39:1 or taller than 1:2.39 */
    static final double MAX = 2.39, MIN = 1 / 2.39;

    private PipShape() { }

    /**
     * @param mode   the player's picture-size name ("Fit", "Crop", "Stretch", "16:9", "4:3", "100%")
     * @param videoW video width, already turned for rotation and pixel shape (0 = not known yet)
     * @param videoH video height (0 = not known yet)
     * @param screenW the player's full-screen width
     * @param screenH the player's full-screen height
     */
    static double aspect(String mode, double videoW, double videoH, double screenW, double screenH) {
        double video = videoW > 0 && videoH > 0 ? videoW / videoH : 0;
        double screen = screenW > 0 && screenH > 0 ? screenW / screenH : 0;
        double r;
        if ("16:9".equals(mode)) r = 16 / 9.0;
        else if ("4:3".equals(mode)) r = 4 / 3.0;
        else if ("Crop".equals(mode) || "Stretch".equals(mode)) r = screen > 0 ? screen : video;
        else r = video; // Fit, 100%
        if (r <= 0) r = 16 / 9.0; // nothing known yet
        return Math.max(MIN, Math.min(MAX, r));
    }

    static Rational rational(String mode, double videoW, double videoH, double screenW, double screenH) {
        double r = aspect(mode, videoW, videoH, screenW, screenH);
        int num = (int) Math.round(r * 1000);
        // keep inside Android's limits after rounding
        if (num > 2389) num = 2389;
        if (num < 419) num = 419;
        return new Rational(num, 1000);
    }
}
