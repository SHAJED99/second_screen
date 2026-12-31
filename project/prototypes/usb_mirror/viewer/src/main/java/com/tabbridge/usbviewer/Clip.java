package com.tabbridge.usbviewer;

import android.content.AttributionSource;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.ContextWrapper;
import android.os.Build;
import android.os.Looper;
import android.os.PersistableBundle;
import android.util.Base64;
import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.lang.reflect.Constructor;
import java.lang.reflect.Field;
import java.nio.charset.StandardCharsets;

/**
 * Shares copied text with the PC. Started over adb with app_process, not as part of the app:
 * Android lets the adb shell use the clipboard while another app is open.
 * Each line on either stream is "C " and the text as Base64.
 */
public final class Clip {
    private static final int LIMIT = 100_000;
    private static ClipboardManager clipboard;
    private static String last;

    public static void main(String[] args) throws Exception {
        Looper.prepareMainLooper();
        clipboard = (ClipboardManager) new Shell().getSystemService(Context.CLIPBOARD_SERVICE);
        clipboard.addPrimaryClipChangedListener(Clip::changed);
        Thread input = new Thread(Clip::read);
        input.start();
        System.out.println("READY");
        Looper.loop();
    }

    private static void read() {
        try {
            BufferedReader in = new BufferedReader(
                    new InputStreamReader(System.in, StandardCharsets.UTF_8));
            for (String line; (line = in.readLine()) != null; ) {
                if (!line.startsWith("C ")) continue;
                String text = new String(Base64.decode(line.substring(2), 0), StandardCharsets.UTF_8);
                synchronized (Clip.class) {
                    last = text;
                    clipboard.setPrimaryClip(ClipData.newPlainText("TabBridge", text));
                }
            }
        } catch (Exception e) {
            e.printStackTrace();
        }
        System.exit(0); // The PC closed the connection.
    }

    private static synchronized void changed() {
        ClipData clip = clipboard.getPrimaryClip();
        if (clip == null || clip.getItemCount() == 0) return;
        PersistableBundle extras = clip.getDescription().getExtras();
        // Password managers mark what they copy.
        if (extras != null && extras.getBoolean("android.content.extra.IS_SENSITIVE")) return;
        CharSequence value = clip.getItemAt(0).getText();
        if (value == null || value.length() == 0 || value.length() > LIMIT) return;
        String text = value.toString();
        if (text.equals(last)) return;
        last = text;
        System.out.println("C " + Base64.encodeToString(
                text.getBytes(StandardCharsets.UTF_8), Base64.NO_WRAP));
    }

    /** A context that identifies itself as the adb shell. */
    private static final class Shell extends ContextWrapper {
        private static final String NAME = "com.android.shell";

        Shell() throws Exception {
            super(system());
        }

        private static Context system() throws Exception {
            Class<?> type = Class.forName("android.app.ActivityThread");
            Constructor<?> constructor = type.getDeclaredConstructor();
            constructor.setAccessible(true);
            Object thread = constructor.newInstance();
            set(type, "sCurrentActivityThread", null, thread);
            set(type, "mSystemThread", thread, true);
            return (Context) type.getDeclaredMethod("getSystemContext").invoke(thread);
        }

        private static void set(Class<?> type, String name, Object target, Object value)
                throws Exception {
            Field field = type.getDeclaredField(name);
            field.setAccessible(true);
            field.set(target, value);
        }

        @Override public String getPackageName() { return NAME; }
        @Override public String getOpPackageName() { return NAME; }
        @Override public Context getApplicationContext() { return this; }
        @Override public AttributionSource getAttributionSource() {
            return Build.VERSION.SDK_INT < 31 ? null
                    : new AttributionSource.Builder(2000).setPackageName(NAME).build();
        }

        @Override public Object getSystemService(String name) {
            Object service = super.getSystemService(name);
            try {
                // The manager reports the name of the context that it holds.
                set(ClipboardManager.class, "mContext", service, this);
            } catch (Exception e) {
                throw new IllegalStateException(e);
            }
            return service;
        }
    }
}
