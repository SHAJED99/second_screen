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
from time import perf_counter as monotonic, sleep

from mirror import adb as usb_adb, ADB
import adaptive
import monitor
from displays import enumerate_displays, select_extended

target = None


def adb(*args):
    if target is None:
        return usb_adb(*args)
    result = subprocess.run([str(ADB), "-s", target, *args], capture_output=True,
                            text=True, timeout=10)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or "USB ADB command failed")
    return result.stdout.strip()


PACKAGE = "com.tabbridge.usbviewer"
AUD = b"\x00\x00\x00\x01\x09"
LIMIT = 4 * 1024 * 1024


class TunnelLost(RuntimeError):
    """The viewer could not establish the initial session."""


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
def forward(name):
    # ADB 36.0.0 can abort when the phone opens a reverse tcp:0 mapping.
    # Keep all connection initiation on Windows, with a unique Android socket.
    remote = "localabstract:" + name
    port = int(adb("forward", "--no-rebind", "tcp:0", remote))
    local = f"tcp:{port}"
    try:
        yield port
    finally:
        try:
            entries = adb("forward", "--list").splitlines()
            if any(line.split()[-2:] == [local, remote] for line in entries):
                adb("forward", "--remove", local)
        except (RuntimeError, subprocess.TimeoutExpired) as error:
            print("Could not confirm forwarding cleanup:", error)


def open_viewer(port, token):
    # ADB accepts the TCP connection before Android has bound its socket.
    deadline = monotonic() + 7
    while monotonic() < deadline:
        conn = socket.socket()
        try:
            conn.settimeout(2)
            conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            conn.connect(("127.0.0.1", port))
            answer = read_exact(conn, len(token))
        except OSError:
            conn.close()
            sleep(.15)
            continue
        if not secrets.compare_digest(answer, token.encode()):
            conn.close()
            raise RuntimeError("Viewer authentication failed")
        conn.settimeout(5)
        return conn
    raise TunnelLost("No response from the USB viewer. Check that the phone is unlocked.")


@contextlib.contextmanager
def connect(auto=False):
    token = secrets.token_hex(32)
    name = "tabbridge_" + secrets.token_hex(16)
    with forward(name) as port:
        result = adb("shell", "am", "start", "-W", "-n", PACKAGE + "/.ViewerActivity",
                     "--es", "socket", name, "--es", "token", token, "--ez", "adaptive", str(auto).lower(),
                     "--ez", "gestures", str(auto).lower())
        if "Error" in result or "Exception" in result:
            raise RuntimeError("Viewer failed to start. Check installation and unlock the phone.")
        with open_viewer(port, token) as conn:
            yield conn


def encoder_command(width, height, fps, display=None):
    adapter, output = (display.adapter, display.output) if display else (0, 0)
    rotate = "transpose=clock," if height > width else ""
    graph = (f"ddagrab=output_idx={output}:framerate={fps}:draw_mouse=1,hwdownload,"
             f"format=bgra,{rotate}scale={width}:{height}:force_original_aspect_ratio=decrease:"
             f"force_divisible_by=2,pad={width}:{height}:(ow-iw)/2:(oh-ih)/2,format=nv12")
    # Frames cross system memory before encoding. Keep QSV on the Arc even
    # when the selected output belongs to another DXGI adapter.
    devices = ["-init_hw_device", f"d3d11va=dx:{adapter}"]
    if adapter:
        devices += ["-init_hw_device", "d3d11va=arc:0"]
    devices += ["-init_hw_device", "qsv=q@arc" if adapter else "qsv=q@dx"]
    return [
        "ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "error",
        *devices,
        "-filter_hw_device", "dx", "-filter_complex", graph,
        "-c:v", "h264_qsv", "-preset", "veryfast", "-async_depth", "1",
        "-bf", "0", "-g", str(fps), "-aud", "1", "-b:v", "12M",
        "-flush_packets", "1", "-f", "h264", "pipe:1",
    ]


@contextlib.contextmanager
def encoder(width, height, fps, display=None):
    command = encoder_command(width, height, fps, display)
    with subprocess.Popen(command, stdout=subprocess.PIPE) as proc:
        try:
            if display:
                # Check again after FFmpeg opens the output, before sending pixels.
                if not proc.stdout.peek(1):
                    raise RuntimeError("Desktop Duplication could not capture the selected output.")
                if select_extended(enumerate_displays(), display.key) != display:
                    raise RuntimeError("Windows display layout changed. Start the session again.")
            yield access_units(proc.stdout)
        finally:
            proc.terminate()


class Feedback:
    """The viewer replies with each frame number after releaseOutputBuffer."""
    def __init__(self, display=None):
        self.display = display
        self.rotate = False
        self.failure = None
        self.pending = {}
        self.delay = deque(maxlen=3600)
        self.start = self.end = None
        self.count = self.size = 0
        self.closed = threading.Event()

    def receive(self, conn):
        pointer = None
        try:
            while True:
                index, = struct.unpack(">I", read_exact(conn, 4))
                if self.display and index == 0xfffffffe:
                    self.rotate = True
                    self.closed.set()
                    return
                if self.display and index >= 0x80000000:
                    if pointer is None:
                        pointer = adaptive.Pointer(self.display)
                    pointer.handle(index)
                    continue
                sent, size = self.pending.pop(index)
                now = monotonic()
                if self.start is None:
                    self.start = now
                self.end = now
                self.count += 1
                self.size += size
                self.delay.append(1000 * (now - sent))
        except ConnectionError:
            pass
        except Exception as exc:
            self.failure = exc
        finally:
            self.closed.set()
            if pointer:
                pointer.release()

    def report(self):
        if self.count < 2:
            raise RuntimeError("No sustained decoded frames from Android")
        elapsed = self.end - self.start
        p95 = statistics.quantiles(self.delay, n=100, method="inclusive")[94]
        print(f"{self.count} decoded frames, {elapsed:.1f}s, "
              f"{(self.count-1)/elapsed:.1f} fps, {self.size*8/elapsed/1e6:.2f} Mbps")
        print(f"Encoded frame to decoder acknowledgement: "
              f"median {statistics.median(self.delay):.1f} ms, p95 {p95:.1f} ms")


def stream(conn, frames, width, height, fps, seconds, display=None):
    first = next(frames, None)
    if not first:
        raise RuntimeError("No QSV video. Check FFmpeg and the active Windows desktop.")
    conn.sendall(struct.pack(">III", width, height, fps)
                 + b"".join(map(packet, parameters(first))))
    length, = struct.unpack(">H", read_exact(conn, 2))
    decoder = read_exact(conn, length).decode()
    print(f"{width}x{height} @ {fps} fps -> {decoder}. Press Ctrl+C to stop.", flush=True)
    stats = Feedback(display)
    reader = threading.Thread(target=stats.receive, args=(conn,), daemon=True)
    reader.start()
    start = monotonic()
    next_send = start
    frame = first
    index = 0
    try:
        while not stats.closed.is_set():
            if display and index and index % fps == 0:
                if select_extended(enumerate_displays(), display.key) != display:
                    raise RuntimeError("Display layout changed. Restart the session.")
            if seconds and monotonic() - start >= seconds:
                break
            if len(stats.pending) > fps * 2:
                raise RuntimeError("Android decoder stopped responding")
            if display:
                # Desktop Duplication can deliver bursts. Space submissions without
                # letting a slow capture accumulate more than one frame of debt.
                now = monotonic()
                if next_send > now:
                    sleep(next_send - now)
                next_send = max(next_send + 1/fps, now)
            stats.pending[index] = (monotonic(), len(frame))
            conn.sendall(packet(frame))
            index += 1
            frame = next(frames, None)
            if not frame:
                raise RuntimeError("Encoder exited early")
    except KeyboardInterrupt:
        return False
    except ConnectionError:
        pass
    finally:
        with contextlib.suppress(OSError):
            conn.shutdown(socket.SHUT_RDWR)
        reader.join(timeout=2)
    if stats.failure:
        raise RuntimeError(f"Viewer feedback stopped: {stats.failure}") from stats.failure
    if stats.count >= 2:
        stats.report()
    elif not display:
        raise RuntimeError("No sustained decoded frames from Android")
    return stats.rotate


def online():
    try:
        return adb("get-state") == "device"
    except (RuntimeError, subprocess.TimeoutExpired):
        return False


def wait_for_return(serial):
    """Only resume after a USB disconnect and return of this same handset."""
    print("Waiting for the same USB phone. Press Ctrl+C to stop.", flush=True)
    while True:
        sleep(2)
        try:
            if usb_adb("get-serialno") != serial:
                continue
            policy = adb("shell", "dumpsys", "window", "policy")
            if re.search(r"(?m)^\s*showing=false\s*$", policy):
                return
        except (RuntimeError, subprocess.TimeoutExpired):
            continue


def adaptive_session(args, display, serial):
    global target
    screen = monitor.Monitor(display)
    target = serial
    retries = 0
    deadline = monotonic() + args.seconds if args.seconds else None
    try:
        while not deadline or monotonic() < deadline:
            try:
                with connect(True) as conn:
                    local_port = conn.getpeername()[1]
                    viewport = struct.unpack(">HH", read_exact(conn, 4))
                    display = screen.attach(viewport, args.height)
                    display, w, h = adaptive.configure(display, viewport, args.height)
                    remaining = max(.01, deadline-monotonic()) if deadline else 0
                    with encoder(w, h, args.fps, display) as frames:
                        rotate = stream(conn, frames, w, h, args.fps, remaining, display)
                    if not rotate:
                        screen.detach()
                        # A deliberate exit leaves the ADB forward intact.
                        if any(row.split()[:2] == [serial, f"tcp:{local_port}"]
                               for row in adb("forward", "--list").splitlines()):
                            return
                        raise TunnelLost("USB forwarding was interrupted")
                sleep(.15)
            except (OSError, RuntimeError, subprocess.TimeoutExpired) as exc:
                screen.detach()
                if args.watch and (not online() or isinstance(exc, TunnelLost)):
                    wait_for_return(serial)
                    continue
                if retries >= 3 or (not isinstance(exc, TunnelLost) and online()):
                    raise
                retries += 1
                print("Waiting for the original phone...", flush=True)
                for _ in range(30):
                    sleep(1)
                    if deadline and monotonic() >= deadline:
                        return
                    if online():
                        break
                else:
                    raise RuntimeError("USB reconnect timed out") from exc
    finally:
        target = None
        screen.detach()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fps", type=int, choices=[30, 60], default=60)
    parser.add_argument("--height", type=int, choices=[720, 1080], default=1080)
    parser.add_argument("--seconds", type=int, default=0)
    parser.add_argument("--list-displays", action="store_true")
    parser.add_argument("--extended", nargs="?", const="auto", metavar="ADAPTER:OUTPUT")
    parser.add_argument("--adaptive", action="store_true")
    parser.add_argument("--check-capture", action="store_true",
                        help="encode one frame locally without connecting to Android")
    parser.add_argument("--watch", action="store_true",
                        help="Wait for the same phone after USB loss until Ctrl+C")
    args = parser.parse_args()
    if args.adaptive and not args.extended:
        parser.error("--adaptive requires --extended")
    if args.watch and (not args.extended or not args.adaptive or args.seconds):
        parser.error("--watch requires --extended --adaptive without a time limit")
    if args.seconds < 0:
        parser.error("Duration must be nonnegative")
    if args.adaptive:
        import ctypes
        # Match Windows cursor coordinates to DXGI pixels on mixed-DPI desktops.
        ctypes.windll.user32.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
    if args.list_displays:
        for display in enumerate_displays():
            print(display)
        return
    display = None
    if args.extended:
        outputs = enumerate_displays()
        auto_create = (args.adaptive and not args.check_capture and args.extended == "auto"
                       and len(outputs) == 1 and outputs[0].primary)
        if not auto_create:
            display = select_extended(outputs, args.extended)
    if display:
        print(f"Selected {display}", flush=True)
    width = args.height * 16 // 9
    if args.check_capture:
        height = args.height
        if display and args.adaptive:
            x, y, right, bottom = display.bounds
            width, height = right-x, bottom-y
        with encoder(width, height, args.fps, display) as frames:
            frame = next(frames, None)
            if not frame:
                raise RuntimeError("No video received from the selected capture output")
            list(parameters(frame))
            print(f"Local H.264 capture passed ({len(frame)} bytes). No phone connection.")
        return
    serial = adb("get-serialno")
    if "package:" not in adb("shell", "pm", "path", PACKAGE):
        raise RuntimeError("Install the TabBridge USB viewer first")
    if args.adaptive:
        import win32api
        if display is None or adaptive.virtual_device(win32api, display.name):
            with monitor.session_lock():
                return adaptive_session(args, display, serial)
        if args.watch:
            raise RuntimeError("USB watch requires an Amyuni virtual display")
        print("Physical secondary display selected. Streaming video only.")
    for attempt in range(2):
        try:
            with connect() as conn, encoder(width, args.height, args.fps, display) as frames:
                stream(conn, frames, width, args.height, args.fps, args.seconds)
            return
        except TunnelLost:
            if attempt or adb("get-serialno") != serial:
                raise
            print("No viewer response. Reconnecting once to the same phone.", flush=True)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print("USB session stopped.")
    except (RuntimeError, OSError, subprocess.TimeoutExpired, ValueError) as error:
        raise SystemExit(f"Mirror stopped. {error}")
