package net.janala.app;

import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Build;

import androidx.core.app.NotificationCompat;

/**
 * Fires a system notification before kickoff even when Janala is closed.
 * Tapping the notification opens Janala directly.
 */
public class MatchNotifyReceiver extends BroadcastReceiver {
    static final String CHANNEL_ID = "janala_matches";

    @Override
    public void onReceive(Context ctx, Intent in) {
        String title = in.getStringExtra("title");
        String body = in.getStringExtra("body");
        int nid = in.getIntExtra("nid", 1001);
        if (title == null || title.isEmpty()) return;

        NotificationManager nm = (NotificationManager) ctx.getSystemService(Context.NOTIFICATION_SERVICE);
        if (nm == null) return;

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            NotificationChannel ch = new NotificationChannel(CHANNEL_ID, "Match reminders", NotificationManager.IMPORTANCE_HIGH);
            ch.setDescription("Live football kickoff alerts");
            nm.createNotificationChannel(ch);
        }

        Intent launch = new Intent(ctx, MainActivity.class);
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
        int piFlags = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M ? PendingIntent.FLAG_IMMUTABLE : 0);
        PendingIntent openPi = PendingIntent.getActivity(ctx, nid, launch, piFlags);

        NotificationCompat.Builder b = new NotificationCompat.Builder(ctx, CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body != null ? body : "Tap to watch live on Janala")
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .setContentIntent(openPi);
        nm.notify(nid, b.build());
    }
}
