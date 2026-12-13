"""Windows Desktop Duplication -> Intel QSV -> USB -> Android MediaCodec."""

import argparse
from collections import deque
import contextlib
import re
import secrets
import socket
import statistics
import struct
import subprocess
import threading
from time import monotonic

from mirror import adb, linked, usb_link

PACKAGE = "com.tabbridge.usbviewer"
AUD = b"\x00\x00\x00\x01\x09"
LIMIT = 4 * 1024 * 1024


class TunnelLost(RuntimeError):
    """ADB restarted before the viewer connected."""


def access_units(pipe):
    """QSV writes one Annex B access-unit delimiter per frame."""
    data = bytearray()
    offset = 0
    while chunk := pipe.read1(65536):
        data.extend(chunk)
        while (end := data.find(AUD, max(offset, len(AUD)))) >= 0:
            if not data.startswith(AUD):
                raise RuntimeError("Expected H.264 access-unit delimiters")
            yield bytes(data[:end])
            del data[:end]
            offset = 0
        if len(data) > LIMIT:
            raise RuntimeError("Oversized frame or missing access-unit delimiter")
        offset = len(data) - len(AUD) + 1
    if data.startswith(AUD):
        yield bytes(data)


def parameters(frame):
    units = re.split(b"\x00\x00\x00?\x01", frame)
    for kind in (7, 8):
        nal = next((n for n in units if n and n[0] & 31 == kind), None)
        if not nal:
            raise RuntimeError("Missing AVC decoder parameters")
        yield b"\x00\x00\x00\x01" + nal


def packet(data):
    return struct.pack(">I", len(data)) + data


def read_exact(conn, size):
    data = bytearray()
    while len(data) < size:
        part = conn.recv(size - len(data))
        if not part:
            raise ConnectionError("Viewer disconnected")
        data.extend(part)
    return bytes(data)


@contextlib.contextmanager
def connect():
    token = secrets.token_hex(32)
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        listener.listen(1)
        listener.settimeout(7)
        with usb_link(listener.getsockname()[1]) as port:
            result = adb("shell", "am", "start", "-n", PACKAGE + "/.ViewerActivity",
                         "--ei", "port", str(port), "--es", "token", token)
            if "Error" in result or "Exception" in result:
                raise RuntimeError("Viewer failed to start. Check installation and unlock the phone.")
            try:
                conn, _ = listener.accept()
            except TimeoutError:
                if not linked(port, listener.getsockname()[1]):
                    raise TunnelLost("USB forwarding disappeared during startup")
                raise RuntimeError("Viewer did not connect. Unlock the phone and try again.")
            with conn:
                conn.settimeout(5)
                conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                if not secrets.compare_digest(read_exact(conn, len(token)), token.encode()):
                    raise RuntimeError("Viewer authentication failed")
                yield conn


@contextlib.contextmanager
def encoder(width, height, fps):
    graph = (f"ddagrab=output_idx=0:framerate={fps}:draw_mouse=1,hwdownload,"
             f"format=bgra,scale={width}:{height}:force_original_aspect_ratio=decrease:"
             f"force_divisible_by=2,pad={width}:{height}:(ow-iw)/2:(oh-ih)/2,format=nv12")
    command = [
        "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error",
        "-init_hw_device", "d3d11va=dx:0", "-init_hw_device", "qsv=q@dx",
        "-filter_hw_device", "dx", "-filter_complex", graph,
        "-c:v", "h264_qsv", "-preset", "veryfast", "-async_depth", "1",
        "-bf", "0", "-g", str(fps), "-aud", "1", "-b:v", "12M",
        "-flush_packets", "1", "-f", "h264", "pipe:1",
    ]
    with subprocess.Popen(command, stdout=subprocess.PIPE) as proc:
        try:
            yield access_units(proc.stdout)
        finally:
            proc.terminate()


class Feedback:
    """The viewer replies with each frame number after releaseOutputBuffer."""
    def __init__(self):
        self.pending = {}
        self.delay = deque(maxlen=3600)
        self.start = self.end = None
        self.count = self.size = 0
        self.closed = threading.Event()

    def receive(self, conn):
        try:
            while True:
                index, = struct.unpack(">I", read_exact(conn, 4))
                sent, size = self.pending.pop(index)
                now = monotonic()
                if self.start is None:
                    self.start = now
                self.end = now
                self.count += 1
                self.size += size
                self.delay.append(1000 * (now - sent))
        except (OSError, KeyError):
            self.closed.set()

    def report(self):
        if self.count < 2:
            raise RuntimeError("No sustained decoded frames from Android")
        elapsed = self.end - self.start
        p95 = statistics.quantiles(self.delay, n=100, method="inclusive")[94]
        print(f"{self.count} decoded frames, {elapsed:.1f}s, "
              f"{(self.count-1)/elapsed:.1f} fps, {self.size*8/elapsed/1e6:.2f} Mbps")
        print(f"Encoded frame to decoder acknowledgement: "
              f"median {statistics.median(self.delay):.1f} ms, p95 {p95:.1f} ms")


def stream(conn, frames, width, height, fps, seconds):
    first = next(frames, None)
    if not first:
        raise RuntimeError("No QSV video. Check FFmpeg and the active Windows desktop.")
    conn.sendall(struct.pack(">III", width, height, fps)
                 + b"".join(map(packet, parameters(first))))
    length, = struct.unpack(">H", read_exact(conn, 2))
    decoder = read_exact(conn, length).decode()
    print(f"{width}x{height} @ {fps} fps -> {decoder}. Press Ctrl+C to stop.", flush=True)
    stats = Feedback()
    reader = threading.Thread(target=stats.receive, args=(conn,), daemon=True)
    reader.start()
    start = monotonic()
    frame = first
    index = 0
    try:
        while not stats.closed.is_set():
            if seconds and monotonic() - start >= seconds:
                break
            if len(stats.pending) > fps * 2:
                raise RuntimeError("Android decoder stopped responding")
            stats.pending[index] = (monotonic(), len(frame))
            conn.sendall(packet(frame))
            index += 1
            frame = next(frames, None)
            if not frame:
                raise RuntimeError("Encoder exited early")
    except (KeyboardInterrupt, ConnectionError):
        pass
    finally:
        with contextlib.suppress(OSError):
            conn.shutdown(socket.SHUT_RDWR)
        reader.join(timeout=2)
    stats.report()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fps", type=int, choices=[30, 60], default=60)
    parser.add_argument("--height", type=int, choices=[720, 1080], default=1080)
    parser.add_argument("--seconds", type=int, default=0)
    args = parser.parse_args()
    if args.seconds < 0:
        parser.error("Duration must be nonnegative")
    serial = adb("get-serialno")
    if "package:" not in adb("shell", "pm", "path", PACKAGE):
        raise RuntimeError("Install the TabBridge USB viewer first")
    width = args.height * 16 // 9
    for attempt in range(2):
        try:
            with connect() as conn, encoder(width, args.height, args.fps) as frames:
                stream(conn, frames, width, args.height, args.fps, args.seconds)
            return
        except TunnelLost:
            if attempt or adb("get-serialno") != serial:
                raise
            print("ADB restarted during launch. Reconnecting once to the same phone.", flush=True)


if __name__ == "__main__":
    try:
        main()
    except (RuntimeError, OSError, subprocess.TimeoutExpired, ValueError) as error:
        raise SystemExit(f"Mirror stopped. {error}")
