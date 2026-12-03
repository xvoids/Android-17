/* SPDX-License-Identifier: Apache-2.0 */
package com.android.inputmethod.latin;

import android.inputmethodservice.InputMethodService;
import android.net.LocalServerSocket;
import android.net.LocalSocket;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.text.InputType;
import android.view.KeyEvent;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;

import java.io.DataInputStream;
import java.io.IOException;
import java.util.Arrays;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;

/** Local endpoint for the K518 capture owner's already-authorized editing commands. */
final class TabletEditor implements AutoCloseable {
    private final InputMethodService ime;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final LocalServerSocket listener;
    private volatile long editor;
    private long remoteUntil;

    boolean remoteActive() { return SystemClock.elapsedRealtime() < remoteUntil; }

    private volatile boolean closed;

    static TabletEditor start(InputMethodService ime) {
        try {
            return new TabletEditor(ime);
        } catch (IOException unavailable) {
            return null; // Local typing remains available if remote editing cannot start.
        }
    }

    private TabletEditor(InputMethodService ime) throws IOException {
        this.ime = ime;
        listener = new LocalServerSocket("qw1.k518.latinime.v1");
        new Thread(this::listen, "TabletEditor").start();
    }

    void focus(EditorInfo info) {
        editor = info != null && info.inputType != InputType.TYPE_NULL
                ? SystemClock.elapsedRealtimeNanos() : 0;
    }

    private void listen() {
        while (!closed) {
            try (LocalSocket peer = listener.accept()) {
                if (peer.getPeerCredentials().getUid() == 0) receive(peer);
            } catch (IOException ignored) {
                // A disconnected peer never triggers replay.
            }
        }
    }

    private void receive(LocalSocket peer) throws IOException {
        peer.setSoTimeout(200);
        final long target = editor;
        java.io.DataOutputStream out = new java.io.DataOutputStream(peer.getOutputStream());
        out.writeLong(target);
        DataInputStream in = new DataInputStream(peer.getInputStream());
        int operation = in.readUnsignedByte();
        int length = in.readUnsignedByte();
        long expires = in.readLong();
        if (length > 16 || (operation == 1) != (length != 0)) return;
        if (operation == 5) {
            // A cancelled or delayed heartbeat cannot suppress the keyboard beyond its lease.
            long deadline = Math.min(expires, SystemClock.elapsedRealtime() + 500);
            FutureTask<byte[]> query = new FutureTask<>(() -> {
                if (closed) return TabletFields.EMPTY;
                boolean starting = !remoteActive();
                remoteUntil = deadline;
                if (starting && remoteActive() && ime.isInputViewShown()) ime.requestHideSelf(0);
                return TabletFields.snapshot(deadline);
            });
            main.post(query);
            try {
                byte[] fields = query.get(100, TimeUnit.MILLISECONDS);
                out.writeByte(fields.length);
                out.write(fields);
            } catch (Exception unavailable) {
                query.cancel(false);
                out.writeByte(0);
            }
            return;
        }
        if (operation == 14) {
            // Copy is an explicit one-shot read of the selection in this editor.
            FutureTask<byte[]> query = new FutureTask<>(() ->
                    !closed && target != 0 && target == editor && SystemClock.elapsedRealtime() < expires
                            ? selectedText() : new byte[0]);
            main.post(query);
            byte[] selected;
            try { selected = query.get(120, TimeUnit.MILLISECONDS); }
            catch (Exception expired) { query.cancel(false); selected = new byte[0]; }
            try {
                out.writeByte(1);
                out.writeShort(selected.length);
                out.write(selected);
            } finally { Arrays.fill(selected, (byte)0); }
            return;
        }
        if (operation == 15) {
            length = in.readUnsignedShort();
            if (length == 0 || length > MAX_SELECTION_CODE_POINTS) return;
        }
        int[] points = new int[length];
        try {
            for (int i = 0; i < length; ++i) {
                int cp = in.readInt();
                if (!Character.isValidCodePoint(cp) || cp >= 0xd800 && cp <= 0xdfff
                        || Character.isISOControl(cp) && cp != '\n' && cp != '\t') return;
                points[i] = cp;
            }
            String text = new String(points, 0, length);
            long until = Math.min(expires, SystemClock.elapsedRealtime() + 120);
            FutureTask<Integer> task = new FutureTask<>(() ->
                    closed || target != editor || SystemClock.elapsedRealtime() >= until
                            ? 2 : apply(operation, text));
            main.post(task);
            try {
                out.writeByte(task.get(150, TimeUnit.MILLISECONDS));
            } catch (Exception uncertain) {
                task.cancel(false);
                out.writeByte(3);
            }
        } finally {
            Arrays.fill(points, 0);
        }
    }

    private static final int MAX_SELECTION_CODE_POINTS = 999;

    private byte[] selectedText() {
        EditorInfo info = ime.getCurrentInputEditorInfo();
        InputConnection connection = ime.getCurrentInputConnection();
        if (info == null || connection == null) return new byte[0];
        int kind = info.inputType & InputType.TYPE_MASK_CLASS;
        int variation = info.inputType & InputType.TYPE_MASK_VARIATION;
        if (kind == InputType.TYPE_NULL ||
                (kind == InputType.TYPE_CLASS_NUMBER && variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD) ||
                (kind == InputType.TYPE_CLASS_TEXT && (variation == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
                 variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD ||
                 variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD))) return new byte[0];
        CharSequence value = connection.getSelectedText(0);
        if (value == null || value.length() > 2 * MAX_SELECTION_CODE_POINTS || Character.codePointCount(value,0,value.length()) > MAX_SELECTION_CODE_POINTS)
            return new byte[0];
        return value.toString().getBytes(java.nio.charset.StandardCharsets.UTF_8);
    }

    private int apply(int operation, String text) {
        // The viewer's keyboard toggle concerns its own focus; it can be used
        // before selecting an editor on the tablet.
        if (operation == 4) return 1;
        InputConnection connection = ime.getCurrentInputConnection();
        if (editor == 0 || connection == null) return 2;
        switch (operation) {
            case 15:
            case 1:
                connection.finishComposingText();
                return connection.commitText(text, 1) ? 1 : 3;
            case 2:
                ime.sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL);
                return 1;
            case 3:
                if (!ime.sendDefaultEditorAction(true)) ime.sendDownUpKeyEvents(KeyEvent.KEYCODE_ENTER);
                return 1;
            case 6: ime.sendDownUpKeyEvents(KeyEvent.KEYCODE_DPAD_LEFT); break;
            case 7: ime.sendDownUpKeyEvents(KeyEvent.KEYCODE_DPAD_RIGHT); break;
            case 8: ime.sendDownUpKeyEvents(KeyEvent.KEYCODE_DPAD_UP); break;
            case 9: ime.sendDownUpKeyEvents(KeyEvent.KEYCODE_DPAD_DOWN); break;
            case 10: ime.sendDownUpKeyEvents(KeyEvent.KEYCODE_FORWARD_DEL); break;
            case 11:
                return connection.performContextMenuAction(android.R.id.selectAll) ? 1 : 2;
            case 12:
            case 13:
                int key = operation == 12 ? KeyEvent.KEYCODE_DPAD_LEFT : KeyEvent.KEYCODE_DPAD_RIGHT;
                long now = SystemClock.uptimeMillis();
                int shift = KeyEvent.META_SHIFT_ON | KeyEvent.META_SHIFT_LEFT_ON;
                KeyEvent modifier = new KeyEvent(now, now, KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_SHIFT_LEFT, 0, shift);
                KeyEvent arrow = new KeyEvent(now, now, KeyEvent.ACTION_DOWN, key, 0, shift);
                boolean sent = connection.sendKeyEvent(modifier);
                sent &= connection.sendKeyEvent(arrow);
                sent &= connection.sendKeyEvent(KeyEvent.changeAction(arrow, KeyEvent.ACTION_UP));
                sent &= connection.sendKeyEvent(KeyEvent.changeAction(modifier, KeyEvent.ACTION_UP));
                return sent ? 1 : 3;
            default:
                return 2;
        }
        return 1;
    }

    @Override public void close() {
        closed = true;
        remoteUntil = 0;
        TabletFields.snapshot(0);
        editor = 0;
        try { listener.close(); } catch (IOException ignored) { }
    }
}
