import socket
import struct
import unittest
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

    def test_bad_viewport(self):
        with self.assertRaises(RuntimeError):
            adaptive.choose(self.modes, (0, 0), 720)

    def test_portrait_capture(self):
        self.assertIn("transpose=clock", " ".join(h264.encoder_command(720, 1600, 60)))
        self.assertNotIn("transpose", " ".join(h264.encoder_command(1600, 720, 60)))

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
