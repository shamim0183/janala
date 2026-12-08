package net.janala.app;

import android.Manifest;
import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;

import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;

import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.CapacitorPlugin;

/**
 * Schedules and cancels background match kickoff notifications via Android AlarmManager.
 */
@CapacitorPlugin(name = "MatchNotify")
public class MatchNotifyPlugin extends Plugin {
    private static int notifId(String id) {
        return Math.abs(id.hashCode() % 100000) + 5000;
    }

    @PluginMethod
    public void schedule(PluginCall call) {
        String id = call.getString("id", "");
        String title = call.getString("title", "Match starting soon");
        String body = call.getString("body", "Tap to watch live on Janala");
        Long atMs = call.getLong("atMs", 0L);
        if (id == null || id.isEmpty() || atMs == null || atMs <= System.currentTimeMillis()) {
            call.resolve(new JSObject().put("ok", false));
            return;
        }
        Context ctx = getContext();
        if (Build.VERSION.SDK_INT >= 33
                && ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                && getActivity() != null) {
            ActivityCompat.requestPermissions(getActivity(), new String[]{Manifest.permission.POST_NOTIFICATIONS}, 4722);
        }
        AlarmManager am = (AlarmManager) ctx.getSystemService(Context.ALARM_SERVICE);
        if (am == null) {
            call.resolve(new JSObject().put("ok", false));
            return;
        }
        int nid = notifId(id);
        Intent in = new Intent(ctx, MatchNotifyReceiver.class);
        in.putExtra("title", title);
        in.putExtra("body", body);
        in.putExtra("nid", nid);
        int flags = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M ? PendingIntent.FLAG_IMMUTABLE : 0);
        PendingIntent pi = PendingIntent.getBroadcast(ctx, nid, in, flags);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMs, pi);
        } else {
            am.set(AlarmManager.RTC_WAKEUP, atMs, pi);
        }
        call.resolve(new JSObject().put("ok", true));
    }

    @PluginMethod
    public void cancel(PluginCall call) {
        String id = call.getString("id", "");
        if (id == null || id.isEmpty()) {
            call.resolve(new JSObject().put("ok", false));
            return;
        }
        Context ctx = getContext();
        AlarmManager am = (AlarmManager) ctx.getSystemService(Context.ALARM_SERVICE);
        if (am != null) {
            int nid = notifId(id);
            Intent in = new Intent(ctx, MatchNotifyReceiver.class);
            int flags = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M ? PendingIntent.FLAG_IMMUTABLE : 0);
            PendingIntent pi = PendingIntent.getBroadcast(ctx, nid, in, flags);
            am.cancel(pi);
        }
        call.resolve(new JSObject().put("ok", true));
    }
}
