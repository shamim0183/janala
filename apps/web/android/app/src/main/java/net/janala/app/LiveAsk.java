package net.janala.app;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Map;

/**
 * Asks a live server something short and reads only the start of the answer. Capacitor's own client reads until the end,
 * and a live stream has none: each such address filled the app's memory (145 MB in two minutes, measured), until Android
 * closed the page behind the player.
 */
final class LiveAsk {
    int status;
    String url, text = "";
    final Map<String, String> headers = new HashMap<>();

    static LiveAsk go(String url, String method, Map<String, String> send, int timeoutMs, int maxBytes) throws Exception {
        long until = System.nanoTime() + timeoutMs * 2_000_000L; // a server that sends a few bytes now and then
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        try {
            c.setRequestMethod(method);
            c.setConnectTimeout(timeoutMs);
            c.setReadTimeout(timeoutMs);
            for (Map.Entry<String, String> h : send.entrySet()) c.setRequestProperty(h.getKey(), h.getValue());
            LiveAsk r = new LiveAsk();
            r.status = c.getResponseCode();
            r.url = c.getURL().toString();
            for (String k : c.getHeaderFields().keySet()) if (k != null) r.headers.put(k.toLowerCase(java.util.Locale.ROOT), c.getHeaderField(k));
            if (!"HEAD".equals(method)) r.text = start(r.status >= 400 ? c.getErrorStream() : c.getInputStream(), maxBytes, until);
            return r;
        } finally {
            c.disconnect(); // not in.close(): that would read on
        }
    }

    private static String start(InputStream in, int max, long until) throws Exception {
        if (in == null) return "";
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        byte[] b = new byte[8192];
        while (o.size() < max && System.nanoTime() < until) {
            int n = in.read(b, 0, Math.min(b.length, max - o.size()));
            if (n < 0) return o.toString("UTF-8");
            for (int i = 0; i < n; i++) if (b[i] == 0) return ""; // video, not text
            o.write(b, 0, n);
        }
        String s = new String(o.toByteArray(), StandardCharsets.UTF_8);
        int end = s.lastIndexOf('\n'); // half a line would be a wrong address
        return end > 0 ? s.substring(0, end) : s;
    }
}
