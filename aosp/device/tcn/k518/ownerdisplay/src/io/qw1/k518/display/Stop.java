package io.qw1.k518.display;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

public final class Stop extends BroadcastReceiver {
    @Override public void onReceive(Context context, Intent intent) {
        Mirror.revoke(context);
    }
}
