package io.qw1.k518.display;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.NotificationManager;
import android.content.Context;
import android.content.SharedPreferences;
import android.os.Bundle;
import android.os.UserManager;
import android.view.WindowManager;

public final class Consent extends Activity {
    static final String CLIENT = "io.qw1.tablet.client";

    static SharedPreferences settings(Context context) {
        return context.getSharedPreferences("owner", MODE_PRIVATE);
    }

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        getWindow().setHideOverlayWindows(true);
        String scope = getIntent().getStringExtra("registration");
        String host = getIntent().getStringExtra("host");
        String id = getIntent().getStringExtra("id");
        if (!CLIENT.equals(getCallingPackage()) || !getSystemService(UserManager.class).isSystemUser()
                || scope == null || !scope.matches("[0-9a-f]{64}")
                || host == null || !host.matches("[A-Za-z0-9.-]{1,253}")
                || id == null || !id.matches("[A-Za-z0-9_-]{1,128}")) {
            finish();
            return;
        }
        new AlertDialog.Builder(this).setTitle("Автоматический показ экрана")
            .setMessage("Разрешить передачу экрана " + id + " на " + host
                + " после каждой перезагрузки? Во время показа будет видно уведомление. "
                + "Кнопка «Остановить» также отключит автозапуск.")
            .setNegativeButton("Отмена", (dialog, which) -> finish())
            .setPositiveButton("Включить", (dialog, which) -> {
                if (getSystemService(NotificationManager.class).areNotificationsEnabled()) approve();
                else requestPermissions(new String[]{android.Manifest.permission.POST_NOTIFICATIONS}, 1);
            }).setOnCancelListener(dialog -> finish()).show();
    }

    @Override public void onRequestPermissionsResult(int code, String[] names, int[] results) {
        super.onRequestPermissionsResult(code, names, results);
        if (code == 1 && getSystemService(NotificationManager.class).areNotificationsEnabled()) approve();
        else finish();
    }

    private void approve() {
        if (settings(this).edit().putString("registration", getIntent().getStringExtra("registration"))
                .putString("host", getIntent().getStringExtra("host")).commit()) setResult(RESULT_OK,new android.content.Intent().putExtra("registration",getIntent().getStringExtra("registration")));
        finish();
    }
}
