package com.android.server;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.content.pm.PackageInfo;
import android.content.pm.ProviderInfo;
import android.content.pm.Signature;
import android.net.LocalSocket;
import android.net.LocalSocketAddress;
import android.net.Uri;
import android.os.Bundle;
import android.os.ParcelFileDescriptor;
import android.os.Process;
import android.os.ResultReceiver;
import android.os.SystemClock;
import android.os.SystemProperties;
import android.os.UserHandle;
import android.util.Log;

import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.Arrays;
import java.util.concurrent.atomic.AtomicBoolean;

final class K518ManagerGateway extends BroadcastReceiver {
    static final String ACTION = "io.qw1.android17mng.MANAGE";
    private static final Path PROFILES = Path.of("/system_ext/etc/android17-mng");
    private static final LocalSocketAddress SOCKET = new LocalSocketAddress(
            "/dev/socket/android17_mng_control", LocalSocketAddress.Namespace.FILESYSTEM);
    private static final LocalSocketAddress TABLET_SOCKET = new LocalSocketAddress(
            "/dev/socket/qw1_tablet_setup", LocalSocketAddress.Namespace.FILESYSTEM);
    private static final byte[] TABLET_PRODUCT = Arrays.copyOf(
            "tablet-client".getBytes(StandardCharsets.US_ASCII), 32);
    private static final byte[] BRIDGE_PRODUCT = Arrays.copyOf(
            "uart-pty-bridge".getBytes(StandardCharsets.US_ASCII), 32);
    private static final byte[] CUBE_PRODUCT = Arrays.copyOf(
            "cube-server".getBytes(StandardCharsets.US_ASCII), 32);
    private static final int MAGIC = 0x4d4e4732;
    private static final int VENDING_OWNER_MAGIC = 0x4d4e4755;
    private static final String VENDING_PACKAGE = "com.tcn.vending";
    private static final Path VENDING_CERT = PROFILES.resolve("tcn-vending-owner.sha256");
    private static final int STATUS = 1, INSTALL = 2, ROLLBACK = 3, REMOVE = 4, RESUME_TABLET = 7;
    private static final int CONFIGURE_CUBE = 9, ENROLL_CUBE = 10, CUBE_CREDENTIAL_SIZE = 129;
    private static final int STAGE_REGISTRATION = 11, READ_REGISTRATION = 12, CLEAR_REGISTRATION = 13;
    private static final int LIMIT = 32 * 1024 * 1024;
    private static final int SIGNATURE_LIMIT = 4096;

    private final AtomicBoolean busy = new AtomicBoolean();

    static void registerOnBoot(Context context) {
        try {
            if (Files.isDirectory(PROFILES)) {
                context.registerReceiver(new K518ManagerGateway(), new IntentFilter(ACTION),
                        Context.RECEIVER_EXPORTED);
                if (Files.isRegularFile(VENDING_CERT)) registerVendingOwner(context);
            }
        } catch (RuntimeException error) {
            Log.w("K518ManagerGateway", "Unable to register Android17_MNG gateway", error);
        }
    }

    private static void registerVendingOwner(Context context) {
        IntentFilter filter = new IntentFilter(Intent.ACTION_PACKAGE_ADDED);
        filter.addAction(Intent.ACTION_PACKAGE_REMOVED);
        filter.addAction(Intent.ACTION_PACKAGE_REPLACED);
        filter.addDataScheme("package");
        filter.addDataSchemeSpecificPart(VENDING_PACKAGE, android.os.PatternMatcher.PATTERN_LITERAL);
        context.registerReceiver(new BroadcastReceiver() {
            @Override public void onReceive(Context received, Intent intent) {
                scheduleVendingOwner(received);
            }
        }, filter, Context.RECEIVER_NOT_EXPORTED);
        // SystemServer calls us before PHASE_THIRD_PARTY_APPS_CAN_START.
        // Finish the initial handoff before the trading app can open its UART.
        syncVendingOwner(context, true);
    }

    private static void scheduleVendingOwner(Context context) {
        new Thread(() -> syncVendingOwner(context, false), "K518VendingUartOwner").start();
    }

    private static int vendingUid(Context context, byte[] trusted) throws NoSuchAlgorithmException {
        PackageManager manager = context.getPackageManager();
        try {
            PackageInfo app = manager.getPackageInfo(VENDING_PACKAGE,
                    PackageManager.PackageInfoFlags.of(PackageManager.GET_SIGNING_CERTIFICATES));
            if (app.applicationInfo == null || app.applicationInfo.targetSdkVersion != 27 ||
                    app.signingInfo == null) return 0;
            int uid = app.applicationInfo.uid;
            if (uid < 10000 || uid > 19999) return 0;
            String[] packages = manager.getPackagesForUid(uid);
            Signature[] signing = app.signingInfo.getApkContentsSigners();
            if (packages == null || packages.length != 1 || !VENDING_PACKAGE.equals(packages[0]) ||
                    signing == null || signing.length != 1 ||
                    !MessageDigest.isEqual(trusted,
                            MessageDigest.getInstance("SHA-256").digest(signing[0].toByteArray()))) return 0;
            return uid;
        } catch (PackageManager.NameNotFoundException missing) {
            return 0;
        }
    }

    private static synchronized void syncVendingOwner(Context context, boolean starting) {
        try {
            byte[] trusted = Files.readAllBytes(VENDING_CERT);
            if (trusted.length != 32) throw new IOException("Invalid vending signer digest");
            int attempts = starting ? 3 : 30;
            for (int attempt = 0; attempt < attempts; attempt++) {
                int uid = vendingUid(context, trusted);
                boolean requested = false;
                try (LocalSocket socket = new LocalSocket(LocalSocket.SOCKET_STREAM)) {
                    socket.connect(SOCKET);
                    socket.setSoTimeout(starting ? 8000 : 2000);
                    DataOutputStream out = new DataOutputStream(socket.getOutputStream());
                    out.writeInt(VENDING_OWNER_MAGIC);
                    out.writeInt(uid);
                    requested = true;
                    out.writeByte(starting ? 1 : 0);
                    out.write(new byte[39]);
                    out.flush();
                    DataInputStream in = new DataInputStream(socket.getInputStream());
                    if (in.readInt() != VENDING_OWNER_MAGIC) throw new IOException("Invalid UART owner response");
                    int result = in.readInt();
                    if (result == 0 || result == 75) return; // PTY владельца не меняем.
                    Log.w("K518ManagerGateway", "Unable to set vending UART owner, code " + result);
                    return;
                } catch (IOException retry) {
                    if ((starting && requested) || attempt == attempts - 1) throw retry;
                    SystemClock.sleep(starting ? 100 : 500);
                }
            }
        } catch (IOException | NoSuchAlgorithmException | RuntimeException error) {
            Log.w("K518ManagerGateway", "Unable to synchronize vending UART owner", error);
        }
    }

    private static final class Installer {
        final String packageName;
        final byte[] product;

        Installer(String packageName, byte[] product) {
            this.packageName = packageName;
            this.product = product;
        }
    }

    private static Installer authorized(Context context, int uid) {
        if (uid < Process.FIRST_APPLICATION_UID ||
                !Process.myUserHandle().equals(UserHandle.getUserHandleForUid(uid))) return null;
        PackageManager packages = context.getPackageManager();
        try {
            String[] names = packages.getPackagesForUid(uid);
            if (names == null || names.length != 1) return null;
            String name = names[0];
            // Имя берётся из PackageManager. Профиль читает только прошивка.
            if (!name.matches("[A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)+")) return null;
            Path file = PROFILES.resolve(name + ".installer");
            if (!Files.isRegularFile(file)) return null;
            byte[] profile = Files.readAllBytes(file);
            if (profile.length < 33 || profile.length > 63 ||
                    uid != packages.getPackageUid(name, PackageManager.PackageInfoFlags.of(0)) ||
                    !packages.hasSigningCertificate(name, Arrays.copyOf(profile, 32),
                            PackageManager.CERT_INPUT_SHA256)) return null;
            String product = new String(profile, 32, profile.length - 32, StandardCharsets.US_ASCII);
            if (!product.matches("[a-z][a-z0-9-]{0,30}")) return null;
            return new Installer(name, Arrays.copyOfRange(profile, 32, 64));
        } catch (PackageManager.NameNotFoundException | IOException error) {
            return null;
        }
    }

    @Override public void onReceive(Context context, Intent intent) {
        if (!ACTION.equals(intent.getAction())) return;
        int uid = getSentFromUid();
        Installer installer = authorized(context, uid);
        if (installer == null) return;
        ResultReceiver reply = intent.getParcelableExtra("reply", ResultReceiver.class);
        if (reply == null) return;
        int op = intent.getIntExtra("op", 0);
        boolean cube = Arrays.equals(installer.product, CUBE_PRODUCT);
        boolean draft = op >= STAGE_REGISTRATION && op <= CLEAR_REGISTRATION
                && Arrays.equals(installer.product, TABLET_PRODUCT);
        if (!draft && (op < STATUS || op > REMOVE) && !(op == RESUME_TABLET && Arrays.equals(installer.product, TABLET_PRODUCT))
                && !(cube && (op == CONFIGURE_CUBE || op == ENROLL_CUBE))) {
            reply.send(64, null);
            return;
        }
        int address = op == CONFIGURE_CUBE ? ipv4(intent.getStringExtra("listenAddress")) : 0;
        if (op == CONFIGURE_CUBE && address == 0) {
            reply.send(65, null);
            return;
        }
        if (!busy.compareAndSet(false, true)) {
            reply.send(75, null);
            return;
        }
        PendingResult pending = goAsync();
        // URI-выдача действует до finish(). Открытие файлов не занимает главный поток.
        new Thread(() -> {
            boolean tablet = Arrays.equals(installer.product, TABLET_PRODUCT);
            boolean received = false;
            try (ParcelFileDescriptor pkg = open(context, installer.packageName, uid, op, "bundle");
                 ParcelFileDescriptor sig = tablet ? null :
                         open(context, installer.packageName, uid, op, "signature");
                 ParcelFileDescriptor credential = open(context, installer.packageName, uid, op, "credential")) {
                // Открытые дескрипторы переживают отзыв URI-разрешения. Долгая
                // установка выполняется без удержания BroadcastReceiver.
                received = true;
                pending.finish();
                if (draft) registrationDraft(op, intent, reply);
                else if (tablet) relayTablet(op, pkg, intent, reply);
                else {
                    boolean serviceWindow = op != STATUS && Arrays.equals(installer.product, BRIDGE_PRODUCT)
                            && intent.getBooleanExtra("serviceWindow", false);
                    relay(installer.product, op, serviceWindow, address, pkg, sig, credential, reply);
                }
            } catch (IOException | RuntimeException error) {
                reply.send(74, null);
            } finally {
                busy.set(false);
                if (!received) pending.finish();
            }
        }, "K518ManagerGateway").start();
    }

    // The verified installer can be removed between the server commit and its reply.
    // The system user owns this credential-encrypted directory independently of the APK.
    private static final android.util.AtomicFile DRAFT_FILE = new android.util.AtomicFile(
            new java.io.File("/data/system_ce/0/k518-tablet-registration"));

    private static void clearRegistrationDraft() throws IOException {
        DRAFT_FILE.delete();
        if (DRAFT_FILE.getBaseFile().exists()) throw new IOException("Cannot clear pending registration");
    }

    private static void registrationDraft(int op, Intent intent, ResultReceiver reply) throws IOException {
        byte[] saved = DRAFT_FILE.getBaseFile().exists() ? DRAFT_FILE.readFully() : null;
        if (op == READ_REGISTRATION) {
            Bundle result = new Bundle();
            result.putByteArray("draftBytes", saved);
            reply.send(0, result);
            return;
        }
        byte[] bytes = intent.getByteArrayExtra("draftBytes");
        if (bytes == null || bytes.length == 0 || bytes.length > 4096) {
            reply.send(65, null);
            return;
        }
        if (saved != null && !Arrays.equals(saved, bytes)) {
            reply.send(75, null);
            return;
        }
        if (op == CLEAR_REGISTRATION) clearRegistrationDraft();
        else if (saved == null) {
            java.io.FileOutputStream out = DRAFT_FILE.startWrite();
            try {
                android.system.Os.fchmod(out.getFD(), 0600);
                out.write(bytes);
                DRAFT_FILE.finishWrite(out);
            } catch (android.system.ErrnoException | IOException error) {
                DRAFT_FILE.failWrite(out);
                throw new IOException("Cannot store pending registration", error);
            }
            if (!Arrays.equals(bytes, DRAFT_FILE.readFully())) throw new IOException("Incomplete pending registration");
        }
        reply.send(0, null);
    }

    private static ParcelFileDescriptor open(Context context, String packageName, int uid, int op, String part)
            throws IOException {
        if (op == INSTALL ? part.equals("credential") : op != ENROLL_CUBE || !part.equals("credential"))
            return null;
        String authority = packageName + ".payload";
        ProviderInfo provider = context.getPackageManager().resolveContentProvider(authority,
                PackageManager.ComponentInfoFlags.of(0));
        if (provider == null || !packageName.equals(provider.packageName) ||
                provider.applicationInfo.uid != uid) throw new IOException("Unexpected payload provider");
        // Путь выбирает шлюз. От APK принимаем только тип операции и канал ответа.
        Uri uri = new Uri.Builder().scheme("content").authority(authority).appendPath(part).build();
        return context.getContentResolver().openFileDescriptor(uri, "r");
    }

    private static int size(ParcelFileDescriptor file, int maximum) throws IOException {
        long size = file == null ? -1 : file.getStatSize();
        if (size <= 0 || size > maximum) throw new IOException("Invalid input file length");
        return (int) size;
    }

    private static void transfer(ParcelFileDescriptor file, DataOutputStream out, int remaining)
            throws IOException {
        try (InputStream source = new ParcelFileDescriptor.AutoCloseInputStream(
                ParcelFileDescriptor.dup(file.getFileDescriptor()))) {
            byte[] buffer = new byte[16384];
            while (remaining > 0) {
                int count = source.read(buffer, 0, Math.min(remaining, buffer.length));
                if (count < 0) throw new IOException("Incomplete manager request");
                out.write(buffer, 0, count);
                remaining -= count;
            }
        }
    }

    private static int ipv4(String address) {
        if (address == null || !address.matches("[0-9]{1,3}(\\.[0-9]{1,3}){3}")) return 0;
        int result = 0;
        for (String part : address.split("\\.")) {
            int octet = Integer.parseInt(part);
            if (octet > 255) return 0;
            result = (result << 8) | octet;
        }
        return result;
    }

    private static void relay(byte[] product, int op, boolean serviceWindow, int address, ParcelFileDescriptor bundle,
                              ParcelFileDescriptor signature, ParcelFileDescriptor credential, ResultReceiver reply)
            throws IOException {
        int length = op == INSTALL ? size(bundle, LIMIT) : op == CONFIGURE_CUBE ? 4 :
                op == ENROLL_CUBE ? CUBE_CREDENTIAL_SIZE : 0;
        int sigLength = op == INSTALL ? size(signature, SIGNATURE_LIMIT) : 0;
        try (LocalSocket socket = new LocalSocket(LocalSocket.SOCKET_STREAM)) {
            socket.connect(SOCKET);
            socket.setSoTimeout(serviceWindow ? 255000 : 25000);
            DataOutputStream out = new DataOutputStream(socket.getOutputStream());
            out.writeInt(MAGIC);
            out.writeInt((op << 24) | (serviceWindow ? 1 << 16 : 0));
            out.writeInt(length);
            out.writeInt(sigLength);
            out.write(product);
            if (op == INSTALL) {
                transfer(bundle, out, length);
                transfer(signature, out, sigLength);
            } else if (op == CONFIGURE_CUBE) out.writeInt(address);
            else if (op == ENROLL_CUBE) {
                byte[] input = new byte[CUBE_CREDENTIAL_SIZE];
                try (DataInputStream source = new DataInputStream(new ParcelFileDescriptor.AutoCloseInputStream(
                        ParcelFileDescriptor.dup(credential.getFileDescriptor())))) {
                    source.readFully(input);
                    if (source.read() != -1) throw new IOException("Invalid credential length");
                    out.write(input);
                } finally {
                    Arrays.fill(input, (byte) 0);
                }
            }
            out.flush();
            DataInputStream in = new DataInputStream(socket.getInputStream());
            if (in.readInt() != MAGIC) throw new IOException("Invalid manager response");
            int status = in.readInt();
            Bundle result = new Bundle();
            result.putLong("current", Integer.toUnsignedLong(in.readInt()));
            result.putLong("previous", Integer.toUnsignedLong(in.readInt()));
            result.putBoolean("running", in.readInt() != 0);
            if (Arrays.equals(product, CUBE_PRODUCT)) {
                int current = in.readInt();
                if (current != 0) result.putString("listenAddress",
                        (current >>> 24) + "." + ((current >>> 16) & 255) + "."
                                + ((current >>> 8) & 255) + "." + (current & 255));
            }
            reply.send(status, result);
        }
    }

    private static void relayTablet(int op, ParcelFileDescriptor bundle, Intent request, ResultReceiver reply)
            throws IOException {
        int length = op == INSTALL ? size(bundle, 33555016) : 0;
        if (op == INSTALL && (request.hasExtra("id") || request.hasExtra("host") ||
                request.hasExtra("serial") || request.hasExtra("key"))) {
            byte[] key = request.getByteArrayExtra("key");
            try {
                String id = request.getStringExtra("id");
                String host = request.getStringExtra("host");
                String serial = SystemProperties.get("ro.serialno", "");
                if (id == null || !id.matches("[A-Za-z0-9_-]{1,48}") ||
                        host == null || !host.matches("[A-Za-z0-9.-]{1,253}") ||
                        serial.isEmpty() || !serial.equals(request.getStringExtra("serial")) ||
                        key == null || key.length != 32) {
                    reply.send(65, null);
                    return;
                }
                sendTablet('P', (id + "\n" + host + "\n").getBytes(StandardCharsets.US_ASCII),
                        key, bundle, length, reply);
            } finally {
                if (key != null) Arrays.fill(key, (byte) 0);
            }
            return;
        }
        sendTablet(op == INSTALL ? 'B' : op == ROLLBACK ? 'R' : op == REMOVE ? 'U' : op == RESUME_TABLET ? 'A' : 'M',
                null, null, bundle, length, reply);
    }

    private static void sendTablet(int command, byte[] registration, byte[] key,
                                   ParcelFileDescriptor bundle, int length, ResultReceiver reply)
            throws IOException {
        SystemProperties.set("ctl.start", "qw1_tablet_provision");
        long deadline = SystemClock.elapsedRealtime() + 2500;
        for (;;) {
            try (LocalSocket socket = new LocalSocket(LocalSocket.SOCKET_STREAM)) {
                try {
                    socket.connect(TABLET_SOCKET);
                } catch (IOException retry) {
                    if (SystemClock.elapsedRealtime() >= deadline) throw retry;
                    SystemClock.sleep(50);
                    continue;
                }
                socket.setSoTimeout(240000);
                DataOutputStream out = new DataOutputStream(socket.getOutputStream());
                out.writeByte(command);
                if (registration != null) {
                    out.write(registration);
                    out.write(key);
                }
                if (length != 0) {
                    out.writeInt(length);
                    transfer(bundle, out, length);
                }
                out.flush();
                socket.shutdownOutput();
                InputStream input = socket.getInputStream();
                int status = input.read();
                if (status < 0) throw new IOException("Incomplete Tablet Client response");
                Bundle result = null;
                if (command == 'M' && status <= 2) {
                    result = new Bundle();
                    result.putString("serial", SystemProperties.get("ro.serialno", ""));
                    if (status != 1) {
                        byte[] bytes = input.readNBytes(320);
                        String[] lines = new String(bytes, StandardCharsets.US_ASCII).split("\n", -1);
                        boolean extended = lines.length == 5;
                        if ((!extended && lines.length != 4) || !lines[0].matches("[A-Za-z0-9_-]{1,48}") ||
                                !lines[1].matches("[A-Za-z0-9.-]{1,253}") ||
                                !lines[2].matches("[01]") || (extended && !lines[3].matches("[01]")) || !lines[lines.length-1].isEmpty())
                            throw new IOException("Invalid Tablet Client status");
                        result.putString("id", lines[0]);
                        result.putString("host", lines[1]);
                        result.putBoolean("canResume", extended && "1".equals(lines[3]));
                        result.putBoolean("previous", "1".equals(lines[2]));
                    }
                }
                if ((command == 'P' || command == 'U') && status == 0) {
                    clearRegistrationDraft();
                }
                reply.send(status, result);
                return;
            }
        }
    }
}
