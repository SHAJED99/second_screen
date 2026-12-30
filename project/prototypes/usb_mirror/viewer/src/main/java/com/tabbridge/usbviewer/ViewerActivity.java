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
import android.graphics.SurfaceTexture;
import android.view.TextureView;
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
public final class ViewerActivity extends Activity implements TextureView.SurfaceTextureListener {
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
    private TextureView video;
    private boolean safeArea;
    private int videoWidth, videoHeight;

    private void fitVideo() {
        if (root.getWidth() == 0 || root.getHeight() == 0) return;
        int l=0, t=0, r=0, b=0;
        android.view.WindowInsets insets = root.getRootWindowInsets();
        if (safeArea && insets != null && Build.VERSION.SDK_INT >= 28) {
            android.view.DisplayCutout cutout = insets.getDisplayCutout();
            if (cutout != null) {
                l = cutout.getSafeInsetLeft();
                t = cutout.getSafeInsetTop();
                r = cutout.getSafeInsetRight();
                b = cutout.getSafeInsetBottom();
            }
        }
        if (safeArea) {
            float density = getResources().getDisplayMetrics().density;
            if (insets != null && Build.VERSION.SDK_INT >= 31) {
                int[] edges = {l, t, r, b};
                for (int i = 0; i < 4; i++) {
                    android.view.RoundedCorner corner = insets.getRoundedCorner(i);
                    if (corner == null) continue;
                    int radius = corner.getRadius();
                    android.graphics.Point center = corner.getCenter();
                    boolean left = i == android.view.RoundedCorner.POSITION_TOP_LEFT
                            || i == android.view.RoundedCorner.POSITION_BOTTOM_LEFT;
                    boolean top = i == android.view.RoundedCorner.POSITION_TOP_LEFT
                            || i == android.view.RoundedCorner.POSITION_TOP_RIGHT;
                    // The diagonal of the inset square must fit inside the corner arc.
                    int reach = (int) Math.floor(Math.max(0, radius - 2 * density) / Math.sqrt(2));
                    int horizontal = left ? 0 : 2;
                    int vertical = top ? 1 : 3;
                    edges[horizontal] = Math.max(edges[horizontal],
                            (left ? center.x : root.getWidth() - center.x) - reach);
                    edges[vertical] = Math.max(edges[vertical],
                            (top ? center.y : root.getHeight() - center.y) - reach);
                }
                l = edges[0]; t = edges[1]; r = edges[2]; b = edges[3];
            } else {
                // Older Android releases have no API for rounded corner geometry.
                int margin = Math.round(14 * density);
                l = Math.max(l, margin); t = Math.max(t, margin);
                r = Math.max(r, margin); b = Math.max(b, margin);
            }
        }
        if (isInMultiWindowMode() && insets != null) {
            // System bars can remain visible over either split pane.
            l = Math.max(l, insets.getSystemWindowInsetLeft());
            t = Math.max(t, insets.getSystemWindowInsetTop());
            r = Math.max(r, insets.getSystemWindowInsetRight());
            b = Math.max(b, insets.getSystemWindowInsetBottom());
        }
        root.setPadding(l,t,r,b);
        int width = root.getWidth()-l-r, height = root.getHeight()-t-b;
        if (width <= 0 || height <= 0) return;
        int size = (width << 16) | height;
        if (viewport != size) {
            viewport = size;
            scheduleResize();
        }

    }
    private Button stop;
    private Thread worker;
    private volatile DataOutputStream control, replies;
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
        video = new TextureView(this) {
            @Override protected void onMeasure(int widthSpec, int heightSpec) {
                // FrameLayout supplies the current pane bounds minus padding.
                int w = MeasureSpec.getSize(widthSpec), h = MeasureSpec.getSize(heightSpec);
                if (videoWidth > 0 && videoHeight > 0 && w > 0 && h > 0) {
                    VideoLayout fit = new VideoLayout(w, h, videoWidth, videoHeight);
                    w = fit.width;
                    h = fit.height;
                }
                super.onMeasure(MeasureSpec.makeMeasureSpec(w, MeasureSpec.EXACTLY),
                                MeasureSpec.makeMeasureSpec(h, MeasureSpec.EXACTLY));
            }

            @Override protected void onSizeChanged(int w, int h, int oldW, int oldH) {
                super.onSizeChanged(w, h, oldW, oldH);
                if (gestures != null) gestures.cancel();
                android.util.Log.i("TabBridgeViewer", "Video bounds " + w + "x" + h);
            }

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
        video.setSurfaceTextureListener(this);
        root.addView(video, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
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
        }, 30000); // Attaching a monitor and finding an encoder can be slow.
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
        }
        root.setOnApplyWindowInsetsListener((v, insets) -> {
            root.post(this::fitVideo);
            return insets;
        });
        root.addOnLayoutChangeListener((v,l,t,r,b,ol,ot,or,ob) -> fitVideo());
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
        root.removeCallbacks(stoppedTimeout);
        disconnect();
        fpsLabel.removeCallbacks(refreshFps);
        root.removeCallbacks(resize);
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

    @Override public void onSurfaceTextureAvailable(SurfaceTexture texture, int width, int height) {
        if (worker != null || stopping) return;
        Surface surface = new Surface(texture);
        worker = new Thread(() -> {
            try {
                receive(surface);
            } catch (java.io.EOFException ended) {
                // The Windows sender closed the session.
            } catch (IOException | RuntimeException error) {
                if (!stopping) {
                    // Tell Windows this was a playback failure, not the user closing the app.
                    if (error instanceof RuntimeException || "Decoder stalled".equals(error.getMessage()))
                        reportFailure();
                    android.util.Log.w("TabBridgeViewer", "USB stream ended", error);
                    runOnUiThread(() -> Toast.makeText(this, R.string.ended,
                            Toast.LENGTH_SHORT).show());
                }
            } finally {
                surface.release();
                disconnect();
                runOnUiThread(() -> { if (!isFinishing()) finish(); });
            }
        }, "USB receiver");
        worker.start();
    }

    private volatile int reportedViewport;
    private final Runnable resize = () -> {
        int size = viewport;
        DataOutputStream out = control;
        if (out == null || stopping || size == reportedViewport) return;
        reportedViewport = size;
        if (!getIntent().getBooleanExtra("resize", false)) {
            sendControl(-2);
            return;
        }
        if (gestures != null) gestures.cancel();
        controls.execute(() -> {
            try {
                synchronized (out) {
                    out.writeInt(-3);
                    out.writeInt(size);
                }
            } catch (IOException failure) { disconnect(); }
        });
    };

    private boolean started;

    private void scheduleResize() {
        root.removeCallbacks(resize);
        if (started && control != null && !stopping) root.postDelayed(resize, 220);
    }

    @Override public void onMultiWindowModeChanged(boolean split) {
        super.onMultiWindowModeChanged(split);
        root.post(() -> {
            fitVideo();
            if (split) showControls();
        });
    }

    @Override public void onConfigurationChanged(android.content.res.Configuration config) {
        super.onConfigurationChanged(config);
        root.post(this::fitVideo);
    }

    // TextureView retains the decoder output across temporary window visibility changes.
    @Override public void onSurfaceTextureSizeChanged(SurfaceTexture texture, int w, int h) {}
    @Override public void onSurfaceTextureUpdated(SurfaceTexture texture) {}
    @Override public boolean onSurfaceTextureDestroyed(SurfaceTexture texture) {
        disconnect();
        return true;
    }

    private final Runnable stoppedTimeout = () -> {
        disconnect();
        if (!isFinishing()) finish();
    };

    @Override protected void onStart() {
        super.onStart();
        started = true;
        root.removeCallbacks(stoppedTimeout);
        scheduleResize();
    }

    @Override protected void onStop() {
        started = false;
        root.removeCallbacks(resize);
        // MIUI stops and restarts the same activity when entering multi-window.
        if (isFinishing()) disconnect();
        else root.postDelayed(stoppedTimeout, 1000);
        super.onStop();
    }

    private void reportFailure() {
        DataOutputStream out = replies;
        if (out == null || stopping) return;
        try { synchronized (out) { out.writeInt(-4); } } catch (IOException ignored) {}
    }

    private void disconnect() {
        stopping = true;
        control = null;
        try { if (listener != null) listener.close(); } catch (IOException ignored) {}
        try { if (socket != null) socket.close(); } catch (IOException ignored) {}
    }

    private static byte[] packet(DataInputStream in, int limit) throws IOException {
        int size = in.readInt();
        if (size == 0 && limit == 4 * 1024 * 1024) return new byte[0];
        if (size <= 0 || size > limit) throw new IOException("Invalid packet length");
        byte[] bytes = new byte[size];
        in.readFully(bytes);
        return bytes;
    }

    // Only advertise wider frames to senders that explicitly requested the capability bits.
    private int initialMeasurement(int size) {
        int fps = getIntent().getIntExtra("wideFps", 0);
        if (fps != 30 && fps != 60) return size;
        try {
            MediaFormat probe = MediaFormat.createVideoFormat("video/avc", 1280, 720);
            android.media.MediaCodecList codecs = new android.media.MediaCodecList(
                    android.media.MediaCodecList.REGULAR_CODECS);
            String decoder = codecs.findDecoderForFormat(probe);
            for (MediaCodecInfo info : codecs.getCodecInfos()) {
                if (!info.getName().equals(decoder)) continue;
                MediaCodecInfo.VideoCapabilities caps =
                        info.getCapabilitiesForType("video/avc").getVideoCapabilities();
                if (caps.areSizeAndRateSupported(2400, 1080, fps)) size |= 0x80000000;
                if (caps.areSizeAndRateSupported(1080, 2400, fps)) size |= 0x00008000;
                break;
            }
        } catch (RuntimeException unavailable) {
            android.util.Log.i("TabBridgeViewer", "Using standard AVC dimensions");
        }
        return size;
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
        // Windows may still be attaching the virtual monitor and starting FFmpeg.
        socket.setSoTimeout(30000);
        DataOutputStream out = new DataOutputStream(socket.getOutputStream());
        out.write(token.getBytes(StandardCharsets.US_ASCII));
        DataInputStream in = new DataInputStream(new BufferedInputStream(socket.getInputStream()));
        boolean adaptive = getIntent().getBooleanExtra("adaptive", false);
        if (adaptive) android.os.SystemClock.sleep(650); // Let the sensor and immersive layout settle.
        int initial = viewport;
        reportedViewport = initial;
        if (adaptive) out.writeInt(initialMeasurement(initial));
        long frame = 0;
        while (!stopping) {
            frame = receiveFormat(surface, in, out, adaptive, frame);
        }
    }

    private long receiveFormat(Surface surface, DataInputStream in, DataOutputStream out,
                               boolean adaptive, long frame) throws IOException {
        int width = in.readInt(), height = in.readInt(), fps = in.readInt();
        if (width < 1 || width > 4096 || height < 1 || height > 4096 || fps < 1 || fps > 60)
            throw new IOException("Invalid video format");
        runOnUiThread(() -> {
            videoWidth = width;
            videoHeight = height;
            video.requestLayout();
            fitVideo();
        });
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
            if (Build.VERSION.SDK_INT >= 31) format.setInteger(MediaFormat.KEY_ALLOW_FRAME_DROP, 1);
            try {
                codec.configure(format, surface, null, 0);
                codec.start();
            } catch (IllegalArgumentException | IllegalStateException setupError) {
                if (Build.VERSION.SDK_INT < 30 || !format.containsKey(MediaFormat.KEY_LOW_LATENCY))
                    throw setupError;
                android.util.Log.w("TabBridgeViewer", "Retrying AVC without low latency", setupError);
                codec.reset();
                format.removeKey(MediaFormat.KEY_LOW_LATENCY);
                codec.configure(format, surface, null, 0);
                codec.start();
            }
            socket.setSoTimeout(15000);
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
            if (frame == 0) out.writeUTF(codec.getName());
            else android.util.Log.i("TabBridgeViewer", "New desktop size " + width + "x" + height);
            replies = out;
            if (adaptive) {
                control = out;
                root.post(this::scheduleResize);
            }
            return decode(codec, in, out, fps, frame);
        } finally {
            codec.release();
        }
    }

    private long decode(MediaCodec codec, DataInputStream in, DataOutputStream out, int fps, long frame)
            throws IOException {
        java.util.concurrent.atomic.AtomicBoolean draining = new java.util.concurrent.atomic.AtomicBoolean(true);
        Thread drain = new Thread(() -> {
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            try {
                while (!stopping && draining.get()) {
                    int index = codec.dequeueOutputBuffer(info, 10000);
                    if (index < 0) continue;
                    // Submit immediately. A future presentation timestamp adds input lag.
                    codec.releaseOutputBuffer(index, true);
                    // Acknowledge submission to the Surface, not physical scan-out.
                    synchronized (out) { out.writeInt((int) ((info.presentationTimeUs * fps + 500000) / 1000000)); }
                }
            } catch (IOException | RuntimeException failure) {
                if (failure instanceof RuntimeException && draining.get()) reportFailure();
                disconnect();
            }
        }, "AVC output");
        drain.start();
        try {
            while (!stopping) {
                byte[] bytes = packet(in, 4 * 1024 * 1024);
                if (bytes.length == 0) break;
                if (bytes.length == 1 && (bytes[0] == 0 || bytes[0] == 1)) {
                    runOnUiThread(() -> {
                        safeArea = bytes[0] == 1;
                        fitVideo();
                    });
                    continue;
                }
                int index = codec.dequeueInputBuffer(2000000);
                if (index < 0) throw new IOException("Decoder stalled");
                codec.getInputBuffer(index).put(bytes);
                codec.queueInputBuffer(index, 0, bytes.length, frame * 1000000 / fps, 0);
                frame++;
            }
            return frame;
        } finally {
            draining.set(false);
            try { drain.join(); } catch (InterruptedException e) { Thread.currentThread().interrupt(); }
        }
    }
}
