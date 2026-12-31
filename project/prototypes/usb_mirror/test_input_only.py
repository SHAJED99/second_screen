import threading
import unittest
from unittest.mock import Mock, patch

import input_only
from input_only import Control

DESKTOP = (0, 0, 1920, 1080)
CTRL, ALT, SPACE, A = (0x1d, False), (0x38, False), (0x39, False), (0x1e, False)


class ControlTests(unittest.TestCase):
    def setUp(self):
        self.sent = []
        self.states = []
        self.control = Control(self.sent.append, notify=self.states.append)

    def cross(self):
        self.assertTrue(self.control.move((1960, 500), (1919, 500), DESKTOP))
        self.assertTrue(self.control.phone)
        self.control.x = 0
        self.sent.clear()

    def shift(self, dx, dy=0):
        return self.control.move((1919 + dx, 500 + dy), (1919, 500), DESKTOP)

    def test_crossing_needs_a_small_push(self):
        self.assertFalse(self.control.move((1919, 500), (1900, 500), DESKTOP))
        self.assertFalse(self.control.move((1925, 500), (1919, 500), DESKTOP))
        self.assertFalse(self.control.move((1900, 500), (1919, 500), DESKTOP))
        self.assertEqual(self.control.push, 0)
        self.cross()
        self.assertEqual(self.states, [True])

    def test_slow_push_survives_pauses_and_vertical_steps(self):
        for step in range(9):
            self.assertFalse(self.control.move((1920, 500), (1919, 500), DESKTOP))
            self.assertFalse(self.control.move((1919, 500 + step), (1919, 500), DESKTOP))
        self.assertTrue(self.control.move((1920, 500), (1919, 500), DESKTOP))

    def test_corners_need_a_firmer_push(self):
        self.assertFalse(self.control.move((2000, 10), (1919, 10), DESKTOP))
        self.assertFalse(self.control.move((2000, 1070), (1919, 1070), DESKTOP))
        self.assertTrue(self.control.move((2000, 10), (1919, 10), DESKTOP))

    def test_pointer_arrives_inside_the_edge_at_the_same_height(self):
        self.control.move((1960, 270), (1919, 270), DESKTOP)
        self.assertEqual(self.sent, [("place", 60.0, .25 * 2399)])
        self.shift(-50)
        self.assertTrue(self.control.phone)

    def test_left_side_with_a_monitor_at_negative_coordinates(self):
        control = Control(self.sent.append, side="left")
        desktop = (-1280, 0, 1920, 1080)
        self.assertFalse(control.move((-50, 500), (0, 500), desktop))
        self.assertTrue(control.move((-1320, 500), (-1280, 500), desktop))
        self.assertEqual(self.sent[0][1], -60)
        control.move((-1320, 500), (-1280, 500), desktop)
        self.assertEqual(control.x, 100)
        control.move((-1160, 500), (-1280, 500), desktop)
        control.move((-1270, 500), (-1280, 500), desktop)
        self.assertFalse(control.phone)

    def test_drag_on_windows_does_not_cross(self):
        self.assertFalse(self.control.button(0, True))
        self.assertFalse(self.control.move((2000, 500), (1919, 500), DESKTOP))
        self.assertFalse(self.control.button(0, False))
        self.cross()

    def test_return_needs_a_push_past_the_edge(self):
        self.cross()
        self.shift(100)
        self.shift(-100)
        self.shift(-24)
        self.shift(0, 3)
        self.assertTrue(self.control.phone)
        self.shift(-1)
        self.assertFalse(self.control.phone)
        self.assertEqual(self.sent[-1], ("park", 1))
        self.assertEqual(self.states, [True, False])

    def test_return_height_follows_the_phone_pointer(self):
        self.cross()
        self.control.y = 0
        self.shift(100, 5000)
        self.shift(-125)
        self.assertEqual(self.control.back, (1918, 1079))
        self.cross()
        self.assertIsNone(self.control.back)
        self.control.leave()
        self.assertIsNone(self.control.back)

    def test_rotation_puts_the_pointer_back(self):
        self.control.resize((2400, 1080))
        self.assertEqual(self.sent, [("park", 1)])
        self.cross()
        self.control.x, self.control.y = 240, 540
        self.control.button(0, True)
        self.control.resize((1080, 2400))
        self.assertEqual(self.control.size, (2400, 1080))
        self.sent.clear()
        self.control.button(0, False)
        self.assertEqual(self.sent, [(0, 0, 0, 0, 0), ("park", 1), ("place", 108, 1200)])
        self.control.resize((1080, 2400))
        self.control.resize(None)
        self.assertEqual(len(self.sent), 3)

    def test_coming_back_from_an_edge_is_not_joined_with_the_push(self):
        self.cross()
        self.control.x = 1070
        for dx in (100, 100, -100):
            self.shift(dx)
        self.assertEqual(self.control.x, 979)
        self.assertEqual(self.sent, [(0, 100, 0, 0, 0), (0, 100, 0, 0, 0), ("split",),
                                     (0, -100, 0, 0, 0)])
        self.control.x, self.control.y = 1070, 5
        self.sent.clear()
        self.shift(100, -100)
        self.shift(-100, -100)
        self.assertEqual(self.sent[1], ("split",))

    def test_sliding_out_of_a_corner_does_not_cross(self):
        self.assertFalse(self.control.move((1999, 10), (1919, 10), DESKTOP))
        self.assertFalse(self.control.move((1919, 60), (1919, 10), DESKTOP))
        self.assertFalse(self.control.move((1920, 60), (1919, 60), DESKTOP))

    def test_speed_scales_movement(self):
        self.cross()
        self.control.speed = 2.5
        self.shift(10, 4)
        self.assertEqual(self.sent, [(0, 25.0, 10.0, 0, 0)])

    def test_drag_on_phone_does_not_return(self):
        self.cross()
        self.assertTrue(self.control.button(0, True))
        self.shift(-500)
        self.assertTrue(self.control.phone)
        self.control.button(0, False)
        # Pressing against the edge during the drag must not count afterwards.
        self.shift(-24)
        self.assertTrue(self.control.phone)
        self.shift(-1)
        self.assertFalse(self.control.phone)

    def test_shortcut_returns_without_stuck_keys(self):
        self.cross()
        for key in (CTRL, ALT, SPACE):
            self.assertTrue(self.control.key(*key, True))
        self.assertFalse(self.control.phone)
        self.assertEqual(self.sent[-2:], [b"\x02" + bytes(8), ("park", 1)])
        for key in (SPACE, ALT, CTRL):
            self.assertTrue(self.control.key(*key, False))
        self.assertFalse(self.control.key(*CTRL, True))

    def test_key_held_across_the_edge_is_released_on_its_own_side(self):
        self.assertFalse(self.control.key(*CTRL, True))
        self.cross()
        self.assertTrue(self.control.key(*CTRL, True))
        self.assertFalse(self.control.key(*CTRL, False))
        self.assertEqual(self.sent, [])
        self.assertTrue(self.control.key(*A, True))
        self.assertEqual(self.sent, [bytes([2, 0, 0, 4, 0, 0, 0, 0, 0])])

    def test_repeats_modifiers_and_unknown_keys(self):
        self.cross()
        self.control.key(0x2a, False, True)
        for _ in range(3):
            self.control.key(*A, True)
        self.assertEqual(self.sent[-1][:4], bytes([2, 2, 0, 4]))
        self.assertEqual(len(self.sent), 2)
        self.assertFalse(self.control.key(0x30, True, True))
        self.assertTrue(self.control.key(0x21d, False, True))

    def test_small_wheel_steps_accumulate(self):
        self.assertFalse(self.control.scroll(120))
        self.cross()
        for _ in range(4):
            self.assertTrue(self.control.scroll(-30))
        self.control.scroll(240, True)
        self.assertEqual(self.sent, [(0, 0, 0, -1, 0), (0, 0, 0, 0, 2)])


class WireTests(unittest.TestCase):
    def test_every_event_is_one_block(self):
        for data in (input_only.create_event(), input_only.report(b"\x02" + bytes(8))):
            self.assertEqual(len(data), input_only.BLOCK)

    def test_resume_only_needs_the_phone_online(self):
        with (patch("h264.stop_requested") as stop, patch("h264.online", side_effect=[False, False, True]),
              patch("h264.usb_adb") as other, patch("builtins.print") as shown):
            stop.is_set.return_value = False
            input_only.wait_for_phone()
            self.assertEqual(stop.wait.call_count, 2)
            other.assert_not_called()
            shown.assert_called_once()

    def test_a_connected_phone_is_never_reported_as_missing(self):
        with (patch("h264.stop_requested") as stop, patch("h264.online", return_value=True),
              patch("builtins.print") as shown):
            stop.is_set.return_value = False
            input_only.wait_for_phone()
            shown.assert_not_called()

    def test_key_table(self):
        for scan, extended, code in ((0x10, False, 0x14), (0x32, False, 0x10), (0x0b, False, 0x27),
                                     (0x4b, True, 0x50), (0x4b, False, 0x5c), (0x5b, True, 0xe3),
                                     (0x45, True, 0x53), (0x53, False, 0x63), (0x44, False, 0x43)):
            self.assertEqual(input_only.usage(scan, extended), code)

    def test_queued_moves_join_but_clicks_keep_their_order(self):
        link = input_only.Link.__new__(input_only.Link)
        link.queue, link.ready = input_only.deque(), input_only.threading.Condition()
        for item in ((0, 1, 2, 0, 0), (0, 3, 4, 0, 0), (1, 0, 0, 0, 0), (1, 5, 0, 0, 0),
                     (1, -7, 0, 0, 0), (0, 0, 0, 0, 0), ("park", 1), ("place", 60.0, 1.0),
                     (0, 5, 0, 0, 0), (0, 0, 0, 1, 0), (0, 5, 0, 0, 0)):
            link.send(item)
        self.assertEqual(list(link.queue), [
            (0, 4, 6, 0, 0), (1, 0, 0, 0, 0), (1, -2, 0, 0, 0), (0, 0, 0, 0, 0),
            ("park", 1), ("place", 60.0, 1.0), (0, 5, 0, 0, 0), (0, 0, 0, 1, 0), (0, 5, 0, 0, 0)])


class CurveTests(unittest.TestCase):
    def test_gain_at_known_speeds(self):
        ratio = input_only.classic()
        self.assertEqual([ratio(v) for v in (100, 500, 1750, 3000, 9000)], [1, 1, 2, 3, 3])
        ratio = input_only.ballistic()
        self.assertAlmostEqual(ratio(0), .64 * 3.19)
        self.assertAlmostEqual(ratio(1e9), .64 * 15.04, 3)
        self.assertAlmostEqual(ratio(32.003 * 800 / 25.4), .64 * (4.79 - 51.254 / 32.003), 3)

    def test_steady_speed_is_measured_exactly(self):
        curve = input_only.Curve(input_only.classic())
        for step in range(30):
            moved = curve.send(step * input_only.TICK, 7, 0)
        self.assertAlmostEqual(moved[0], 14)

    def test_pointer_follows_the_hand_without_acceleration(self):
        for ratio in (input_only.classic(), input_only.ballistic(), input_only.ballistic(-7)):
            for step in (2, 9, 40):
                curve, owed, total = input_only.Curve(ratio), 0.0, 0.0
                for tick in range(60):
                    owed += step
                    counts = curve.counts(tick * input_only.TICK, owed, 0)
                    moved = curve.send(tick * input_only.TICK, *counts)[0]
                    owed, total = owed - moved, total + moved
                    self.assertLess(abs(owed), 10)
                self.assertAlmostEqual(total, step * 60, delta=10)

    def test_turning_upside_down_is_a_rotation(self):
        sizes = []
        for turn in ("90", "270"):
            with patch("h264.adb", return_value=f"cur=2400x1080\nmCurrentRotation=ROTATION_{turn}"):
                sizes.append(input_only.screen_size())
        sent = []
        control = Control(sent.append, size=sizes[0])
        control.resize(sizes[0])
        self.assertEqual(sent, [])
        control.resize(sizes[1])
        self.assertEqual(sent, [("park", 1)])

    def test_settings_choose_the_curve(self):
        line = ("PointerVelocityControlParameters: scale=2.000, lowThreshold=500.000, "
                "highThreshold=3000.000, acceleration=3.000")
        for text, slow, fast in ((f"33\n0\nnull\n{line}", 2, 6), ("34\nnull\nnull", 1, 3),
                                 (f"35\n0\nnull\n{line}", .64 * 3.19, .64 * 15.04),
                                 ("36\n-7\n1", .064 * 3.19, .064 * 15.04), ("36\n7\n0", 3.5, 3.5)):
            with patch("h264.adb", return_value=text) as adb:
                ratio = input_only.pointer_curve()
                # Without this, adb reports failure when the last grep finds nothing.
                self.assertTrue(adb.call_args.args[1].endswith("; true"))
                self.assertAlmostEqual(ratio(0), slow)
                self.assertAlmostEqual(ratio(1e9), fast, 3)


class WriterTests(unittest.TestCase):
    """Runs the real writer thread against a recorded pipe."""
    def run_link(self, *items, ratio=input_only.classic()):
        link = input_only.Link.__new__(input_only.Link)
        link.curve = input_only.Curve(ratio)
        link.queue, link.ready = input_only.deque(), threading.Condition()
        link.closed, link.stream = threading.Event(), Mock()
        writes = []
        link.stream.sendall.side_effect = lambda data: writes.append(
            (input_only.perf_counter(), data))
        thread = threading.Thread(target=link.write, daemon=True)
        thread.start()
        for item in items:
            if isinstance(item, float):
                threading.Event().wait(item)
            else:
                link.send(item)
        threading.Event().wait(.15)
        link.send(None)
        thread.join(2)
        self.assertFalse(thread.is_alive())
        self.assertFalse(link.closed.is_set())
        return writes

    @staticmethod
    def decode(data):
        return input_only.struct.unpack("<BBhhbb", data[6:14])

    def test_arrival_is_one_jump_and_movement_follows_at_once(self):
        writes = self.run_link(("park", 1), .06, ("place", 60.0, 600.0), (0, 10, 0, 0, 0))
        moves = [self.decode(data)[2:4] for _, data in writes]
        self.assertEqual(moves[:2], [(-input_only.SLAM, -input_only.SLAM), (60, 600)])
        self.assertLess(writes[2][0] - writes[1][0], .03)

    def test_arrival_waits_until_android_forgets_the_parking_jump(self):
        writes = self.run_link(("park", -1), ("place", -60.0, 600.0))
        self.assertGreaterEqual(writes[1][0] - writes[0][0], .04)
        self.assertEqual(self.decode(writes[1][1])[2:4], (-60, 600))

    def test_movement_is_delivered_in_full_before_a_click(self):
        writes = self.run_link((0, 3, 0, 0, 0), .02, (0, 4, 0, 0, 0), (1, 0, 0, 0, 0),
                               (0, 0, 0, 0, 0), bytes(9))
        reports = [self.decode(data) for _, data in writes if data[6] == 1]
        self.assertEqual([r[1] for r in reports][-2:], [1, 0])
        self.assertEqual(sum(r[2] for r in reports), 7)
        self.assertEqual(writes[-1][1][4:6], b"\x09\0")

    def test_a_remainder_smaller_than_one_count_does_not_spin(self):
        writes = self.run_link((0, 5.8, 0, 0, 0), ratio=lambda speed: 4.0)
        self.assertEqual([self.decode(data)[2] for _, data in writes], [1])

    def test_a_release_is_sent_while_a_remainder_is_owed(self):
        writes = self.run_link((1, 5.8, 0, 0, 0), (0, 0, 0, 0, 0), ratio=lambda speed: 4.0)
        self.assertEqual([self.decode(data)[1:3] for _, data in writes], [(1, 1), (0, 0)])

    def test_a_click_never_moves_the_pointer_or_waits_for_the_beat(self):
        writes = self.run_link((0, 7.4, 0, 0, 0), (0, 3, 0, 0, 0), (1, 0, 0, 0, 0),
                               (1, 0, 0, 1, 0), ratio=lambda speed: 1.0)
        clicks = [self.decode(data) for _, data in writes if self.decode(data)[1]]
        self.assertEqual([r[2:5] for r in clicks], [(0, 0, 0), (0, 0, 1)])
        self.assertLess(writes[-1][0] - writes[0][0], input_only.TICK)


if __name__ == "__main__":
    unittest.main()
