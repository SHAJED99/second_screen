import io
import unittest
from unittest.mock import patch

from displays import Display, select_extended
import h264


primary = Display(0, 0, "main", True, (0, 0, 1920, 1080))
right = Display(0, 1, "right", False, (1920, 0, 3840, 1080))
left = Display(1, 0, "left", False, (-1920, 0, 0, 1080))


class DisplayTest(unittest.TestCase):
    def test_automatic_selection(self):
        self.assertEqual(select_extended([right, primary], "auto"), right)
        with self.assertRaises(RuntimeError):
            select_extended([primary, right, left], "auto")
        self.assertEqual(select_extended([primary, right, left], "1:0"), left)

    def test_never_choose_clone_or_primary(self):
        clone = Display(0, 2, "clone", False, primary.bounds)
        for key in ["auto", "0:0", "0:2", "missing"]:
            with self.assertRaises(RuntimeError):
                select_extended([primary, clone], key)
        with self.assertRaises(RuntimeError):
            select_extended([primary, right], "0:0")

    def test_missing_output_stops_before_phone_access(self):
        with (patch("sys.argv", ["h264.py", "--extended"]),
              patch.object(h264, "enumerate_displays", return_value=[primary]),
              patch.object(h264, "adb") as adb,
              self.assertRaises(RuntimeError)):
            h264.main()
        adb.assert_not_called()

    def test_capture_adapter_is_independent_of_encoder(self):
        cmd = h264.encoder_command(1920, 1080, 60, left)
        self.assertIn("d3d11va=dx:1", cmd)
        self.assertIn("qsv=q@arc", cmd)
        cmd = h264.encoder_command(1920, 1080, 60, right)
        self.assertIn("output_idx=1:", cmd[cmd.index("-filter_complex")+1])

    def test_recheck_output_before_first_frame(self):
        with (patch.object(h264, "enumerate_displays", return_value=[primary]),
              patch.object(h264, "access_units", return_value=iter([b"\0\0\0\1\x67a\0\0\0\1\x68b"])),
              patch.object(h264.subprocess, "Popen") as spawn):
            proc = spawn.return_value.__enter__.return_value
            proc.stdout = io.BufferedReader(io.BytesIO(b"video"))
            with self.assertRaisesRegex(RuntimeError, "Primary screen left private"), h264.encoder(1920, 1080, 60, right):
                self.fail("Unexpected video after disconnect")
            proc.terminate.assert_called_once()
