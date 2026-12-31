"""Temporary primary-monitor mirror over a USB ADB reverse connection."""

import argparse
import contextlib
import ctypes
from ctypes import wintypes
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
import math
from pathlib import Path
import secrets
import socket
import statistics
import subprocess
import threading
from time import monotonic

from PIL import Image, ImageChops, ImageDraw, ImageGrab, ImageStat


HERE = Path(__file__).resolve().parent
ADB = HERE.parents[1] / "packaging" / "adb" / "vendor" / "adb.exe"


def adb(*args):
    result = subprocess.run([str(ADB), "-d", *args], capture_output=True,
                            text=True, timeout=10)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or "USB ADB command failed")
    return result.stdout.strip()


def linked(port, host_port):
    return any(line.split()[-2:] == [f"tcp:{port}", f"tcp:{host_port}"]
               for line in adb("reverse", "--list").splitlines())


@contextlib.contextmanager
def usb_link(host_port):
    # Ask Android for a free port. Never replace another app's mapping.
    port = int(adb("reverse", "--no-rebind", "tcp:0", f"tcp:{host_port}"))
    try:
        yield port
    finally:
        try:
            # Do not remove a replacement mapping or one on a different phone.
            if linked(port, host_port):
                adb("reverse", "--remove", f"tcp:{port}")
        except (RuntimeError, subprocess.TimeoutExpired) as error:
            print("USB cleanup could not be confirmed:", error)


def desktop():
    image = ImageGrab.grab()
    point = wintypes.POINT()
    if ctypes.windll.user32.GetCursorPos(ctypes.byref(point)):
        x, y = point.x, point.y
        if 0 <= x < image.width and 0 <= y < image.height:
            ImageDraw.Draw(image).polygon(
                [(x, y), (x+2, y+23), (x+8, y+17), (x+14, y+27),
                 (x+19, y+24), (x+13, y+14), (x+22, y+13)],
                fill="white", outline="black", width=2)
    return image


def encode(image, width, quality):
    if image.width > width:
        height = max(1, round(image.height * width / image.width))
        image = image.resize((width, height), Image.Resampling.BILINEAR)
    buffer = BytesIO()
    image.save(buffer, "JPEG", quality=quality)
    return image, buffer.getvalue()


def psnr(image, data):
    decoded = Image.open(BytesIO(data)).convert("RGB")
    diff = ImageChops.difference(image, decoded)
    mse = statistics.mean(value**2 for value in ImageStat.Stat(diff).rms)
    return 10 * math.log10(255**2 / mse) if mse else math.inf


class Mirror(ThreadingHTTPServer):
    allow_reuse_address = False

    def __init__(self, args, capture=desktop):
        super().__init__(("127.0.0.1", 0), Viewer)
        self.args = args
        self.capture = capture
        self.key = secrets.token_urlsafe(32)
        self.stop = threading.Event()
        self.lock = threading.Lock()
        self.first = self.sent = None
        self.count = self.total = 0
        self.delays = []
        self.page = (HERE / "viewer.html").read_bytes()

    def frame(self, handler):
        now = monotonic()
        if self.sent is not None:
            self.delays.append((now - self.sent) * 1000)
        if self.first is None:
            self.first = now
        self.sent = now
        image, data = encode(self.capture(), self.args.width, self.args.quality)
        handler.reply(200, data, "image/jpeg")
        self.count += 1
        self.total += len(data)
        if self.count == 1:
            print(f"Streaming {image.width}x{image.height}, JPEG {self.args.quality}. "
                  f"First-frame PSNR {psnr(image, data):.1f} dB.", flush=True)

    def report(self):
        if not self.delays:
            print("No frames acknowledged by the viewer.")
            return
        elapsed = self.sent - self.first
        times = sorted(self.delays)
        print(f"{len(times)} acknowledged frames in {elapsed:.1f}s, "
              f"{len(times)/elapsed:.1f} fps, {self.total/self.count/1000:.0f} KB/frame")
        print(f"Capture to next request (includes return trip): "
              f"median {statistics.median(times):.0f} ms, "
              f"p95 {times[math.ceil(len(times)*.95)-1]:.0f} ms")


class Viewer(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def setup(self):
        super().setup()
        self.connection.settimeout(5)
        self.connection.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)

    def reply(self, status, data=b"", mime="text/plain"):
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("X-Frame-Options", "DENY")
        self.send_header("Content-Security-Policy",
                         "default-src 'none'; script-src 'unsafe-inline'; "
                         "style-src 'unsafe-inline'; connect-src 'self'")
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/":
            self.reply(200, self.server.page, "text/html; charset=utf-8")
        else:
            self.reply(404)

    def do_POST(self):
        server = self.server
        auth = self.headers.get("Authorization", "")
        if not secrets.compare_digest(auth.encode(), ("Bearer " + server.key).encode()):
            self.reply(403)
        elif self.path == "/stop":
            self.reply(204)
            server.stop.set()
        elif self.path != "/frame":
            self.reply(404)
        elif not server.lock.acquire(blocking=False):
            self.reply(409)
        else:
            try:
                if server.stop.is_set():
                    self.reply(410)
                else:
                    server.frame(self)
            except (ConnectionError, TimeoutError, OSError):
                server.stop.set()
            finally:
                server.lock.release()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seconds", type=int, default=0, help="stop after N seconds of video")
    parser.add_argument("--width", type=int, default=1280, help="maximum frame width")
    parser.add_argument("--quality", type=int, default=82, help="JPEG quality, 1 to 95")
    args = parser.parse_args()
    if args.width < 1 or not 1 <= args.quality <= 95 or args.seconds < 0:
        parser.error("Invalid width, quality or duration")
    if adb("get-state") != "device":
        raise RuntimeError("Connect one authorised USB device")
    ctypes.windll.user32.SetProcessDPIAware()
    with Mirror(args) as server, usb_link(server.server_port) as port:
        address = f"http://127.0.0.1:{port}/#{server.key}"
        adb("shell", "am", "start", "-a", "android.intent.action.VIEW",
            "-d", address, "-p", "com.android.chrome")
        print("Waiting for Chrome on the USB phone. Press Ctrl+C to stop.", flush=True)
        server.timeout = .25
        opened = monotonic()
        checked = opened
        try:
            while not server.stop.is_set():
                server.handle_request()
                if monotonic() - (server.sent or opened) > 2 and monotonic() - checked > 2:
                    if not linked(port, server.server_port):
                        print("USB connection changed. Restart the mirror.")
                        break
                    checked = monotonic()
                if monotonic() - (server.sent or opened) > (10 if server.sent else 45):
                    break
                if args.seconds and server.first and monotonic() - server.first >= args.seconds:
                    break
        except KeyboardInterrupt:
            pass
        finally:
            server.stop.set()
            with server.lock:
                server.report()
        return 0 if server.delays else 1


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (RuntimeError, OSError, subprocess.TimeoutExpired, ValueError) as error:
        raise SystemExit(f"Mirror stopped. {error}")
