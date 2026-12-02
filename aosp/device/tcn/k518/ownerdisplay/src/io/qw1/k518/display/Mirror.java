package io.qw1.k518.display;

import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.hardware.display.*;
import android.os.*;
import android.view.*;
import android.graphics.PixelFormat;
import android.graphics.drawable.GradientDrawable;
import android.widget.Button;

/** Bound only by the signed Tablet Client. The broker owns the display and the stop action. */
public final class Mirror extends Service {
    private static final String CHANNEL = "owner-display";
    private static final int NOTICE = 1;
    private static Mirror instance;
    private VirtualDisplay display;
    private Messenger peer;
    private Surface target;
    private WindowManager windows;
    private Button indicator;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Messenger inbox = new Messenger(new Handler(Looper.getMainLooper(), this::receive));

    static void revoke(Context context) {
        if (instance != null) instance.release(true);
        Consent.settings(context).edit().clear().commit();
    }

    private boolean receive(Message msg) {
        try {
            if (getPackageManager().getPackageUid(Consent.CLIENT, 0) != msg.sendingUid) return true;
            if (msg.what == 4) {
                revoke(this);
                return true;
            }
            if (msg.replyTo == null) return true;
            Bundle data = msg.getData();
            SharedPreferences policy = Consent.settings(this);
            String allowed = policy.getString("registration", null);
            String requested = data.getString("registration");
            String ticket = policy.getString("bootstrapTicket", null);
            if (msg.what == 1 && allowed == null && ticket != null && requested != null
                    && requested.matches("[0-9a-f]{64}") && ticket.equals(data.getString("enrollmentTicket"))
                    && policy.edit().putString("registration", requested).remove("bootstrapTicket").commit()) {
                allowed = requested;
            }
            if (allowed == null || !allowed.equals(requested)) {
                reply(msg.replyTo, 4);
                return true;
            }
            if (msg.what == 1) {
                release(false);
                peer = msg.replyTo;
                showNotice();
                if (visible()) reply(peer, 1);
                else release(true);
            } else if (peer != null && peer.getBinder().equals(msg.replyTo.getBinder())) {
                if (msg.what == 2) attach(data);
                if (msg.what == 3) detach();
            }
        } catch (PackageManager.NameNotFoundException | RuntimeException error) {
            release(true);
        }
        return true;
    }

    private static void reply(Messenger client, int what) {
        if (client == null) return;
        try { client.send(Message.obtain(null, what)); } catch (RemoteException disconnected) { }
    }

    private void showNotice() {
        NotificationManager nm = getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel(CHANNEL, "Трансляция экрана",
                NotificationManager.IMPORTANCE_DEFAULT));
        PendingIntent stop = PendingIntent.getBroadcast(this, 0, new Intent(this, Stop.class),
                PendingIntent.FLAG_IMMUTABLE);
        Notification notice = new Notification.Builder(this, CHANNEL)
                .setSmallIcon(android.R.drawable.presence_video_online)
                .setContentTitle("Включён показ экрана")
                .setContentText("Tablet Client · " + Consent.settings(this).getString("host", ""))
                .setOngoing(true).setOnlyAlertOnce(true).setDeleteIntent(stop)
                .addAction(new Notification.Action.Builder(null, "Остановить", stop).build()).build();
        nm.notify(NOTICE, notice);
    }
    private boolean visible() {
        NotificationManager nm = getSystemService(NotificationManager.class);
        NotificationChannel channel = nm.getNotificationChannel(CHANNEL);
        return nm.areNotificationsEnabled() && channel != null
                && channel.getImportance() >= NotificationManager.IMPORTANCE_LOW;
    }
    private final Runnable checkNotice = new Runnable() {
        public void run() {
            if (!visible()) { release(true); return; }
            handler.postDelayed(this, 1000);
        }
    };
    private void attach(Bundle data) {
        detach();
        target = data.getParcelable("surface", Surface.class);
        if (!visible() || target == null || !target.isValid()) { release(true); return; }
        int width = data.getInt("width"), height = data.getInt("height");
        if (width < 2 || height < 2 || width > 1920 || height > 1920) { release(true); return; }
        showIndicator();
        display = getSystemService(DisplayManager.class).createVirtualDisplay("Показ экрана K518",
                width, height, getResources().getDisplayMetrics().densityDpi, target,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR);
        if (display == null) { release(true); return; }
        handler.post(checkNotice);
    }
    private void showIndicator() {
        Display screen = getSystemService(DisplayManager.class).getDisplay(Display.DEFAULT_DISPLAY);
        Context ui = createDisplayContext(screen).createWindowContext(
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, null);
        windows = ui.getSystemService(WindowManager.class);
        float density = ui.getResources().getDisplayMetrics().density;
        Button chip = new Button(ui);
        chip.setText("Эфир · Стоп");
        chip.setTextSize(13);
        chip.setAllCaps(false);
        chip.setTextColor(android.graphics.Color.WHITE);
        chip.setMinHeight(0);
        chip.setMinimumHeight(0);
        chip.setPadding((int)(10*density), (int)(3*density), (int)(10*density), (int)(3*density));
        GradientDrawable background = new GradientDrawable();
        background.setColor(0xffa32424);
        background.setCornerRadius(16*density);
        chip.setBackground(background);
        chip.setOnClickListener(view -> revoke(this));
        WindowManager.LayoutParams layout = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.WRAP_CONTENT, WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
                PixelFormat.TRANSLUCENT);
        layout.gravity = Gravity.TOP | Gravity.RIGHT;
        layout.setTitle("Показ экрана K518");
        windows.addView(chip, layout);
        indicator = chip;
    }
    private void detach() {
        handler.removeCallbacks(checkNotice);
        if (display != null) { display.release(); display = null; }
        if (target != null) { target.release(); target = null; }
        if (indicator != null) { windows.removeViewImmediate(indicator); indicator = null; }
    }
    private void release(boolean inform) {
        detach();
        if (inform) reply(peer, 4);
        peer = null;
        getSystemService(NotificationManager.class).cancel(NOTICE);
    }
    @Override public IBinder onBind(Intent intent) { instance = this; return inbox.getBinder(); }
    @Override public boolean onUnbind(Intent intent) { release(false); return false; }
    @Override public void onDestroy() { release(false); instance = null; super.onDestroy(); }
}
