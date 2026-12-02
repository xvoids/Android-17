package com.android.server;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.net.LocalSocket;
import android.net.LocalSocketAddress;
import android.os.Bundle;
import android.os.Handler;
import android.os.ResultReceiver;
import android.os.SystemClock;
import android.os.SystemProperties;
import android.os.UserHandle;
import android.util.Slog;

import com.android.internal.os.BackgroundThread;
import com.android.internal.util.HexDump;

import java.io.IOException;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.concurrent.Executors;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.atomic.AtomicBoolean;

public final class K518TabletStreamStatus extends SystemService {
    private static final String CHANNEL = "k518_tablet_screen";
    private static final String STOP = "android.intent.action.STOP_K518_TABLET_SCREEN";
    private static final String STREAM = "init.svc.qw1_tablet";
    private static final String READY = "sys.qw1_tablet.status_ready";
    private static final String SERIAL = "sys.qw1_tablet.serial";
    private static final int NOTICE = 1;
    private static final String INSTALLER = "io.qw1.tablet.client";
    private static final String PROVISION = "io.qw1.k518.action.PROVISION_TABLET";
    private static final byte[] INSTALLER_CERT = HexDump.hexStringToByteArray(
            "1BDC9A8E9909BEAE4D77588D43CA69BBCA909B997D85F3F513A2CC5D83259873");
    private static final LocalSocketAddress SETUP_SOCKET = new LocalSocketAddress(
            "/dev/socket/qw1_tablet_setup", LocalSocketAddress.Namespace.FILESYSTEM);

    private final Handler mHandler = BackgroundThread.getHandler();
    private final Runnable mRefresh = new Runnable() {
        @Override
        public void run() {
            update();
            mHandler.postDelayed(this, 1000);
        }
    };
    private final ExecutorService mProvisioner = Executors.newSingleThreadExecutor();
    private final AtomicBoolean mProvisioning = new AtomicBoolean();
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
        context.registerReceiverAsUser(new BroadcastReceiver() {
            @Override
            public void onReceive(Context ignored, Intent request) {
                if (PROVISION.equals(request.getAction()) && isInstaller(getSentFromUid())) {
                    provision(request);
                }
            }
        }, UserHandle.SYSTEM, new IntentFilter(PROVISION), null, mHandler, Context.RECEIVER_EXPORTED);
    }

    private boolean isInstaller(int uid) {
        if (uid < 0 || UserHandle.getUserId(uid) != UserHandle.USER_SYSTEM) return false;
        PackageManager packages = getContext().getPackageManager();
        try {
            return uid == packages.getPackageUid(INSTALLER, 0)
                    && packages.hasSigningCertificate(INSTALLER, INSTALLER_CERT,
                            PackageManager.CERT_INPUT_SHA256);
        } catch (PackageManager.NameNotFoundException missing) {
            return false;
        }
    }

    private void provision(Intent request) {
        ResultReceiver reply = request.getParcelableExtra("reply", ResultReceiver.class);
        if (reply == null) return;
        String operation = request.getStringExtra("operation");
        String serial = SystemProperties.get(SERIAL);
        if ("serial".equals(operation)) {
            Bundle result = new Bundle();
            result.putString("serial", serial);
            reply.send(serial.matches("[A-Za-z0-9_-]{1,128}") ? 0 : 78, result);
            return;
        }
        boolean install = "install".equals(operation);
        boolean status = "status".equals(operation);
        String id = request.getStringExtra("id");
        String host = request.getStringExtra("host");
        byte[] key = request.getByteArrayExtra("key");
        if (!(status || install || "uninstall".equals(operation))
                || (install && (id == null || !id.matches("[A-Za-z0-9_-]{1,48}")
                        || host == null || !host.matches("[A-Za-z0-9.-]{1,253}")
                        || key == null || key.length != 32 || serial.isEmpty()
                        || !serial.equals(request.getStringExtra("serial"))))
                || !mProvisioning.compareAndSet(false, true)) {
            if (key != null) Arrays.fill(key, (byte) 0);
            reply.send(78, null);
            return;
        }
        mProvisioner.execute(() -> {
            int result = 78;
            try {
                result = runSetup(status ? 'S' : install ? 'I' : 'U', id, host, key);
            } catch (IOException | RuntimeException error) {
                Slog.w("K518TabletStreamStatus", "Tablet Client provisioning failed");
            } finally {
                if (key != null) Arrays.fill(key, (byte) 0);
                mProvisioning.set(false);
                reply.send(result, null);
            }
        });
    }

    private static int runSetup(int operation, String id, String host, byte[] key)
            throws IOException {
        SystemProperties.set("ctl.start", "qw1_tablet_provision");
        long deadline = SystemClock.elapsedRealtime() + 2500;
        while (true) {
            try (LocalSocket socket = new LocalSocket(LocalSocket.SOCKET_STREAM)) {
                try {
                    socket.connect(SETUP_SOCKET);
                } catch (IOException waiting) {
                    if (SystemClock.elapsedRealtime() >= deadline) throw waiting;
                    SystemClock.sleep(50);
                    continue;
                }
                socket.setSoTimeout(240000);
                OutputStream toInstaller = socket.getOutputStream();
                toInstaller.write(operation);
                if (operation == 'I') {
                    toInstaller.write((id + "\n" + host + "\n").getBytes(StandardCharsets.US_ASCII));
                    toInstaller.write(key);
                }
                socket.shutdownOutput();
                int result = socket.getInputStream().read();
                return result < 0 ? 78 : result;
            }
        }
    }

    @Override
    public void onBootPhase(int phase) {
        if (phase != PHASE_BOOT_COMPLETED) return;
        // Android does not dispatch init's property changes to Java callbacks.
        mHandler.post(mRefresh);
        try {
            NotificationChannel channel = mNotifications.getNotificationChannel(CHANNEL);
            if (mNotifications.areNotificationsEnabled() && channel != null
                    && channel.getImportance() != NotificationManager.IMPORTANCE_NONE) {
                String serial = SystemProperties.get("ro.serialno");
                if (serial.matches("[A-Za-z0-9_-]{1,91}")) {
                    SystemProperties.set(SERIAL, serial);
                    SystemProperties.set(READY, "1");
                }
            }
        } catch (RuntimeException error) {
            Slog.e("K518TabletStreamStatus", "Could not enable the tablet stream", error);
        }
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
