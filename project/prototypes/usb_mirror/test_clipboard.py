import socket
import threading
import unittest
from unittest.mock import patch

import clipboard
import h264
import input_only


class StreamTests(unittest.TestCase):
    def test_every_byte_reaches_the_phone(self):
        """adb.exe ended the stream at byte 26, which every 26-count movement contains."""
        server = socket.create_server(("127.0.0.1", 0))
        self.addCleanup(server.close)
        received = []

        def serve():
            conn = server.accept()[0]
            with conn:
                for _ in range(2):
                    size = int(h264.read_exact(conn, 4), 16)
                    received.append(h264.read_exact(conn, size))
                    conn.sendall(b"OKAY")
                received.append(h264.read_exact(conn, 256 + input_only.BLOCK))
        thread = threading.Thread(target=serve, daemon=True)
        thread.start()
        data = bytes(range(256)) + input_only.report(input_only.pointer(0, 26, 0x0a0d))
        with (patch.dict("os.environ", ANDROID_ADB_SERVER_PORT=str(server.getsockname()[1])),
              patch("h264.target", "abc"), h264.phone_stream("cat") as stream):
            stream.sendall(data)
            thread.join(5)
        self.assertEqual(received, [b"host:transport:abc", b"exec:cat", data])


class ExchangeTests(unittest.TestCase):
    def setUp(self):
        self.text, self.count, self.written = None, 0, []
        self.pc, self.phone = socket.socketpair()
        self.phone.settimeout(1)
        for patcher in (patch.object(clipboard.board, "GetClipboardSequenceNumber",
                                     lambda: self.count),
                        patch("clipboard.read", lambda: self.text),
                        patch("clipboard.write", self.write),
                        patch("clipboard.enabled", True)):
            patcher.start()
            self.addCleanup(patcher.stop)
        self.result = []
        self.thread = threading.Thread(
            target=lambda: self.result.append(clipboard.exchange(self.pc)), daemon=True)
        self.addCleanup(self.stop)

    def stop(self):
        self.phone.close()
        self.thread.join(2)
        self.pc.close()

    def start(self):
        self.thread.start()
        self.phone.sendall(b"READY\n")
        threading.Event().wait(.3)

    def write(self, text):
        self.written.append(text)
        self.text, self.count = text, self.count + 1

    def copy(self, text):
        self.text, self.count = text, self.count + 1

    def silent(self):
        with self.assertRaises(TimeoutError):
            self.phone.recv(1)

    def test_text_goes_both_ways_without_an_echo(self):
        self.copy("before connecting")
        self.start()
        self.silent()
        self.copy("from Windows \x1a ✓")
        self.assertEqual(self.phone.recv(999), clipboard.encode("from Windows \x1a ✓"))
        self.phone.sendall(clipboard.encode("from the phone\nবাংলা"))
        self.silent()
        self.assertEqual(self.written, ["from the phone\nবাংলা"])
        self.copy("from the phone\nবাংলা")      # Another tool shares the same text.
        self.silent()

    def test_private_and_very_long_text_stays_on_the_pc(self):
        self.start()
        self.copy(None)
        self.silent()
        self.copy("x" * (clipboard.LIMIT + 1))
        self.silent()

    def test_a_phone_without_the_helper_is_reported(self):
        self.thread.start()
        self.phone.close()
        self.thread.join(2)
        self.assertEqual(self.result, [False])


class WindowsTests(unittest.TestCase):
    """The real Windows clipboard functions, away from the user's own clipboard."""
    def test_private_window_station(self):
        code = (
            "import win32service, win32con, win32clipboard as b\n"
            "s = win32service.CreateWindowStation(None, 0, win32con.MAXIMUM_ALLOWED, None)\n"
            "s.SetProcessWindowStation()\n"
            "import clipboard as c\n"
            "c.write('one\\ntwo \\u2713')\n"
            "b.OpenClipboard(); raw = b.GetClipboardData(13); b.CloseClipboard()\n"
            "assert raw == 'one\\r\\ntwo \\u2713', raw\n"
            "assert c.read() == 'one\\ntwo \\u2713'\n"
            "for name, value in ((c.PRIVATE[0], b'\\1'), (c.HISTORY, bytes(4))):\n"
            "    c.write('secret')\n"
            "    b.OpenClipboard(); b.SetClipboardData(b.RegisterClipboardFormat(name), value)\n"
            "    b.CloseClipboard()\n"
            "    assert c.read() is None, name\n")
        import subprocess
        import sys
        from pathlib import Path
        result = subprocess.run([sys.executable, "-c", code], capture_output=True, text=True,
                                timeout=30, cwd=Path(__file__).parent)
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
