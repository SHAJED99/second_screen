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
    private FrameLayout root;
    private SurfaceView video;
    private Button stop;
    private Thread worker;
    private volatile boolean stopping;
    private final Runnable hide = () -> stop.setVisibility(View.GONE);

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        video = new SurfaceView(this);
        video.getHolder().addCallback(this);
        root.addView(video);
        status = new TextView(this);
        status.setText("TabBridge · Connecting over USB…");
        status.setTextColor(Color.WHITE);
        status.setTextSize(20);
        root.addView(status, new FrameLayout.LayoutParams(-2, -2, Gravity.CENTER));
        root.postDelayed(() -> {
            if (!stopping && status.getVisibility() == View.VISIBLE) {
                Toast.makeText(this, "No video received. Check USB.", Toast.LENGTH_SHORT).show();
                disconnect();
                finish();
            }
        }, 12000);
        stop = new Button(this);
        stop.setText("Stop USB mirror");
        stop.setOnClickListener(v -> finish());
        FrameLayout.LayoutParams placement = new FrameLayout.LayoutParams(
                -2, -2, Gravity.CENTER_HORIZONTAL | Gravity.BOTTOM);
        placement.bottomMargin = (int) (24 * getResources().getDisplayMetrics().density);
        root.addView(stop, placement);
        root.setOnClickListener(v -> showControls());
        setContentView(root);
        showControls();
    }

    private void showControls() {
        stop.removeCallbacks(hide);
        stop.setVisibility(View.VISIBLE);
        stop.postDelayed(hide, 3000);
    }

    @Override public void onWindowFocusChanged(boolean focused) {
        super.onWindowFocusChanged(focused);
        if (focused) root.setSystemUiVisibility(View.SYSTEM_UI_FLAG_FULLSCREEN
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
                    runOnUiThread(() -> Toast.makeText(this, "USB mirror ended",
                            Toast.LENGTH_SHORT).show());
                }
            } finally {
                disconnect();
                runOnUiThread(() -> { if (!isFinishing()) finish(); });
            }
        }, "USB receiver");
        worker.start();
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
        int width = in.readInt(), height = in.readInt(), fps = in.readInt();
        if (width < 1 || width > 4096 || height < 1 || height > 4096 || fps < 1 || fps > 60)
            throw new IOException("Invalid video format");
        runOnUiThread(() -> {
            double scale = Math.min((double) root.getWidth()/width, (double) root.getHeight()/height);
            video.setLayoutParams(new FrameLayout.LayoutParams((int) (width*scale),
                    (int) (height*scale), Gravity.CENTER));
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
            codec.configure(format, surface, null, 0);
            codec.setOnFrameRenderedListener((decoder, pts, time) -> {
                if (status.getVisibility() == View.VISIBLE) {
                    status.setVisibility(View.GONE);
                    android.util.Log.i("TabBridgeViewer", "First frame rendered");
                }
            }, new android.os.Handler(getMainLooper()));
            codec.start();
            out.writeUTF(codec.getName());
            decode(codec, in, out, fps);
        } finally {
            codec.release();
        }
    }

    private void decode(MediaCodec codec, DataInputStream in, DataOutputStream out, int fps)
            throws IOException {
        Thread drain = new Thread(() -> {
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            try {
                while (!stopping) {
                    int index = codec.dequeueOutputBuffer(info, 10000);
                    if (index < 0) continue;
                    codec.releaseOutputBuffer(index, true);
                    // Acknowledge submission to the Surface, not physical scan-out.
                    out.writeInt((int) ((info.presentationTimeUs * fps + 500000) / 1000000));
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
