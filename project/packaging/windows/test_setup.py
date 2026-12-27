from pathlib import Path
import sys
import unittest
from unittest.mock import patch, Mock

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "prototypes" / "usb_mirror"))
import app


class SetupTests(unittest.TestCase):
    def test_pane_mode_refuses_invalid_and_active_displays(self):
        for args in (["--fit-pane", "0", "2352"], ["--fit-pane", "2256", "9999"],
                     ["--fit-pane", "2256", "720 --mtt"], ["--restore-pane", "extra"]):
            with self.assertRaisesRegex(RuntimeError, "Invalid pane"):
                app.pane_modes(args)
        with (patch("monitor.session_lock"), patch("monitor.settled_layout",
              return_value=([], [Mock()])), self.assertRaisesRegex(RuntimeError, "Disconnect")):
            app.pane_modes(["--fit-pane", "2256", "2352"])

    def test_beta_never_installs_a_driver_on_connect(self):
        for available, ready in ((True, False), (False, True), (False, False)):
            with (patch("adaptive.use_mtt", True),
                  patch("app.mtt_available", return_value=available),
                  patch("monitor.settled_layout"),
                  patch("app.driver_ready", return_value=ready),
                  patch("subprocess.run") as helper):
                if available or ready:
                    app.ensure_driver()
                else:
                    with self.assertRaisesRegex(RuntimeError, "Run TabBridge setup"):
                        app.ensure_driver()
                self.assertEqual(app.adaptive.use_mtt, available)
                helper.assert_not_called()

    def test_unmanaged_or_active_mtt_is_not_reused(self):
        with (patch("app.driver_ready", return_value=True),
              patch("app.virtual_output", return_value=None) as active,
              patch("pathlib.Path.open") as profile):
            read = profile.return_value.__enter__.return_value.read
            read.return_value = b"<settings/>"
            self.assertFalse(app.mtt_available())
            read.return_value = b"<!-- TabBridge MttVDD profile v1 -->"
            self.assertTrue(app.mtt_available())
            active.return_value = Mock()
            self.assertFalse(app.mtt_available())

    def test_setup_ignores_legacy_mtt_flag(self):
        with (patch.object(sys, "argv", ["app", "--ui", "--setup", "--mtt"]),
              patch("h264.ui_mode", False), patch("h264.target", None),
              patch("adaptive.use_mtt", True), patch("h264.usb_adb", return_value="test"),
              patch("app.current_viewer", return_value=True), patch("app.ensure_driver") as check):
            app.gui()
            check.assert_called_once()
            self.assertFalse(app.adaptive.use_mtt)
            self.assertNotIn("--mtt", sys.argv)

    def test_ambiguous_usb(self):
        with patch("h264.usb_adb", side_effect=RuntimeError("more than one device")):
            with self.assertRaisesRegex(RuntimeError, "Disconnect extra"):
                app.phone()

    def test_unauthorized(self):
        with patch("h264.usb_adb", side_effect=RuntimeError("unauthorized")):
            with self.assertRaisesRegex(RuntimeError, "authorization timed out"):
                app.phone(0)

    def test_existing_driver(self):
        with patch("app.driver_ready", return_value=True):
            app.ensure_driver()

    def test_only_install_on_selected_serial(self):
        with (patch("h264.BUNDLE", Path(".")),
              patch("h264.run_adb", side_effect=["33", "Test", "package:base.apk"]) as adb,
              patch("subprocess.run", return_value=Mock(returncode=0, stdout="Success")) as install):
            app.install_viewer("selected")
            self.assertEqual(install.call_args.args[0][1:5], ["-s", "selected", "install", "-r"])
            self.assertTrue(all(c.args[0] == ["-s", "selected"] for c in adb.call_args_list))

    def test_no_uninstall_on_signature_error(self):
        with (patch("h264.BUNDLE", Path(".")), patch("h264.run_adb", side_effect=["33", "Test"]),
              patch("subprocess.run", return_value=Mock(returncode=1, stdout="", stderr="signature")) as run):
            with self.assertRaisesRegex(RuntimeError, "signature"):
                app.install_viewer("selected")
            self.assertEqual(run.call_count, 1)

    def test_cpu_fallback(self):
        command = app.h264.encoder_command(1280, 720, 30, backend="libx264")
        self.assertIn("libx264", command)
        self.assertNotIn("h264_qsv", command)
        self.assertIn("aud=1:repeat-headers=1", command)

    def test_new_phone_does_not_query_missing_path(self):
        with patch("h264.adb", return_value="") as adb:
            self.assertFalse(app.current_viewer())
            self.assertEqual(adb.call_count, 1)

    def test_matching_apk(self):
        import hashlib
        with (patch('h264.BUNDLE') as bundle,
              patch('h264.adb', side_effect=['package:' + app.h264.PACKAGE,
                    'package:/data/app/~~demo/test/base.apk',
                    hashlib.sha256(b'example').hexdigest() + '  /data/app/~~demo/test/base.apk'])):
            bundle.__truediv__.return_value.read_bytes.return_value=b'example'
            self.assertTrue(app.current_viewer())
