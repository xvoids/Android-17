import android.os.Binder;
import android.os.IBinder;
import android.os.PowerManager;
import android.os.WorkSource;
import java.lang.reflect.Method;
import java.io.BufferedReader;
import java.io.FileReader;
import java.io.FileWriter;

// Runs under init on TEST running Android 13. The binder token belongs to this process.
public final class K518Display {
    private static final IBinder TOKEN = new Binder();
    public static void main(String[] args) throws Exception {
        Class<?> manager = Class.forName("android.os.ServiceManager");
        IBinder service = (IBinder) manager.getMethod("getService", String.class).invoke(null, "power");
        if (service == null) throw new IllegalStateException("power service unavailable");
        Class<?> api = Class.forName("android.os.IPowerManager");
        Object power = Class.forName("android.os.IPowerManager$Stub")
                .getMethod("asInterface", IBinder.class).invoke(null, service);
        service.linkToDeath(() -> System.exit(1), 0);
        Method acquire = api.getMethod("acquireWakeLock", IBinder.class, int.class,
                String.class, String.class, WorkSource.class, String.class, int.class,
                Class.forName("android.os.IWakeLockCallback"));
        acquire.invoke(power, TOKEN, PowerManager.SCREEN_BRIGHT_WAKE_LOCK | PowerManager.ACQUIRE_CAUSES_WAKEUP,
                "K518:TradingDisplay", "android", null, null, 0, null);
        Object display = Class.forName("android.hardware.display.IDisplayManager$Stub")
                .getMethod("asInterface", IBinder.class).invoke(null,
                        manager.getMethod("getService", String.class).invoke(null, "display"));
        Method info = Class.forName("android.hardware.display.IDisplayManager")
                .getMethod("getBrightnessInfo", int.class);
        java.lang.reflect.Field level = Class.forName("android.hardware.display.BrightnessInfo")
                .getField("adjustedBrightness");
        String panel = "/sys/class/backlight/backlight/";
        int maximum = Integer.parseInt(readLevel(panel + "max_brightness"));
        while (true) {
            Object state = info.invoke(display, 0);
            if (state != null) {
                float requested = level.getFloat(state);
                if (Float.isFinite(requested) && requested >= 0 && requested <= 1) {
                    int target = Math.max(1, Math.round(requested * maximum));
                    if (target != Integer.parseInt(readLevel(panel + "brightness"))) {
                        try (FileWriter out = new FileWriter(panel + "brightness")) {
                            out.write(target + "\n");
                        }
                    }
                }
            }
            Thread.sleep(250);
        }
    }
    private static String readLevel(String path) throws Exception {
        try (BufferedReader in = new BufferedReader(new FileReader(path))) {
            return in.readLine().trim();
        }
    }
}
