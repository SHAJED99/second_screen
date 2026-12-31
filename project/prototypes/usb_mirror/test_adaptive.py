import socket
import struct
import threading
import unittest
from time import sleep
from unittest.mock import MagicMock, patch
from displays import Display

import adaptive
import h264


class AdaptiveTests(unittest.TestCase):
    modes = [(1920, 1080), (1600, 720), (1024, 768)]

    def test_ratio_and_orientation(self):
        for viewport, expected in [((2400, 1080), (1600, 720)),
                                   ((1080, 2400), (720, 1600)),
                                   ((1080, 1920), (1080, 1920)),
                                   ((2048, 1536), (1024, 768))]:
            self.assertEqual(adaptive.choose(self.modes, viewport, 1080), expected)

    def test_native_and_performance_modes(self):
        modes = self.modes + [(2400, 1080)]
        self.assertEqual(adaptive.choose(modes, (2400, 1080), 1080), (2400, 1080))
        self.assertEqual(adaptive.choose(modes, (1080, 2400), 1080), (1080, 2400))
        self.assertEqual(adaptive.choose(modes, (2400, 1080), 720), (1600, 720))

    def test_tablet_pane_modes_fit_both_orientations(self):
        modes = self.modes + [(2256,720), (2352,720)]
        for pane, desktop in [((572,1791), (720,2256)), ((588,1920), (720,2352))]:
            for short in (720,1080):
                for v, d in ((pane,desktop), (pane[::-1],desktop[::-1])):
                    self.assertEqual(adaptive.choose(modes, v, short), d)
                    video = h264.video_size(d, short)
                    scale = min(a/b for a,b in zip(v,video))
                    self.assertTrue(all(abs(a-round(scale*b)) <= 2 for a,b in zip(v,video)))

    def test_bad_viewport(self):
        with self.assertRaises(RuntimeError):
            adaptive.choose(self.modes, (0, 0), 720)

    def test_portrait_capture(self):
        self.assertIn("transpose=clock", " ".join(h264.encoder_command(720, 1600, 60)))
        self.assertNotIn("transpose", " ".join(h264.encoder_command(1600, 720, 60)))

    def test_split_resize_without_touch(self):
        changes = h264.deque(maxlen=1)
        a, b = socket.socketpair()
        with a, b, patch.object(h264, 'touch_enabled', False):
            for w in (1200, 1720):
                a.sendall(struct.pack(">IHH", 0xfffffffd, w, 1080))
            a.shutdown(socket.SHUT_WR)
            reader = h264.Feedback("display", changes)
            reader.receive(b)
            self.assertEqual(list(changes), [(1720, 1080)])
            self.assertFalse(reader.rotate)
            self.assertIsNone(reader.failure)

    def test_control_words(self):
        a, b = socket.socketpair()
        with a, b, patch("adaptive.Pointer") as pointer:
            a.sendall(struct.pack(">II", 0x80000000, 0xfffffffe))
            a.shutdown(socket.SHUT_WR)
            reader = h264.Feedback("display")
            reader.receive(b)
            pointer.return_value.handle.assert_called_once_with(0x80000000)
            self.assertTrue(reader.rotate)
            self.assertTrue(reader.closed.is_set())

    def test_playback_failure_is_reported_in_mirror_too(self):
        for display in (None, "display"):
            a, b = socket.socketpair()
            with a, b:
                a.sendall(struct.pack(">I", 0xfffffffc))
                a.shutdown(socket.SHUT_WR)
                reader = h264.Feedback(display)
                reader.receive(b)
                self.assertIn("could not play", str(reader.failure))

class PointerTests(unittest.TestCase):
    def setUp(self):
        self.main = Display(0, 0, "main", True, (0, 0, 1920, 1080))
        self.screen = Display(0, 1, "second", False, (-1080, -50, 0, 2350))
        self.api = MagicMock()
        self.api.GetCursorPos.side_effect = lambda: self.api.SetCursorPos.call_args.args[0]
        self.pointer = adaptive.Pointer(self.screen, self.api)
        self.layout = patch("adaptive.enumerate_displays", return_value=[self.main, self.screen])
        self.outputs = self.layout.start()
        self.addCleanup(self.layout.stop)

    def buttons(self):
        return [call.args[0] for call in self.api.mouse_event.call_args_list]

    def test_clicks_and_wheel(self):
        for word in (0xc0800800, 0xc0800800, 0xc1800800, 0xc5800800, 0xc6800800):
            self.pointer.handle(word)
        self.assertEqual(self.buttons(), [2,4,2,4,8,16,2048,2048])
        self.assertEqual(self.api.SetCursorPos.call_args.args[0], (-540, 1150))
        self.assertEqual(self.api.mouse_event.call_args.args[-1], -120)

    def test_drag_disconnect_and_rotation(self):
        for ending in (b"", struct.pack(">I", 0xfffffffe)):
            self.api.reset_mock()
            a, b = socket.socketpair()
            with a, b, patch("adaptive.Pointer", return_value=self.pointer):
                a.sendall(struct.pack(">II", 0xc2000000, 0xc3ffffff) + ending)
                a.shutdown(socket.SHUT_WR)
                reader = h264.Feedback(self.screen)
                reader.receive(b)
                self.assertIsNone(reader.failure)
                self.assertFalse(self.pointer.held)
                self.assertEqual(self.buttons(), [2,4])

    def test_display_change_and_invalid_input(self):
        for word in (0xc3000000, 0xc4000000, 0xff000000):
            with self.assertRaises(RuntimeError):
                self.pointer.handle(word)
        self.outputs.return_value = [self.main]
        with self.assertRaises(RuntimeError):
            self.pointer.handle(0xc0000000)
        self.api.SetCursorPos.assert_not_called()

    def test_failed_cursor_placement(self):
        self.api.GetCursorPos.side_effect = lambda: (100, 0)
        with self.assertRaises(RuntimeError):
            self.pointer.handle(0xc0000000)
        self.api.mouse_event.assert_not_called()

    def test_a_nudge_from_the_pc_mouse_is_harmless(self):
        def nudged():
            x, y = self.api.SetCursorPos.call_args.args[0]
            return x + 3, y
        self.api.GetCursorPos.side_effect = nudged
        for word in (0xc2100100, 0xc3200200, 0xc4200200):
            self.pointer.handle(word)
        self.assertEqual(self.buttons(), [2, 4])

    def test_double_tap_snaps_only_nearby_clicks(self):
        self.pointer.handle(0xc0800800)
        self.pointer.handle(0xc0810802)
        calls = self.api.SetCursorPos.call_args_list
        self.assertEqual(calls[0], calls[1])
        self.pointer.handle(0xc0a00800)
        self.assertNotEqual(calls[0], calls[2])

    def test_watcher_ignores_other_and_locked_phones(self):
        with (patch("h264.sleep"), patch("h264.usb_adb", side_effect=["other","same","same"]),
              patch("h264.adb", side_effect=["  showing=true", "  showing=false"]) as adb):
            h264.wait_for_return("same")
            self.assertEqual(adb.call_count, 2)

    def test_a_pause_releases_a_held_drag_once_windows_is_back(self):
        locked = threading.Event()
        locked.set()
        a, b = socket.socketpair()
        with a, b, patch("adaptive.Pointer", return_value=self.pointer), \
                patch.object(h264, "desktop_available", side_effect=lambda: not locked.is_set()):
            reader = h264.Feedback(self.screen)
            thread = threading.Thread(target=reader.receive, args=(b,), daemon=True)
            thread.start()
            a.sendall(struct.pack(">I", 0xc2000000))
            sleep(.2)
            reader.sending(None)
            a.sendall(struct.pack(">I", 0xc4000000))  # The finger lifts while Windows is locked.
            sleep(.8)
            self.assertEqual(self.buttons(), [2])   # Windows would ignore a release now.
            locked.clear()
            reader.sending(b"frame")
            sleep(.8)
            self.assertEqual(self.buttons(), [2, 4])
            a.shutdown(socket.SHUT_WR)
            thread.join(2)
            self.assertIsNone(reader.failure)

class ScalingTests(unittest.TestCase):
    def test_relative_steps(self):
        from scaling import offset
        self.assertEqual(offset((-1, 0, 3), (-2, 0, 2)), -1)
        self.assertEqual(offset((0, 0, 3), (-1, 0, 3)), -1)
        self.assertIsNone(offset((0, 3, 3), (0, 0, 2)))
        self.assertIsNone(offset(None, (0, 0, 2)))

    def test_exact_or_closest(self):
        api = MagicMock()
        with patch("adaptive.modes_for", return_value=[(1600, 720)]):
            for status, expected in [(0, (720, 2410)), (-2, (720, 1600))]:
                api.ChangeDisplaySettingsEx.return_value = status
                self.assertEqual(adaptive.preferred(api, "virtual", (284, 951), 720), expected)
                self.assertEqual(api.ChangeDisplaySettingsEx.call_args.args[-1], 2)
        self.assertIsNone(adaptive.requested_size((1, 100), 720))

    def test_scaling_preferences(self):
        from scaling import desired
        target = (-2, 0, 1)
        self.assertEqual(desired(None, target, "100"), -2)
        self.assertEqual(desired(None, target, "125"), -1)
        self.assertEqual(desired(None, target, "windows"), 0)
        self.assertIsNone(desired(None, target, "200"))
        self.assertIsNone(desired(None, None, "windows"))
        self.assertEqual(desired((-1, 0, 2), target, "match"), -1)

    def test_driver_isolation(self):
        for mtt in (True, False):
            with patch.object(adaptive, "use_mtt", mtt):
                self.assertEqual(adaptive.matches_driver("usbmmidd"), not mtt)
                self.assertEqual(adaptive.matches_driver(r"Root\MttVDD"), mtt)
                self.assertEqual(adaptive.matches_driver("MttVDD"), mtt)
                self.assertFalse(adaptive.matches_driver("OtherMttVDD"))

    def test_quality_and_pane(self):
        modes = [(2410, 720), (1600, 720), (2400, 1080), (2260, 720)]
        self.assertEqual(adaptive.choose(modes, (284, 951), 720), (720, 2410))
        self.assertEqual(adaptive.choose(modes, (2249, 1012), 1080), (2400, 1080))
