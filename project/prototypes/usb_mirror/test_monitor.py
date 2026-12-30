import sys
import unittest
from time import monotonic
from unittest.mock import MagicMock, patch

from displays import Display
import monitor

MAIN = Display(0, 0, "main", True, (0, 0, 1920, 1080))
VIRTUAL = Display(0, 1, "virtual", False, (1920, 0, 4320, 1080))


class MonitorTests(unittest.TestCase):
    def test_waits_through_virtual_primary_after_detach(self):
        wrong = Display(0, 0, "virtual", True, (0, 0, 1024, 768))
        api = MagicMock(error=OSError)
        with (patch("monitor.sleep"), patch("monitor.monotonic", side_effect=range(12)),
              patch("monitor.adaptive.virtual_device", side_effect=lambda api,n: n=="virtual"),
              patch("monitor.enumerate_displays", side_effect=[
                  [MAIN], [wrong], RuntimeError("changing"), [MAIN], [MAIN], [MAIN]]) as read):
            self.assertEqual(monitor.settled_layout(api, original="main", target="virtual",
                                                   attached=False), ([MAIN], []))
            self.assertEqual(read.call_count, 6)
            api.ChangeDisplaySettingsEx.assert_not_called()

    def test_never_accept_virtual_primary_or_wrong_original(self):
        api = MagicMock(error=OSError)
        for virtual, original in ((True, None), (False, "missing")):
            with (patch("monitor.adaptive.virtual_device", return_value=virtual),
                  patch("monitor.enumerate_displays", return_value=[MAIN])):
                with self.assertRaisesRegex(RuntimeError, "primary"):
                    monitor.settled_layout(api, original=original, timeout=0)
        api.ChangeDisplaySettingsEx.assert_not_called()

    def test_waits_for_requested_output(self):
        api = MagicMock(error=OSError)
        with (patch("monitor.sleep"), patch("monitor.monotonic", side_effect=range(8)),
              patch("monitor.adaptive.virtual_device", side_effect=lambda api,n: n=="virtual"),
              patch("monitor.enumerate_displays", side_effect=[[MAIN], [MAIN,VIRTUAL], [MAIN,VIRTUAL]])):
            self.assertEqual(monitor.settled_layout(api, target="virtual", attached=True)[1],
                             [VIRTUAL])

    def test_reconnect_and_repeated_close(self):
        with (patch("monitor.virtual_name", return_value="virtual"),
              patch("monitor.change") as change,
              patch("monitor.enumerate_displays", return_value=[MAIN, VIRTUAL])):
            screen = monitor.Monitor()
            for _ in range(2):
                self.assertEqual(screen.attach((2400, 1080), 1080), VIRTUAL)
                screen.attach((1080, 2400), 1080)
                screen.detach()
                screen.detach()
            self.assertEqual(change.call_count, 4)
            self.assertEqual(change.call_args.args, ("virtual",))

    def test_cannot_detach_primary_or_physical(self):
        api = MagicMock()
        with (patch.dict(sys.modules, win32api=api),
              patch("monitor.enumerate_displays", return_value=[MAIN, VIRTUAL]),
              patch("monitor.adaptive.virtual_device", side_effect=[True, False])):
            for output in (MAIN, VIRTUAL):
                with self.assertRaises(RuntimeError):
                    monitor.Monitor(output).detach()
            api.ChangeDisplaySettingsEx.assert_not_called()

    def test_attach_failure_still_cleans_up(self):
        with (patch("monitor.change", side_effect=[RuntimeError(), None]) as change,
              patch("monitor.virtual_name", return_value="virtual")):
            screen = monitor.Monitor()
            with self.assertRaises(RuntimeError):
                screen.attach((2400, 1080), 1080)
            screen.detach()
            change.assert_called_with("virtual")

class PlacementTests(unittest.TestCase):
    def test_restore_positions_after_resize(self):
        import tempfile
        from pathlib import Path
        with tempfile.TemporaryDirectory() as folder, patch.object(monitor, "LAYOUT", Path(folder)/"pos.json"):
            for bounds, expected in [
                ((-2400, 20, 0, 1100), (-1080, 20)),
                ((30, -1080, 2430, 0), (30, -2400)),
                ((42, 1080, 2442, 2160), (42, 1080)),
                ((1920, -40, 4320, 1040), (1920, -40)),
            ]:
                phone = Display(0, 1, "phone", False, bounds)
                monitor.remember(phone, [MAIN, phone])
                self.assertEqual(monitor.placement([MAIN], 1080, 2400), expected)

    def test_reject_new_primary(self):
        import displays
        with patch.object(displays, "enumerate_displays", return_value=[MAIN]):
            with self.assertRaises(RuntimeError):
                displays.refresh_extended(VIRTUAL)

    def test_recover_invalidated_capture(self):
        import contextlib
        import h264
        moved = Display(0, 1, "virtual", False, (-2400, 0, 0, 1080))
        with patch.object(h264, "refresh_extended", side_effect=[VIRTUAL,moved]), \
             patch.object(h264, "encoder", side_effect=[
                 contextlib.nullcontext(iter([b"before"])),contextlib.nullcontext(iter([b"after"]))]):
            with contextlib.closing(h264.live_frames(VIRTUAL,60)) as live:
                self.assertEqual(next(live), (VIRTUAL,b"before"))
                self.assertEqual(next(live), (VIRTUAL,None))
                self.assertEqual(next(live), (moved,None))
                self.assertEqual(next(live), (moved,b"after"))

    def outage(self, available, now):
        """One frame, then a capture that never returns."""
        import contextlib
        import h264
        clock = iter(now)
        stop = MagicMock(**{"is_set.return_value": False})
        for item in (patch.object(h264, "refresh_extended", return_value=VIRTUAL),
                     patch.object(h264, "stop_requested", stop),
                     patch.object(h264, "desktop_available", return_value=available),
                     patch.object(h264, "monotonic", side_effect=lambda: next(clock)),
                     patch.object(h264, "encoder", side_effect=[
                         contextlib.nullcontext(iter([b"before"])), *[RuntimeError("lost")]*500])):
            item.start()
            self.addCleanup(item.stop)
        live = h264.live_frames(VIRTUAL, 60)
        self.addCleanup(live.close)
        self.assertEqual(next(live), (VIRTUAL, b"before"))
        return live

    def test_a_locked_desktop_keeps_the_session(self):
        live = self.outage(False, range(100000))
        for _ in range(100):
            self.assertEqual(next(live), (VIRTUAL, None))

    def test_slow_startup_gives_up_before_the_phone_does(self):
        import h264
        clock = iter(range(0, 10000, 9))
        with (patch.object(h264, "refresh_extended", return_value=VIRTUAL),
              patch.object(h264, "monotonic", side_effect=lambda: next(clock)),
              patch.object(h264, "encoder", side_effect=RuntimeError("stalled")) as encoder,
              self.assertRaisesRegex(RuntimeError, "stalled")):
            next(h264.live_frames(VIRTUAL, 60))
        self.assertLess(encoder.call_count, 5)

    def test_a_pause_does_not_wait_for_frames_the_phone_still_holds(self):
        import socket
        import threading
        import h264
        key = b"\0\0\0\1\x67a\0\0\0\1\x68b"
        frames = iter([(VIRTUAL, key)] * h264.BACKLOG + [(VIRTUAL, None)] * 3 + [(VIRTUAL, key)] * 3)
        a, b = socket.socketpair()
        with a, b:
            b.sendall(b"\0\x04test")            # A decoder that never acknowledges a frame.
            threading.Thread(target=lambda: [None for _ in iter(lambda: b.recv(65536), b"")], daemon=True).start()
            began = monotonic()
            with self.assertRaisesRegex(RuntimeError, "Encoder exited early"):
                h264.stream(a, frames, 1920, 1080, 60, 0, VIRTUAL)
            self.assertLess(monotonic() - began, 4)

    def test_a_display_that_never_returns_ends_the_session(self):
        live = self.outage(True, range(100000))
        with self.assertRaisesRegex(RuntimeError, "lost"):
            for _ in range(100):
                self.assertEqual(next(live), (VIRTUAL, None))
