"""Synthetic transport checks. No desktop, phone or encoder required."""

import contextlib
import io
import socket
import struct
import unittest
from unittest.mock import patch

import h264


class FramingTest(unittest.TestCase):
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

    def test_delimiters_split_across_reads(self):
        frames = [h264.AUD + b"\xf0\x00\x00\x01\x65abc",
                  h264.AUD + b"\xf0\x00\x00\x01\x41def"]
        for size in range(1, 18):
            class Chunks(io.BytesIO):
                def read1(self, _):
                    return self.read(size)
            self.assertEqual(list(h264.access_units(Chunks(b"".join(frames)))), frames)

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
