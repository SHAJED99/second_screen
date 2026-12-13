package com.tabbridge.usbviewer;

import java.util.function.IntConsumer;

/** One gesture per pointer sequence. Coordinates are relative to the video. */
final class Gestures {
    private static final int TAP=0xc0, RIGHT=0xc1, DOWN=0xc2, MOVE=0xc3, UP=0xc4,
            WHEEL_UP=0xc5, WHEEL_DOWN=0xc6;
    private final IntConsumer output;
    private final int slop, holdMs;
    private final float step;
    private boolean active, dragging, scrolling;
    private float startX, startY, lastX, lastY, wheelY;
    private int width, height;

    Gestures(IntConsumer output, int slop, int holdMs, float step) {
        this.output = output;
        this.slop = slop;
        this.holdMs = holdMs;
        this.step = step;
    }

    private void emit(int op, float x, float y) {
        int a = Math.max(0, Math.min(4095, (int)(x*4096/width)));
        int b = Math.max(0, Math.min(4095, (int)(y*4096/height)));
        output.accept((op << 24) | (a << 12) | b);
    }

    void begin(float x, float y, int w, int h) {
        cancel();
        if (w <= 0 || h <= 0) return;
        active = true;
        startX = lastX = x;
        startY = lastY = y;
        width = w;
        height = h;
    }

    void twoFingers(float y) {
        if (!active) return;
        if (dragging) emit(UP, lastX, lastY);
        dragging = false;
        scrolling = true;
        wheelY = y;
    }

    void move(float x, float y, boolean two) {
        if (!active) return;
        if (scrolling) {
            if (!two) return;
            while (Math.abs(y-wheelY) >= step) {
                boolean down = y > wheelY;
                emit(down ? WHEEL_UP : WHEEL_DOWN, startX, startY);
                wheelY += down ? step : -step;
            }
            return;
        }
        if (!dragging && Math.hypot(x-startX, y-startY) > slop) {
            emit(DOWN, startX, startY);
            dragging = true;
        }
        if (dragging) emit(MOVE, x, y);
        lastX = x;
        lastY = y;
    }

    void end(float x, float y, long duration) {
        if (active && !scrolling) {
            if (dragging) emit(UP, x, y);
            else if (Math.hypot(x-startX, y-startY) <= slop)
                emit(duration >= holdMs ? RIGHT : TAP, startX, startY);
        }
        active = dragging = scrolling = false;
    }

    void cancel() {
        if (dragging) emit(UP, lastX, lastY);
        active = dragging = scrolling = false;
    }
}
