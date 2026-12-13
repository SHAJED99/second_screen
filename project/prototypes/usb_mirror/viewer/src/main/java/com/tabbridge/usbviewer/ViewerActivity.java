package com.tabbridge.usbviewer;

import android.app.Activity;
import android.graphics.Color;
import android.media.MediaCodec;
import android.media.MediaCodecInfo;
import android.media.MediaFormat;
import android.net.LocalServerSocket;
import android.net.LocalSocket;
import android.os.Build;
import android.os.Bundle;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.ViewConfiguration;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.TextView;
import android.widget.Toast;

import java.io.BufferedInputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;

/** A single foreground session. Closing the activity releases the USB stream. */
public final class ViewerActivity extends Activity implements SurfaceHolder.Callback {
    private volatile LocalSocket socket;
    private volatile LocalServerSocket listener;
    private TextView status;
    private TextView fpsLabel;
    private int rendered;
    private long sampleStart;
    private final Runnable refreshFps = new Runnable() {
        @Override public void run() {
            if (stopping) return;
            long now = android.os.SystemClock.elapsedRealtime();
            long elapsed = Math.max(1, now - sampleStart);
            fpsLabel.setText(getString(R.string.fps, Math.round(rendered * 1000f / elapsed)));
            rendered = 0;
            sampleStart = now;
            fpsLabel.postDelayed(this, 1000);
        }
    };
    private FrameLayout root;
    private SurfaceView video;
    private Button stop;
    private Thread worker;
    private volatile DataOutputStream control;
    private volatile int viewport;
    private boolean touch;
    private Gestures gestures;
    private final ExecutorService controls = Executors.newSingleThreadExecutor();
    private Button toggle;

    // Negative control words share the acknowledgement channel.
    private void sendControl(int value) {
        DataOutputStream out = control;
        if (out == null || stopping || controls.isShutdown()) return;
        controls.execute(() -> {
            try { synchronized (out) { out.writeInt(value); } }
            catch (IOException failure) { disconnect(); }
        });
    }
    private volatile boolean stopping;
    private final Runnable hide = () -> {
        stop.setVisibility(View.GONE);
        if (toggle != null) toggle.setVisibility(View.GONE);
    };

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        if (!getIntent().getBooleanExtra("adaptive", false))
            setRequestedOrientation(android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
        if (Build.VERSION.SDK_INT >= 28) {
            WindowManager.LayoutParams params = getWindow().getAttributes();
            params.layoutInDisplayCutoutMode = Build.VERSION.SDK_INT >= 30
                    ? WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
                    : WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
            getWindow().setAttributes(params);
        }
        // Keep the video edge-to-edge when the system bars appear or the phone rotates.
        if (Build.VERSION.SDK_INT >= 30) getWindow().setDecorFitsSystemWindows(false);
        root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        video = new SurfaceView(this) {
            @Override public boolean performClick() {
                super.performClick();
                showControls();
                return true;
            }
            @Override public boolean onTouchEvent(MotionEvent event) {
                if (gestures == null || !touch || control == null || status.getVisibility() == View.VISIBLE) {
                    if (event.getActionMasked() == MotionEvent.ACTION_UP) performClick();
                    return true;
                }
                return onVideoTouch(this, event);
            }
        };
        video.setClickable(true);
        video.setContentDescription(getString(R.string.controls));
        video.getHolder().addCallback(this);
        root.addView(video);
        fpsLabel = new TextView(this);
        fpsLabel.setTextSize(12);
        fpsLabel.setTypeface(android.graphics.Typeface.MONOSPACE, android.graphics.Typeface.BOLD);
        fpsLabel.setTextColor(Color.rgb(105, 255, 218));
        int pad = Math.round(6 * getResources().getDisplayMetrics().density);
        android.graphics.drawable.GradientDrawable badge = new android.graphics.drawable.GradientDrawable();
        badge.setColor(0xD00A172B);
        badge.setCornerRadius(pad);
        fpsLabel.setBackground(badge);
        fpsLabel.setPadding(2*pad, pad, 2*pad, pad);
        fpsLabel.setVisibility(View.GONE);
        FrameLayout.LayoutParams corner = new FrameLayout.LayoutParams(-2, -2, Gravity.TOP | Gravity.END);
        corner.setMarginEnd(2*pad);
        corner.topMargin = 2*pad;
        root.addView(fpsLabel, corner);
        status = new TextView(this);
        status.setText(R.string.connecting);
        status.setTextColor(Color.WHITE);
        status.setTextSize(20);
        root.addView(status, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
        root.postDelayed(() -> {
            if (!stopping && status.getVisibility() == View.VISIBLE) {
                Toast.makeText(this, R.string.timeout, Toast.LENGTH_SHORT).show();
                disconnect();
                finish();
            }
        }, 12000);
        stop = new Button(this);
        stop.setText(R.string.stop);
        stop.setOnClickListener(v -> finish());
        FrameLayout.LayoutParams placement = new FrameLayout.LayoutParams(
                -2, -2, Gravity.CENTER_HORIZONTAL | Gravity.BOTTOM);
        placement.bottomMargin = (int) (24 * getResources().getDisplayMetrics().density);
        root.addView(stop, placement);
        root.setOnClickListener(v -> showControls());
        if (getIntent().getBooleanExtra("adaptive", false)) {
            gestures = new Gestures(this::sendControl,
                    ViewConfiguration.get(this).getScaledTouchSlop(),
                    ViewConfiguration.getLongPressTimeout(),
                    32 * getResources().getDisplayMetrics().density);
            toggle = new Button(this);
            toggle.setEnabled(getIntent().getBooleanExtra("gestures", false));
            toggle.setText(R.string.enable);
            toggle.setOnClickListener(v -> {
                gestures.cancel();
                touch = !touch;
                if (touch) Toast.makeText(this, R.string.hint, Toast.LENGTH_SHORT).show();
                toggle.setText(touch ? R.string.disable : R.string.enable);
                showControls();
            });
            root.addView(toggle, new FrameLayout.LayoutParams(-2, -2, Gravity.TOP | Gravity.CENTER_HORIZONTAL));
            root.addOnLayoutChangeListener((v,l,t,r,b,ol,ot,or,ob) -> {
                int size = ((r-l)<<16) | (b-t);
                int old = viewport;
                viewport = size;
                if (old != 0 && ((old>>>16) > (old&65535)) != (r-l > b-t)) sendControl(-2);
            });
        }
        setContentView(root);
        showControls();
    }

    private boolean onVideoTouch(View v, MotionEvent e) {
        int action = e.getActionMasked();
        if (e.getPointerCount() >= 3) {
            gestures.cancel();
            showControls();
            return true;
        }
        float x = e.getX(), y = e.getY();
        boolean two = e.getPointerCount() == 2;
        if (two) y = (y + e.getY(1)) / 2;
        switch (action) {
            case MotionEvent.ACTION_DOWN:
                gestures.begin(x, y, v.getWidth(), v.getHeight());
                break;
            case MotionEvent.ACTION_POINTER_DOWN:
                gestures.twoFingers(y);
                break;
            case MotionEvent.ACTION_MOVE:
                gestures.move(x, y, two);
                break;
            case MotionEvent.ACTION_UP:
                gestures.end(x, y, e.getEventTime()-e.getDownTime());
                break;
            case MotionEvent.ACTION_CANCEL:
                gestures.cancel();
                break;
        }
        return true;
    }

    @Override protected void onDestroy() {
        fpsLabel.removeCallbacks(refreshFps);
        controls.shutdownNow();
        super.onDestroy();
    }

    private void showControls() {
        if (toggle != null) toggle.setVisibility(View.VISIBLE);
        stop.removeCallbacks(hide);
        stop.setVisibility(View.VISIBLE);
        stop.postDelayed(hide, 3000);
    }

    @Override public void onWindowFocusChanged(boolean focused) {
        super.onWindowFocusChanged(focused);
        if (!focused && gestures != null) gestures.cancel();
        if (focused) root.setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                | View.SYSTEM_UI_FLAG_FULLSCREEN
                | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
    }

    @Override public void surfaceCreated(SurfaceHolder holder) {
        if (worker != null || stopping) return;
        worker = new Thread(() -> {
            try {
                receive(holder.getSurface());
            } catch (IOException | RuntimeException error) {
                if (!stopping) {
                    android.util.Log.w("TabBridgeViewer", "USB stream ended", error);
                    runOnUiThread(() -> Toast.makeText(this, R.string.ended,
                            Toast.LENGTH_SHORT).show());
                }
            } finally {
                disconnect();
                runOnUiThread(() -> { if (!isFinishing()) finish(); });
            }
        }, "USB receiver");
        worker.start();
    }

    @Override public void onConfigurationChanged(android.content.res.Configuration config) {
        super.onConfigurationChanged(config);
        if (control != null && (config.orientation == 2) != ((viewport>>>16) > (viewport&65535))) {
            android.util.Log.i("TabBridgeViewer", "Orientation changed");
            sendControl(-2);
        }
    }

    @Override public void surfaceChanged(SurfaceHolder h, int f, int w, int height) {}
    @Override public void surfaceDestroyed(SurfaceHolder holder) { disconnect(); }
    @Override protected void onStop() {
        disconnect();
        if (!isFinishing()) finish();
        super.onStop();
    }

    private void disconnect() {
        stopping = true;
        control = null;
        try { if (listener != null) listener.close(); } catch (IOException ignored) {}
        try { if (socket != null) socket.close(); } catch (IOException ignored) {}
    }

    private static byte[] packet(DataInputStream in, int limit) throws IOException {
        int size = in.readInt();
        if (size <= 0 || size > limit) throw new IOException("Invalid packet length");
        byte[] bytes = new byte[size];
        in.readFully(bytes);
        return bytes;
    }

    private void receive(Surface surface) throws IOException {
        String name = getIntent().getStringExtra("socket");
        String token = getIntent().getStringExtra("token");
        if (name == null || token == null) return;
        try (LocalServerSocket server = new LocalServerSocket(name)) {
            listener = server;
            if (stopping) return;
            socket = server.accept();
            listener = null;
        }
        int uid = socket.getPeerCredentials().getUid();
        if (stopping || (uid != 2000 && uid != 0)) return;
        socket.setSoTimeout(8000);
        DataOutputStream out = new DataOutputStream(socket.getOutputStream());
        out.write(token.getBytes(StandardCharsets.US_ASCII));
        DataInputStream in = new DataInputStream(new BufferedInputStream(socket.getInputStream()));
        boolean adaptive = getIntent().getBooleanExtra("adaptive", false);
        if (adaptive) android.os.SystemClock.sleep(650); // Let the sensor and immersive layout settle.
        int initial = viewport;
        if (adaptive) out.writeInt(initial);
        int width = in.readInt(), height = in.readInt(), fps = in.readInt();
        if (width < 1 || width > 4096 || height < 1 || height > 4096 || fps < 1 || fps > 60)
            throw new IOException("Invalid video format");
        runOnUiThread(() -> {
            double scale = Math.min((double) root.getWidth()/width, (double) root.getHeight()/height);
            video.setLayoutParams(new FrameLayout.LayoutParams((int) (width*scale),
                    (int) (height*scale), Gravity.CENTER));
        });
        if (Build.VERSION.SDK_INT >= 30) {
            surface.setFrameRate(fps, Surface.FRAME_RATE_COMPATIBILITY_FIXED_SOURCE);
        }
        runOnUiThread(() -> {
            WindowManager.LayoutParams attrs = getWindow().getAttributes();
            attrs.preferredRefreshRate = fps;
            getWindow().setAttributes(attrs);
        });
        MediaFormat format = MediaFormat.createVideoFormat("video/avc", width, height);
        format.setByteBuffer("csd-0", ByteBuffer.wrap(packet(in, 65536)));
        format.setByteBuffer("csd-1", ByteBuffer.wrap(packet(in, 65536)));
        format.setInteger(MediaFormat.KEY_FRAME_RATE, fps);
        MediaCodec codec = MediaCodec.createDecoderByType("video/avc");
        try {
            if (Build.VERSION.SDK_INT >= 30 && codec.getCodecInfo()
                    .getCapabilitiesForType("video/avc")
                    .isFeatureSupported(MediaCodecInfo.CodecCapabilities.FEATURE_LowLatency)) {
                format.setInteger(MediaFormat.KEY_LOW_LATENCY, 1);
            }
            if (Build.VERSION.SDK_INT >= 31) format.setInteger(MediaFormat.KEY_ALLOW_FRAME_DROP, 0);
            codec.configure(format, surface, null, 0);
            codec.setOnFrameRenderedListener((decoder, pts, time) -> {
                if (status.getVisibility() == View.VISIBLE) {
                    status.setVisibility(View.GONE);
                    sampleStart = android.os.SystemClock.elapsedRealtime();
                    fpsLabel.postDelayed(refreshFps, 1000);
                    fpsLabel.setVisibility(View.VISIBLE);
                    android.util.Log.i("TabBridgeViewer", "First frame rendered");
                }
                rendered++;
            }, new android.os.Handler(getMainLooper()));
            codec.start();
            out.writeUTF(codec.getName());
            if (adaptive) {
                control = out;
                if (((initial>>>16) > (initial&65535)) != ((viewport>>>16) > (viewport&65535))) sendControl(-2);
            }
            decode(codec, in, out, fps);
        } finally {
            codec.release();
        }
    }

    private void decode(MediaCodec codec, DataInputStream in, DataOutputStream out, int fps)
            throws IOException {
        Thread drain = new Thread(() -> {
            long present = 0;
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            try {
                while (!stopping) {
                    int index = codec.dequeueOutputBuffer(info, 10000);
                    if (index < 0) continue;
                    // Smooth bursts without accumulating a playback backlog.
                    long now = System.nanoTime();
                    long interval = 1000000000L / fps;
                    present += interval;
                    if (present < now || present > now + 3 * interval) present = now + interval;
                    codec.releaseOutputBuffer(index, present);
                    // Acknowledge submission to the Surface, not physical scan-out.
                    synchronized (out) { out.writeInt((int) ((info.presentationTimeUs * fps + 500000) / 1000000)); }
                }
            } catch (IOException | RuntimeException failure) {
                disconnect();
            }
        }, "AVC output");
        drain.start();
        try {
            for (long frame = 0; !stopping; frame++) {
                byte[] bytes = packet(in, 4 * 1024 * 1024);
                int index = codec.dequeueInputBuffer(2000000);
                if (index < 0) throw new IOException("Decoder stalled");
                codec.getInputBuffer(index).put(bytes);
                codec.queueInputBuffer(index, 0, bytes.length, frame * 1000000 / fps, 0);
            }
        } finally {
            disconnect();
            try { drain.join(); } catch (InterruptedException e) { Thread.currentThread().interrupt(); }
        }
    }
}
