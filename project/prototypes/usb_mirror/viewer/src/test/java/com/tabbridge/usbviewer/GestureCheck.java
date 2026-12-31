package com.tabbridge.usbviewer;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

public final class GestureCheck {
    private static final List<Integer> events = new ArrayList<>();
    private static final Gestures g = new Gestures(events::add, 10, 500, 50);
    private static void start() { g.begin(500, 250, 1000, 500); }
    private static void expect(Integer... words) {
        if (!events.equals(Arrays.asList(words))) throw new AssertionError(events.toString());
        events.clear();
    }
    public static void main(String[] args) {
        start(); g.end(501, 251, 40);
        start(); g.end(500, 250, 80);
        expect(0xc0800800, 0xc0800800);
        start(); g.end(500, 250, 500);
        expect(0xc1800800);
        start(); g.move(250, 125, false); g.end(-2, 600, 200);
        expect(0xc2800800, 0xc3400400, 0xc4000fff);
        start(); g.move(250, 125, false); g.cancel(); g.cancel();
        expect(0xc2800800, 0xc3400400, 0xc4400400);
        start(); g.twoFingers(200); g.move(500, 310, true);
        g.move(500, 245, true); g.end(500, 250, 200);
        expect(0xc5800800, 0xc5800800, 0xc6800800);
        start(); g.twoFingers(200); g.cancel(); g.end(500,250,60);
        expect();
        System.out.println("Gesture checks passed");
    }
}
