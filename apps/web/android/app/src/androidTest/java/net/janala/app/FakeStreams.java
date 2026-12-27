package net.janala.app;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.net.Socket;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * Live channels as bad as real ones. The first part of the address is the kind:
 * good · slow (each answer 1.5 s late) · dead (404) · silent (never answers) · hang (the fourth piece it sends stops halfway,
 * the connection stays open) · drop (from the fourth piece on every connection is cut)
 * · jump (after 10 s the list is 40 s further on, as after a stop of the internet). The list moves on like a live one.
 */
final class FakeStreams implements AutoCloseable {
    private static final int WINDOW = 5; // pieces of 2 s in the list
    private final long born = System.nanoTime();
    /** per kind: the first piece a player asked for */
    private final java.util.concurrent.ConcurrentHashMap<String, Integer> first = new java.util.concurrent.ConcurrentHashMap<>();
    private final ServerSocket server;
    private final byte[][] ts = new byte[3][];
    /** the same with two audio tracks and a subtitle */
    private final byte[][] multi = new byte[3][];
    private volatile boolean open = true;
    /** connections to silent and hanging channels */
    final AtomicInteger stuck = new AtomicInteger();

    FakeStreams(android.content.res.AssetManager assets) throws IOException {
        for (int i = 0; i < ts.length; i++) try (InputStream in = assets.open("live/a" + i + ".ts")) { ts[i] = read(in); }
        for (int i = 0; i < multi.length; i++) try (InputStream in = assets.open("live/m" + i + ".ts")) { multi[i] = read(in); }
        server = new ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"));
        run(() -> {
            while (open) {
                Socket s;
                try { s = server.accept(); } catch (IOException e) { return; }
                run(() -> { try { answer(s); } catch (Exception ignored) { } finally { try { s.close(); } catch (IOException ignored) { } } });
            }
        });
    }

    String url(String kind) { return "http://127.0.0.1:" + server.getLocalPort() + "/" + kind + "/live.m3u8"; }

    private void answer(Socket s) throws Exception {
        StringBuilder head = new StringBuilder();
        InputStream in = s.getInputStream();
        for (int c; head.indexOf("\r\n\r\n") < 0 && (c = in.read()) >= 0; ) head.append((char) c);
        String[] path = head.toString().split(" ")[1].split("/"); // "", kind, file
        String kind = path[1], file = path[2];
        OutputStream out = s.getOutputStream();
        if (kind.equals("silent")) { stay(); return; }
        if (kind.equals("slow")) Thread.sleep(1500);
        if (kind.equals("dead")) { out.write("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".getBytes()); return; }
        if (kind.startsWith("endless")) { // a live stream at an address that looks like a playlist
            byte[] d = kind.equals("endless-video") ? ts[0] : "line of a list that never ends\n".getBytes();
            out.write("HTTP/1.1 200 OK\r\nContent-Type: video/mp2t\r\nConnection: close\r\n\r\n".getBytes());
            while (open) { out.write(d); out.flush(); if (kind.equals("endless-slow")) Thread.sleep(300); }
            return;
        }
        if (file.endsWith(".m3u8")) {
            StringBuilder b = new StringBuilder("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:2\n");
            int from = (int) ((System.nanoTime() - born) / 2_000_000_000L);
            if (kind.equals("jump") && from >= first.getOrDefault(kind, from) + 5) from += 20;
            b.append("#EXT-X-MEDIA-SEQUENCE:").append(from).append("\n#EXT-X-DISCONTINUITY-SEQUENCE:").append((from + ts.length - 1) / ts.length).append('\n');
            for (int i = from; i < from + WINDOW; i++) b.append(i % ts.length == 0 ? "#EXT-X-DISCONTINUITY\n" : "").append("#EXTINF:2.0,\n").append(i).append(".ts\n");
            send(out, "application/x-mpegURL", b.toString().getBytes(), -1);
            return;
        }
        int n = Integer.parseInt(file.substring(0, file.indexOf('.')));
        byte[] d = (kind.equals("multi") ? multi : ts)[n % ts.length];
        first.putIfAbsent(kind, n);
        boolean bad = n >= first.get(kind) + 3 && (kind.equals("hang") || kind.equals("drop"));
        send(out, "video/mp2t", d, !bad ? -1 : kind.equals("drop") ? 0 : d.length / 3);
        if (bad && kind.equals("hang")) stay();
    }

    private void stay() throws InterruptedException {
        stuck.incrementAndGet();
        while (open) Thread.sleep(200);
    }

    private static void send(OutputStream out, String type, byte[] d, int only) throws IOException {
        out.write(("HTTP/1.1 200 OK\r\nContent-Type: " + type + "\r\nContent-Length: " + d.length + "\r\nConnection: close\r\n\r\n").getBytes());
        out.write(d, 0, only < 0 ? d.length : only);
        out.flush();
    }

    private static byte[] read(InputStream in) throws IOException {
        ByteArrayOutputStream o = new ByteArrayOutputStream();
        byte[] b = new byte[16384];
        for (int n; (n = in.read(b)) > 0; ) o.write(b, 0, n);
        return o.toByteArray();
    }

    private static void run(Runnable r) {
        Thread t = new Thread(r, "fake-stream");
        t.setDaemon(true);
        t.start();
    }

    @Override public void close() throws IOException { open = false; server.close(); }
}
