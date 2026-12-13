import sys
import unittest
from unittest.mock import MagicMock, patch

from displays import Display
import monitor

MAIN = Display(0, 0, "main", True, (0, 0, 1920, 1080))
VIRTUAL = Display(0, 1, "virtual", False, (1920, 0, 4320, 1080))


class MonitorTests(unittest.TestCase):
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
