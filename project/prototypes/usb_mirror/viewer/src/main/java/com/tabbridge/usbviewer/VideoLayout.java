package com.tabbridge.usbviewer;

/** Size the surface inside the already inset window, without cropping the desktop. */
final class VideoLayout {
    final int width, height;

    VideoLayout(int availableWidth, int availableHeight, int sourceWidth, int sourceHeight) {
        double scale = Math.min((double) availableWidth / sourceWidth,
                                (double) availableHeight / sourceHeight);
        width = Math.max(1, (int) Math.round(sourceWidth * scale));
        height = Math.max(1, (int) Math.round(sourceHeight * scale));
    }
}
