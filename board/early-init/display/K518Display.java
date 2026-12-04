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
        String panel = "/sys/class/backlight/backlight/";
        String maximum = readLevel(panel + "max_brightness");
        while (true) {
            if (!maximum.equals(readLevel(panel + "brightness"))) {
                try (FileWriter out = new FileWriter(panel + "brightness")) {
                    out.write(maximum + "\n");
                }
            }
            Thread.sleep(2000);
        }
    }

    private static String readLevel(String path) throws Exception {
        try (BufferedReader in = new BufferedReader(new FileReader(path))) {
            return in.readLine().trim();
        }
    }
}
