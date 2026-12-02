package com.android.server;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Handler;
import android.os.SystemProperties;
import android.os.UserHandle;
import android.util.Slog;

import com.android.internal.os.BackgroundThread;

public final class K518TabletStreamStatus extends SystemService {
    private static final String CHANNEL = "k518_tablet_screen";
    private static final String STOP = "android.intent.action.STOP_K518_TABLET_SCREEN";
    private static final String STREAM = "init.svc.qw1_tablet";
    private static final String READY = "sys.qw1_tablet.status_ready";
    private static final int NOTICE = 1;

    private final Handler mHandler = BackgroundThread.getHandler();
    private final Runnable mRefresh = this::update;
    private NotificationManager mNotifications;
    private PendingIntent mStop;
    private boolean mShowing;

    public K518TabletStreamStatus(Context context) {
        super(context);
    }

    @Override
    public void onStart() {
        Context context = getContext();
        mNotifications = context.getSystemService(NotificationManager.class);
        mNotifications.createNotificationChannel(new NotificationChannel(
                CHANNEL, "Показ экрана Tablet Client", NotificationManager.IMPORTANCE_LOW));

        mStop = PendingIntent.getBroadcastAsUser(context, 0,
                new Intent(STOP).setPackage(context.getPackageName()), PendingIntent.FLAG_IMMUTABLE,
                UserHandle.SYSTEM);
        context.registerReceiverAsUser(new BroadcastReceiver() {
            @Override
            public void onReceive(Context ignored, Intent intent) {
                if (!STOP.equals(intent.getAction()) || !mShowing) return;
                stop();
            }
        }, UserHandle.SYSTEM, new IntentFilter(STOP), null, mHandler, Context.RECEIVER_NOT_EXPORTED);
    }

    @Override
    public void onBootPhase(int phase) {
        if (phase != PHASE_BOOT_COMPLETED) return;
        SystemProperties.addChangeCallback(this::scheduleUpdate);
        scheduleUpdate();
        try {
            NotificationChannel channel = mNotifications.getNotificationChannel(CHANNEL);
            if (mNotifications.areNotificationsEnabled() && channel != null
                    && channel.getImportance() != NotificationManager.IMPORTANCE_NONE) {
                SystemProperties.set(READY, "1");
            }
        } catch (RuntimeException error) {
            Slog.e("K518TabletStreamStatus", "Could not enable the tablet stream", error);
        }
    }

    private void scheduleUpdate() {
        if (!mHandler.hasCallbacks(mRefresh)) mHandler.post(mRefresh);
    }

    private void stop() {
        try {
            SystemProperties.set("ctl.start", "qw1_tablet_stop");
        } catch (RuntimeException error) {
            Slog.e("K518TabletStreamStatus", "Could not stop the tablet stream", error);
        }
    }

    private void update() {
        boolean running = "running".equals(SystemProperties.get(STREAM));
        if (running == mShowing) return;
        try {
            if (running) {
                Notification notice = new Notification.Builder(getContext(), CHANNEL)
                        .setSmallIcon(android.R.drawable.ic_menu_camera)
                        .setContentTitle("Показ экрана Tablet Client включён")
                        .setOngoing(true)
                        .setOnlyAlertOnce(true)
                        .addAction(new Notification.Action.Builder(null, "Остановить", mStop).build())
                        .build();
                notice.flags |= Notification.FLAG_NO_CLEAR | Notification.FLAG_NO_DISMISS;
                mNotifications.notifyAsUser(CHANNEL, NOTICE, notice, UserHandle.SYSTEM);
            } else {
                mNotifications.cancelAsUser(CHANNEL, NOTICE, UserHandle.SYSTEM);
            }
            mShowing = running;
        } catch (RuntimeException error) {
            Slog.e("K518TabletStreamStatus", "Could not update the tablet stream notice", error);
            if (running) stop();
        }
    }
}
