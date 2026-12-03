/* SPDX-License-Identifier: Apache-2.0 */
package com.android.inputmethod.latin;

import android.accessibilityservice.AccessibilityService;
import android.graphics.Rect;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;
import java.util.ArrayDeque;
import java.util.Arrays;

/** Reports only visible editor bounds, in the default portrait K518 display coordinates. */
public final class TabletFields extends AccessibilityService {
    static final int LIMIT = 16;
    static final byte[] EMPTY = new byte[0];
    private static TabletFields service;
    private static long until;
    private static byte[] bounds = EMPTY;
    private final Handler main = new Handler(Looper.getMainLooper());
    private boolean pending;

    // All access is on the IME main looper. The deadline is supplied by the local root owner.
    static byte[] snapshot(long expires) {
        long now = SystemClock.elapsedRealtime();
        if (until <= now || expires <= now) bounds = EMPTY;
        boolean start = until <= now && expires > now;
        until = expires;
        if (service != null && start) service.invalidate();
        return bounds;
    }

    private void invalidate() {
        bounds = EMPTY;
        if (pending || SystemClock.elapsedRealtime() >= until) return;
        pending = true;
        main.post(this::collect);
    }

    private void collect() {
        pending = false;
        if (service != this || SystemClock.elapsedRealtime() >= until) return;
        AccessibilityNodeInfo root = getRootInActiveWindow(0);
        if (root == null) return;
        android.view.WindowManager manager = getSystemService(android.view.WindowManager.class);
        Rect display = manager.getMaximumWindowMetrics().getBounds();
        if (display.width() <= 0 || display.height() <= 0) return;
        ArrayDeque<AccessibilityNodeInfo> queue = new ArrayDeque<>();
        queue.add(root);
        byte[] result = new byte[LIMIT * 4];
        int used = 0, visited = 0;
        Rect box = new Rect();
        while (!queue.isEmpty() && visited++ < 192 && used < result.length
                && SystemClock.elapsedRealtime() < until) {
            AccessibilityNodeInfo node = queue.removeFirst();
            if (!node.isVisibleToUser() || !node.isEnabled()) continue;
            if (node.isEditable()) {
                node.getBoundsInScreen(box);
                if (box.intersect(display)) {
                    // Round inward, so quantization does not include neighbouring controls.
                    result[used++] = (byte)Math.ceil((box.left-display.left)*255.0/display.width());
                    result[used++] = (byte)Math.ceil((box.top-display.top)*255.0/display.height());
                    result[used++] = (byte)((box.right-display.left)*255/display.width());
                    result[used++] = (byte)((box.bottom-display.top)*255/display.height());
                }
            }
            int count = node.getChildCount();
            for (int i=0; i<count && i<192 && queue.size()+visited<192; i++) {
                AccessibilityNodeInfo child = node.getChild(i,0);
                if (child != null) queue.addLast(child);
            }
        }
        if (SystemClock.elapsedRealtime() < until) bounds = Arrays.copyOf(result,used);
    }

    @Override public void onServiceConnected() { service = this; invalidate(); }
    @Override public void onAccessibilityEvent(AccessibilityEvent event) { invalidate(); }
    @Override public void onInterrupt() { bounds = EMPTY; }
    @Override public void onDestroy() {
        if (service == this) { service = null; bounds = EMPTY; }
        main.removeCallbacksAndMessages(null);
        super.onDestroy();
    }
}
