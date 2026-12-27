package com.tabbridge.usbviewer;

public final class VideoLayoutCheck {
    private static void check(VideoLayout layout, int width, int height) {
        if (layout.width != width || layout.height != height) throw new AssertionError();
    }

    public static void main(String[] args) {
        check(new VideoLayout(284, 951, 720, 1600), 284, 631);
        check(new VideoLayout(951, 284, 1600, 720), 631, 284);
        check(new VideoLayout(480, 951, 720, 1600), 428, 951);
        check(new VideoLayout(1012, 944, 1440, 1080), 1012, 759);
        check(new VideoLayout(1012, 1421, 1080, 1440), 1012, 1349);
        check(new VideoLayout(2263, 1012, 2400, 1080), 2249, 1012);
        for (int w = 1; w <= 2400; w++) {
            VideoLayout fit = new VideoLayout(w, 951, 720, 1600);
            if (fit.width > w || fit.height > 951 ||
                Math.abs(fit.width * 1600 - fit.height * 720) > 800)
                throw new AssertionError("Pane width " + w);
        }
    }
}
