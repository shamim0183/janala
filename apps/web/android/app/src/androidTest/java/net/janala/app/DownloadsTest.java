package net.janala.app;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

import android.app.DownloadManager;
import android.content.Context;
import android.net.Uri;
import android.os.SystemClock;
import android.util.Log;

import androidx.test.ext.junit.runners.AndroidJUnit4;
import androidx.test.platform.app.InstrumentationRegistry;

import org.json.JSONArray;
import org.json.JSONObject;
import org.junit.Test;
import org.junit.runner.RunWith;

import java.io.InputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;

/** A movie downloads through Android's own service from a plain http server, like a BDIX one, and can be read back. */
@RunWith(AndroidJUnit4.class)
public class DownloadsTest {
    private final Context app = InstrumentationRegistry.getInstrumentation().getTargetContext();

    private JSONObject waitEnd(long id) throws Exception {
        JSONObject o = null;
        for (long end = SystemClock.uptimeMillis() + 60_000; SystemClock.uptimeMillis() < end; SystemClock.sleep(300)) {
            JSONArray l = DownloadsPlugin.read(app, new long[] { id });
            assertEquals("Android knows the download", 1, l.length());
            o = l.getJSONObject(0);
            String s = o.getString("status");
            if (s.equals("completed") || s.equals("failed")) return o;
        }
        throw new AssertionError("still going after 60 s: " + o);
    }

    @Test public void aMovieDownloads_opens_andIsDeleted() throws Exception {
        byte[] film = new byte[3_000_000];
        for (int i = 0; i < film.length; i++) film[i] = (byte) (i * 31);
        String[] asked = new String[1];
        try (ServerSocket s = new ServerSocket(0, 5, InetAddress.getByName("127.0.0.1"))) {
            Thread t = new Thread(() -> {
                while (!s.isClosed()) try (Socket c = s.accept()) {
                    StringBuilder h = new StringBuilder();
                    InputStream in = c.getInputStream();
                    for (int b; h.indexOf("\r\n\r\n") < 0 && (b = in.read()) >= 0; ) h.append((char) b);
                    asked[0] = h.toString().split("\r\n")[0];
                    boolean ok = !asked[0].contains("missing");
                    c.getOutputStream().write(((ok ? "HTTP/1.1 200 OK\r\nContent-Length: " + film.length : "HTTP/1.1 404 Not Found\r\nContent-Length: 0") + "\r\nConnection: close\r\n\r\n").getBytes());
                    if (ok) c.getOutputStream().write(film);
                } catch (Exception ignored) { }
            });
            t.setDaemon(true);
            t.start();
            String base = "http://127.0.0.1:" + s.getLocalPort();

            long id = DownloadsPlugin.enqueue(app, base + "/My Movies/Film%20[1080p] ছবি.mkv", "ছবি: Film? S1 E2");
            JSONObject o = waitEnd(id);
            assertEquals(o.toString(), "completed", o.getString("status"));
            assertTrue(asked[0], asked[0].startsWith("GET /My%20Movies/Film%20"));
            assertEquals(film.length, o.getLong("got"));
            int n = 0;
            try (InputStream in = app.getContentResolver().openInputStream(Uri.parse(o.getString("uri")))) {
                byte[] b = new byte[65536];
                for (int r; (r = in.read(b)) > 0; n += r) assertEquals("the same bytes", film[n], b[0]);
            }
            assertEquals("the player can read the whole file", film.length, n);
            app.getContentResolver().openFileDescriptor(Uri.parse(o.getString("uri")), "r").close(); // how the VLC player opens it
            Log.i("LiveTest", "RESULT download saved as " + o.getString("uri"));

            ((DownloadManager) app.getSystemService(Context.DOWNLOAD_SERVICE)).remove(id);
            assertEquals("gone from the list", 0, DownloadsPlugin.read(app, new long[] { id }).length());

            JSONObject no = waitEnd(DownloadsPlugin.enqueue(app, base + "/missing.mkv", "Missing"));
            assertEquals("failed", no.getString("status"));
            assertEquals(404, no.getInt("reason"));
        }
    }

    @Test public void fileNames() {
        assertEquals("Film S1 E2 [t].mkv", DownloadsPlugin.fileName("Film: S1/E2", "http://a/b/c.MKV?x=1", "t"));
        assertEquals("Janala [t].mp4", DownloadsPlugin.fileName("", "http://a/get.php", "t"));
    }

    @Test public void hearts() {
        LiveChans l = new LiveChans(new String[] { "a", "b", "c" }, new String[3], new String[3], new String[3][], new String[] { "Favourites", "All" }, new int[][] { {}, { 0, 1, 2 } }, 1);
        l.fav = 0;
        assertEquals("no favourites yet: next goes through all", 2, l.step(1));
        assertTrue(l.toggleFav(2));
        assertTrue(l.toggleFav(0));
        org.junit.Assert.assertArrayEquals(new int[] { 0, 2 }, l.at[0]);
        assertTrue(l.isFav(0) && !l.isFav(1));
        assertTrue(!l.toggleFav(0));
        assertEquals("the only favourite", 2, l.step(1));
    }
}
