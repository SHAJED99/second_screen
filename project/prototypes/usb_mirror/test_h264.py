"""Synthetic transport checks. No desktop, phone or encoder required."""

import contextlib
import io
import socket
import struct
import sys
import threading
import unittest
from unittest.mock import patch

import h264


class EncoderTest(unittest.TestCase):
    def test_amf_first_only_with_runtime(self):
        with patch.object(h264.Path, "is_file", return_value=True):
            self.assertEqual(list(h264.encoder_order(720,1152,60)),
                             ["h264_amf", "h264_qsv", "libx264"])
        with patch.object(h264.Path, "is_file", return_value=False):
            self.assertEqual(list(h264.encoder_order(720,1152,60)), ["h264_qsv", "libx264"])

    def test_amf_low_latency(self):
        cmd = h264.encoder_command(1080, 1728, 60, backend="h264_amf")
        self.assertIn("h264_amf", cmd)
        self.assertIn("ultralowlatency", cmd)
        self.assertEqual(cmd[cmd.index("-async_depth")+1], "1")
        self.assertNotIn("qsv=q@dx", cmd)

    def run_encoders(self, scripts):
        """Replace FFmpeg with small programs, one for each backend."""
        prelude = ("import sys,time,struct\n"
                   "o=sys.stdout.buffer\n"
                   "head=b'RIFF'+b'\\xff'*4+b'AVI '+b'LIST'+b'\\xff'*4+b'movi'\n"
                   "frame=b'\\0\\0\\0\\1\\x67a\\0\\0\\0\\1\\x68b\\0\\0\\0\\1\\x65c'\n"
                   "def put(d): o.write(b'00dc'+struct.pack('<I',len(d))+d+b'\\0'*(len(d)&1)); o.flush()\n")
        self.tried = []

        def command(width, height, fps, display, backend):
            self.tried.append(backend)
            return [sys.executable, "-c", prelude + scripts[backend]]
        for item in (patch.object(h264, "working", None),
                     patch.object(h264, "encoder_order", return_value=list(scripts)),
                     patch.object(h264, "encoder_command", side_effect=command)):
            item.start()
            self.addCleanup(item.stop)

    def test_only_an_encoder_with_a_valid_frame_is_used(self):
        self.run_encoders({"missing": "", "header only": "o.write(head)",
                           "stalled": "o.write(head);o.flush();time.sleep(20)",
                           "invalid": "o.write(head);put(b'junk');time.sleep(20)",
                           "good": "o.write(head);put(frame);put(b'next');time.sleep(20)"})
        with patch.object(h264, "FIRST_FRAME", 1.5):
            with h264.encoder(720, 1152, 60) as frames:
                self.assertIn(b"\x67a", next(frames))
                self.assertEqual(next(frames), b"next")
            self.assertEqual(self.tried[-1], "good")
            self.tried.clear()
            with h264.encoder(1152, 720, 60) as frames:
                next(frames)
            self.assertEqual(self.tried, ["good"])

    def test_disconnect_interrupts_a_stalled_encoder(self):
        self.run_encoders({"good": "o.write(head);put(frame);time.sleep(20)"})
        stop = threading.Event()
        with patch.object(h264, "stop_requested", stop):
            began = h264.monotonic()
            with h264.encoder(720, 1152, 60) as frames:
                next(frames)
                threading.Timer(.2, stop.set).start()
                with self.assertRaises(KeyboardInterrupt):
                    next(frames)
            self.assertLess(h264.monotonic() - began, 3)


class FramingTest(unittest.TestCase):
    def test_wide_video_requires_support_in_the_matching_orientation(self):
        for flags in (0, 0x8000, 0x80000000, 0x80008000):
            size, wide = h264.measurement(struct.pack(">I", (2400 << 16) | 1080 | flags))
            self.assertEqual(size, (2400, 1080))
            expected = (2400, 1080) if flags & 0x80000000 else (1920, 864)
            self.assertEqual(h264.video_size(size, 1080, wide), expected)
            portrait = (1080, 2400) if flags & 0x8000 else (864, 1920)
            self.assertEqual(h264.video_size(size[::-1], 1080, wide), portrait)
            self.assertEqual(h264.video_size(size, 720, wide), (1600, 720))

    @patch("h264.adb")
    def test_hd_never_uses_reverse_and_cleans_up_on_failure(self, adb):
        adb.side_effect = ["4567", "device tcp:4567 localabstract:viewer", ""]
        with self.assertRaises(ConnectionError):
            with h264.forward("viewer") as port:
                self.assertEqual(port, 4567)
                raise ConnectionError()
        self.assertTrue(all(c.args[0] == "forward" for c in adb.call_args_list))
        adb.assert_called_with("forward", "--remove", "tcp:4567")

    @patch("h264.adb")
    def test_never_remove_another_viewers_mapping(self, adb):
        adb.side_effect = ["4567", "device tcp:4567 localabstract:another"]
        with h264.forward("viewer"):
            pass
        self.assertEqual(adb.call_count, 2)

    @patch("h264.socket.socket")
    def test_no_video_for_an_unauthenticated_viewer(self, make_socket):
        conn = make_socket.return_value
        conn.recv.return_value = b"wrong"
        with self.assertRaisesRegex(RuntimeError, "authentication"):
            h264.open_viewer(1234, "token")
        conn.close.assert_called_once()
        conn.sendall.assert_not_called()

    def test_startup_retry_only_on_original_phone(self):
        for serial in ("same", "different"):
            with (patch("sys.argv", ["h264.py"]),
                  patch.object(h264, "adb", side_effect=["same", "package:viewer", serial]),
                  patch.object(h264, "connect", side_effect=[
                      h264.TunnelLost(), contextlib.nullcontext()]) as connect,
                  patch.object(h264, "encoder", return_value=contextlib.nullcontext()),
                  patch.object(h264, "stream") as stream):
                if serial == "same":
                    h264.main()
                    self.assertEqual(connect.call_count, 2)
                    stream.assert_called_once()
                else:
                    with self.assertRaises(h264.TunnelLost):
                        h264.main()
                    stream.assert_not_called()

    def test_avi_has_no_lookahead(self):
        header = b"RIFF" + bytes([255])*4 + b"AVI LIST" + bytes([255])*4 + b"movi"
        first = b"00dc" + (3).to_bytes(4, "little") + b"abc_"
        pipe = io.BytesIO(header + first + b"00dc" + (2).to_bytes(4, "little") + b"de")
        frames = h264.access_units(pipe)
        self.assertEqual(next(frames), b"abc")
        self.assertEqual(pipe.tell(), len(header + first))
        self.assertEqual(list(frames), [b"de"])
        with self.assertRaises(RuntimeError):
            list(h264.access_units(io.BytesIO(header + first[:-2])))

    def test_codec_specific_data(self):
        start = b"\x00\x00\x00\x01"
        frame = h264.AUD + b"\xf0" + start + b"\x67sps\x00\x00\x01\x68pps" + start + b"\x65idr"
        self.assertEqual(list(h264.parameters(frame)), [start + b"\x67sps", start + b"\x68pps"])
        with self.assertRaises(RuntimeError):
            list(h264.parameters(h264.AUD))

    def test_missing_delimiter_is_bounded(self):
        with patch.object(h264, "LIMIT", 12), self.assertRaises(RuntimeError):
            list(h264.access_units(io.BytesIO(b"x" * 13)))

    def test_packet_length_and_truncated_reply(self):
        self.assertEqual(h264.packet(b"abc"), struct.pack(">I", 3) + b"abc")
        sender, receiver = socket.socketpair()
        with sender, receiver:
            sender.sendall(b"abc")
            sender.shutdown(socket.SHUT_WR)
            with self.assertRaises(ConnectionError):
                h264.read_exact(receiver, 4)


if __name__ == "__main__":
    unittest.main()

class StartupRecoveryTest(unittest.TestCase):
    def test_decoder_limits(self):
        self.assertEqual(h264.video_size((1200, 1920), 1080), (1080, 1728))
        self.assertEqual(h264.video_size((1440, 900), 720), (1152, 720))
        self.assertEqual(h264.video_size((720, 2410), 720), (574, 1920))
        self.assertEqual(h264.video_size((1080, 1920), 1080), (1080, 1920))

    def test_closed_before_viewport(self):
        conn, peer = socket.socketpair()
        peer.close()
        with conn:
            with self.assertRaises(h264.StartupClosed):
                h264.startup_reply(conn, 4, 'screen measurement')

    def test_retry_once_without_switching_devices(self):
        from types import SimpleNamespace
        from unittest.mock import MagicMock
        args = SimpleNamespace(seconds=0, watch=True, height=1080, fps=60)
        for current in ('tablet', 'other'):
            conn = MagicMock()
            conn.recv.return_value = b''
            with (patch.object(h264, 'connect', side_effect=lambda *_: contextlib.nullcontext(conn)) as connect,
                  patch.object(h264.monitor, 'Monitor') as monitor,
                  patch.object(h264, 'online', return_value=True),
                  patch.object(h264, 'usb_adb', return_value=current),
                  patch.object(h264, 'sleep')):
                expected = h264.StartupClosed if current == 'tablet' else RuntimeError
                with self.assertRaises(expected):
                    h264.adaptive_session(args, None, 'tablet')
                self.assertEqual(connect.call_count, 2 if current == 'tablet' else 1)
                monitor.return_value.detach.assert_called()
                self.assertIsNone(h264.target)
