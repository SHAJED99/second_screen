"""Synthetic transport checks. No desktop, phone or encoder required."""

import contextlib
import io
import socket
import struct
import unittest
from unittest.mock import patch

import h264


class FramingTest(unittest.TestCase):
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
