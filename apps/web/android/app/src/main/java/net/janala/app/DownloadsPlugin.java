package net.janala.app;

import android.app.DownloadManager;
import android.content.Context;
import android.database.Cursor;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.webkit.MimeTypeMap;

import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

import java.util.Locale;

/**
 * Movies and episodes download without leaving Janala. Android's own download service does the work: it goes on when Janala
 * is closed, shows its progress in the notifications and waits by itself while the internet is away. The page keeps the list.
 */
@CapacitorPlugin(name = "Downloads")
public class DownloadsPlugin extends Plugin {
    private static final String DIR = "Janala";

    @PluginMethod
    public void start(PluginCall call) {
        String url = call.getString("url", "");
        if (!url.startsWith("http://") && !url.startsWith("https://")) {
            call.reject("bad url");
            return;
        }
        try {
            JSObject r = new JSObject();
            r.put("id", String.valueOf(enqueue(getContext(), url, call.getString("title", ""))));
            call.resolve(r);
        } catch (Exception e) { // the download service is switched off on this phone: the page uses the browser
            call.reject("no download service: " + e.getMessage());
        }
    }

    @PluginMethod
    public void list(PluginCall call) {
        try {
            JSArray ids = call.getArray("ids", new JSArray());
            long[] n = new long[ids.length()];
            for (int i = 0; i < n.length; i++) n[i] = Long.parseLong(ids.getString(i));
            JSObject r = new JSObject();
            r.put("items", read(getContext(), n));
            call.resolve(r);
        } catch (Exception e) {
            call.reject("list: " + e.getMessage());
        }
    }

    /** stops it if it still runs, and deletes the file */
    @PluginMethod
    public void remove(PluginCall call) {
        try {
            manager(getContext()).remove(Long.parseLong(call.getString("id", "")));
            call.resolve();
        } catch (Exception e) {
            call.reject("remove: " + e.getMessage());
        }
    }

    private static DownloadManager manager(Context c) { return (DownloadManager) c.getSystemService(Context.DOWNLOAD_SERVICE); }

    static long enqueue(Context c, String url, String title) {
        String name = fileName(title, url, Long.toString(System.currentTimeMillis(), 36));
        // spaces and Bangla letters in a server's address; what is already encoded stays
        DownloadManager.Request q = new DownloadManager.Request(Uri.parse(Uri.encode(url, "%/:?#[]@!$&'()*+,;=-._~")))
                .setTitle(title.isEmpty() ? name : title)
                .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED);
        String mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(name.substring(name.lastIndexOf('.') + 1));
        if (mime != null) q.setMimeType(mime);
        // Download/Janala, where other players and the file manager find it too. Before Android 10 that needs a permission: the app's own folder
        if (Build.VERSION.SDK_INT >= 29) q.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, DIR + "/" + name);
        else q.setDestinationInExternalFilesDir(c, Environment.DIRECTORY_MOVIES, name);
        return manager(c).enqueue(q);
    }

    /** "Title S1 E2 [mb3k2x].mkv": [tag] keeps two downloads of one title apart (Android refuses a name that exists) */
    static String fileName(String title, String url, String tag) {
        String path = url.split("[?#]", 2)[0];
        String ext = path.substring(path.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT);
        if (!ext.matches("mp4|mkv|webm|avi|mov|m4v|ts|m2ts|mpg|mpeg|wmv|flv|3gp")) ext = "mp4";
        String t = title.replaceAll("[\\\\/:*?\"<>|\\p{Cntrl}]", " ").replaceAll("\\s+", " ").trim();
        if (t.length() > 60) t = t.substring(0, Character.isHighSurrogate(t.charAt(59)) ? 59 : 60).trim(); // Bangla letters take 3 bytes, a name has 255
        return (t.isEmpty() ? "Janala" : t) + " [" + tag + "]." + ext;
    }

    /** the ones Android still knows; a download deleted elsewhere is left out */
    static JSArray read(Context c, long[] ids) {
        JSArray out = new JSArray();
        if (ids.length == 0) return out;
        DownloadManager dm = manager(c);
        try (Cursor q = dm.query(new DownloadManager.Query().setFilterById(ids))) {
            while (q != null && q.moveToNext()) {
                long id = q.getLong(q.getColumnIndexOrThrow(DownloadManager.COLUMN_ID));
                int st = q.getInt(q.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS));
                JSObject o = new JSObject();
                o.put("id", String.valueOf(id));
                o.put("status", st == DownloadManager.STATUS_SUCCESSFUL ? "completed" : st == DownloadManager.STATUS_FAILED ? "failed"
                        : st == DownloadManager.STATUS_RUNNING ? "downloading" : st == DownloadManager.STATUS_PAUSED ? "waiting" : "queued");
                o.put("reason", q.getInt(q.getColumnIndexOrThrow(DownloadManager.COLUMN_REASON)));
                o.put("got", q.getLong(q.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)));
                o.put("total", q.getLong(q.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)));
                Uri file = st == DownloadManager.STATUS_SUCCESSFUL ? dm.getUriForDownloadedFile(id) : null;
                if (file != null) o.put("uri", file.toString());
                out.put(o);
            }
        }
        return out;
    }
}
