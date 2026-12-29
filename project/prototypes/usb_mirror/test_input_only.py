import subprocess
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
        self.control = Control(self.sent.append, span=1080, notify=self.states.append)

    def cross(self):
        self.assertTrue(self.control.move((1960, 500), (1919, 500), DESKTOP))
        self.assertTrue(self.control.phone)
        self.control.far = 0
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
        self.control.size = (1080, 2400)
        self.control.move((1960, 270), (1919, 270), DESKTOP)
        slam = input_only.SLAM
        self.assertEqual(self.sent, [(0, -slam, -slam, 0, 0), (0, 20, 200, 0, 0)])
        self.shift(-50)
        self.assertTrue(self.control.phone)

    def test_calibration_ignores_the_placeholder_position(self):
        link = Mock()
        with patch("input_only.sleep"), patch("input_only.pointer_distance",
                                              side_effect=[None, 0.0, -11.25, -11.25]):
            self.assertEqual(input_only.calibrate(link, "right"), -11.25)
        with patch("input_only.sleep"), patch("input_only.pointer_distance", return_value=None):
            self.assertIsNone(input_only.calibrate(link, "right"))

    def test_left_side_with_a_monitor_at_negative_coordinates(self):
        control = Control(self.sent.append, side="left", span=1080)
        desktop = (-1280, 0, 1920, 1080)
        self.assertFalse(control.move((-50, 500), (0, 500), desktop))
        self.assertTrue(control.move((-1320, 500), (-1280, 500), desktop))
        self.assertGreater(self.sent[0][1], 0)
        self.assertLess(self.sent[1][1], 0)
        control.far = 0
        control.move((-1320, 500), (-1280, 500), desktop)
        self.assertEqual(control.far, 120)
        control.move((-1160, 500), (-1280, 500), desktop)
        control.move((-1250, 500), (-1280, 500), desktop)
        self.assertFalse(control.phone)

    def test_drag_on_windows_does_not_cross(self):
        self.assertFalse(self.control.button(0, True))
        self.assertFalse(self.control.move((2000, 500), (1919, 500), DESKTOP))
        self.assertFalse(self.control.button(0, False))
        self.cross()

    def test_return_waits_until_the_pointer_must_be_at_the_edge(self):
        self.cross()
        self.shift(100)
        self.assertEqual(self.control.far, 300)
        self.shift(-299)
        self.shift(-30)
        self.assertTrue(self.control.phone)
        self.shift(-30)
        self.assertFalse(self.control.phone)
        self.assertEqual(self.states, [True, False])

    def test_reading_shortens_the_return_but_keeps_later_movement(self):
        self.cross()
        self.shift(300)
        self.shift(-10)
        before = self.control.away
        self.shift(10)
        self.control.measured(5, before)
        self.assertEqual(self.control.far, 35)
        self.shift(-40)
        self.shift(-30)
        self.assertFalse(self.control.phone)

    def test_drag_on_phone_does_not_return(self):
        self.cross()
        self.assertTrue(self.control.button(0, True))
        self.shift(-500)
        self.assertTrue(self.control.phone)
        self.control.button(0, False)
        self.shift(-1)
        self.assertFalse(self.control.phone)

    def test_shortcut_returns_without_stuck_keys(self):
        self.cross()
        for key in (CTRL, ALT, SPACE):
            self.assertTrue(self.control.key(*key, True))
        self.assertFalse(self.control.phone)
        self.assertEqual(self.sent[-1], b"\x02" + bytes(8))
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
        with (patch("h264.stop_requested") as stop, patch("h264.online", side_effect=[False, True]),
              patch("h264.usb_adb") as other):
            stop.is_set.return_value = False
            input_only.wait_for_phone()
            self.assertEqual(stop.wait.call_count, 2)
            other.assert_not_called()

    def test_key_table(self):
        for scan, extended, code in ((0x10, False, 0x14), (0x32, False, 0x10), (0x0b, False, 0x27),
                                     (0x4b, True, 0x50), (0x4b, False, 0x5c), (0x5b, True, 0xe3),
                                     (0x45, True, 0x53), (0x53, False, 0x63), (0x44, False, 0x43)):
            self.assertEqual(input_only.usage(scan, extended), code)

    def test_distance_from_each_edge(self):
        text = "+ BufferStateLayer (Sprite#119) uid=1000\n z=1, pos=(1068.75,50), size\ncur=1080x"
        with patch("h264.adb", return_value=text):
            self.assertEqual(input_only.pointer_distance("right"), 1068.75)
            self.assertEqual(input_only.pointer_distance("left"), 11.25)
        for reply in ("", text + text):
            with patch("h264.adb", return_value=reply):
                self.assertIsNone(input_only.pointer_distance("right"))
        with patch("h264.adb", side_effect=subprocess.TimeoutExpired("adb", 10)):
            self.assertIsNone(input_only.pointer_distance("right"))

    def test_queued_moves_join_but_clicks_keep_their_order(self):
        link = input_only.Link.__new__(input_only.Link)
        link.queue, link.ready = input_only.deque(), input_only.threading.Condition()
        for item in ((0, 1, 2, 0, 0), (0, 3, 4, 0, 0), (1, 0, 0, 0, 0), (0, 0, 0, 0, 0),
                     (0, -input_only.SLAM, 0, 0, 0), (0, 5, 0, 0, 0)):
            link.send(item)
        self.assertEqual(list(link.queue), [(0, 4, 6, 0, 0), (1, 0, 0, 0, 0), (0, 0, 0, 0, 0),
                                            (0, -input_only.SLAM, 0, 0, 0), (0, 5, 0, 0, 0)])


if __name__ == "__main__":
    unittest.main()
