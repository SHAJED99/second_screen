"""Windows Desktop Duplication -> H.264 -> USB -> Android MediaCodec."""

import argparse
from collections import deque
import contextlib
import itertools
import os
import re
import secrets
import select
import socket
import statistics
import struct
import subprocess
import threading
from time import perf_counter as monotonic, sleep

from pathlib import Path
import sys
import adaptive
import monitor
from displays import enumerate_displays, select_extended, refresh_extended

BUNDLE = Path(sys.executable).parent if getattr(sys, "frozen", False) else None
ADB = (BUNDLE if BUNDLE else Path(__file__).resolve().parents[2] / "packaging" / "adb" / "vendor") / "adb.exe"
FFMPEG = str(BUNDLE / "ffmpeg.exe") if BUNDLE else "ffmpeg"
target = None
ui_mode = False
safe_area = False
touch_enabled = True
stop_requested = threading.Event()
hidden = getattr(subprocess, "CREATE_NO_WINDOW", 0)


def check_cancel():
    if stop_requested.is_set():
        raise KeyboardInterrupt


def adb(*args):
    return run_adb(["-s", target] if target else ["-d"], *args)


def usb_adb(*args):
    return run_adb(["-d"], *args)


def run_adb(selector, *args):
    result = subprocess.run([str(ADB), *selector, *args], capture_output=True,
                            text=True, timeout=10, creationflags=hidden)
    if result.returncode:
        raise RuntimeError(result.stderr.strip() or "USB ADB command failed")
    return result.stdout.strip()


def phone_stream(command):
    """Run a command on the phone over a byte-exact stream.

    adb.exe reads its input as Windows text, where byte 26 means the end of the file.
    Talking to the adb server directly keeps every byte.
    """
    stream = socket.create_connection(
        ("127.0.0.1", int(os.environ.get("ANDROID_ADB_SERVER_PORT", 5037))), 10)
    try:
        stream.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        for service in (f"host:transport:{target}", f"exec:{command}"):
            data = service.encode()
            stream.sendall(b"%04x" % len(data) + data)
            if read_exact(stream, 4) != b"OKAY":
                raise ConnectionError("USB phone disconnected")
        return stream
    except BaseException:
        stream.close()
        raise


PACKAGE = "com.tabbridge.usbviewer"
AUD = b"\x00\x00\x00\x01\x09"
LIMIT = 4 * 1024 * 1024
FIRST_FRAME = 8     # Seconds an encoder may take to start,
NEXT_FRAME = 4      # and to deliver each later frame or restart.
OUTAGE = 15         # Seconds to wait for a lost display while Windows is unlocked.
STARTUP = 20        # The phone waits 30 s for the first picture.
BACKLOG = 15        # Frames the phone may owe before capture waits for it.
working = None      # The encoder that last delivered a frame.


class TunnelLost(RuntimeError):
    """The viewer could not establish the initial session."""


def access_units(pipe):
    """Strip FFmpeg's local streaming AVI framing. No next-frame lookahead."""
    def take(n):
        data = pipe.read(n)
        if len(data) != n:
            raise RuntimeError("Truncated encoder output")
        return data

    if take(12) != b"RIFF" + bytes([255])*4 + b"AVI ":
        raise RuntimeError("Expected streaming AVI")
    while True:
        tag, size = struct.unpack("<4sI", take(8))
        if tag == b"LIST" and size == 0xffffffff and take(4) == b"movi":
            break
        if size > LIMIT:
            raise RuntimeError("Invalid AVI header")
        take(size + (size & 1))
    while header := pipe.read(8):
        if len(header) != 8:
            raise RuntimeError("Truncated frame header")
        tag, size = struct.unpack("<4sI", header)
        if tag != b"00dc" or size > LIMIT:
            raise RuntimeError("Invalid encoder frame")
        if size:
            frame = take(size)
            if size & 1:
                take(1)
            yield frame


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
def connect(auto=False, wide_fps=0):
    token = secrets.token_hex(32)
    name = "tabbridge_" + secrets.token_hex(16)
    with forward(name) as port:
        result = adb("shell", "am", "start", "-W", "-n", PACKAGE + "/.ViewerActivity",
                     "--es", "socket", name, "--es", "token", token, "--ez", "adaptive", str(auto).lower(),
                     "--ei", "wideFps", str(wide_fps), "--ez", "resize", "true", "--ez", "gestures", str(auto and touch_enabled).lower())
        if "Error" in result or "Exception" in result:
            raise RuntimeError("Viewer failed to start. Check installation and unlock the phone.")
        check_cancel()
        with open_viewer(port, token) as conn:
            yield conn


def encoder_command(width, height, fps, display=None, backend="h264_qsv"):
    adapter, output = (display.adapter, display.output) if display else (0, 0)
    rotation = display.rotation if display else int(height > width)
    rotate = ("", "transpose=clock,", "hflip,vflip,", "transpose=cclock,")[rotation]
    graph = (f"ddagrab=output_idx={output}:framerate={fps}:draw_mouse=1,hwdownload,"
             f"format=bgra,{rotate}scale={width}:{height}:force_original_aspect_ratio=decrease:"
             f"force_divisible_by=2,pad={width}:{height}:(ow-iw)/2:(oh-ih)/2,format=nv12")
    devices = ["-init_hw_device", f"d3d11va=dx:{adapter}"]
    if backend == "h264_amf":
        codec = ["-c:v", backend, "-usage", "ultralowlatency", "-quality", "speed",
                 "-async_depth", "1", "-latency", "1", "-aud", "1"]
    elif backend == "libx264":
        codec = ["-c:v", "libx264", "-preset", "ultrafast", "-tune", "zerolatency",
                 "-x264-params", "aud=1:repeat-headers=1"]
    else:
        if adapter:
            devices += ["-init_hw_device", "d3d11va=arc:0"]
        devices += ["-init_hw_device", "qsv=q@arc" if adapter else "qsv=q@dx"]
        codec = ["-c:v", "h264_qsv", "-preset", "veryfast", "-async_depth", "1", "-aud", "1"]
    return [
        FFMPEG, "-nostdin", "-hide_banner", "-loglevel", "error",
        *devices,
        "-filter_hw_device", "dx", "-filter_complex", graph,
        *codec, "-bf", "0", "-g", str(fps), "-b:v", "12M",
        "-flush_packets", "1", "-f", "avi", "pipe:1",
    ]


def encoder_order(width, height, fps):
    # The runtime is only a hint. Driver support depends on the GPU and mode.
    amd = Path(os.environ.get("SystemRoot", "C:/Windows")) / "System32" / "amfrt64.dll"
    if amd.is_file():
        yield "h264_amf"
    # Large, high-rate frames can bottleneck on Quick Sync uploads.
    # Reserve software-first encoding for hosts with CPU headroom.
    prefer_cpu = (width * height >= 1920 * 1080 and fps == 60
                  and (os.cpu_count() or 1) >= 16)
    yield from (("libx264", "h264_qsv") if prefer_cpu else ("h264_qsv", "libx264"))


def watched(proc, frames, until):
    """Pass frames on, but end a stalled encoder and let Disconnect interrupt a read."""
    # After a pause, every encoder must be tried before the viewer gives up at 15 s.
    deadline = [min(until, monotonic() + (NEXT_FRAME if working else FIRST_FRAME))]

    def watch():
        while proc.poll() is None:
            if stop_requested.wait(.1) or monotonic() > deadline[0]:
                proc.kill()
                return
    threading.Thread(target=watch, daemon=True).start()
    while True:
        try:
            frame = next(frames, None)
        except RuntimeError:
            check_cancel()      # Disconnect ended it, so this is not a failure.
            raise
        if not frame:
            check_cancel()
            return
        deadline[0] = float("inf")  # The phone may be slow to take this frame.
        yield frame
        deadline[0] = monotonic() + NEXT_FRAME


def desktop_available():
    """False while Windows shows the lock screen or an administrator prompt."""
    import ctypes
    user = ctypes.WinDLL("user32")
    user.OpenInputDesktop.restype = ctypes.c_void_p
    user.CloseDesktop.argtypes = [ctypes.c_void_p]
    handle = user.OpenInputDesktop(0, False, 1)
    if handle:
        user.CloseDesktop(handle)
    return bool(handle)


@contextlib.contextmanager
def encoder(width, height, fps, display=None, until=float("inf")):
    global working
    order = list(encoder_order(width, height, fps))
    # A resize or rotation should not test unsuitable encoders again.
    order.sort(key=lambda backend: backend != working)
    for backend in order:
        command = encoder_command(width, height, fps, display, backend)
        with subprocess.Popen(command, stdout=subprocess.PIPE, creationflags=hidden) as proc:
            try:
                frames = watched(proc, access_units(proc.stdout), until)
                try:
                    first = next(frames)
                    list(parameters(first))
                except (RuntimeError, StopIteration):
                    check_cancel()
                    print(f"Encoder unavailable: {backend}", flush=True)
                    continue
                print(f"Encoder: {backend}", flush=True)
                working = backend
                if display and select_extended(enumerate_displays(), display.key) != display:
                    raise RuntimeError("Windows display layout changed. Start the session again.")
                yield itertools.chain([first], frames)
                return
            finally:
                proc.terminate()
    raise RuntimeError("Cannot capture or encode the active Windows desktop.")


def measurement(raw):
    # High bits of the initial width/height advertise landscape/portrait AVC support.
    w, h = struct.unpack(">HH", raw)
    return (w & 0x7fff, h & 0x7fff), (bool(w & 0x8000), bool(h & 0x8000))


def video_size(size, short, wide=(False, False)):
    """Fit AVC to the preset while retaining the full desktop for input."""
    width, height = size
    limit = 2400 if wide[height > width] else 1920
    scale = min(1, short / min(size), limit / max(size))
    return tuple(max(2, round(side * scale / 2) * 2) for side in (width, height))


def live_frames(display, fps, changes=None, short=720, wide=(False, False)):
    """Keep the viewer socket and monitor alive when Windows invalidates capture.

    Yields no frame while Windows is locked or its displays are changing.
    """
    retries = 0
    begun = monotonic()
    lost = None         # When a running picture stopped.
    started = paused = False
    pending = None
    while True:
        check_cancel()
        if lost and not paused and monotonic() - lost > 1:
            paused = True
            print("PAUSED", flush=True)
        if lost and not desktop_available():
            lost = monotonic()
            if not paused:
                paused = True
                print("PAUSED", flush=True)
            yield display, None
            stop_requested.wait(.5)
            continue
        try:
            current = refresh_extended(display)
            if changes:
                pending = changes.pop()
            if pending:
                current, _, _ = adaptive.configure(current, pending, short)
                pending = None
                display = current
            w,h = current.size
            if max(w,h)>4096:
                raise RuntimeError("Unsupported display size")
            if started:
                yield current, None
            with encoder(*video_size(current.size, short, wide), fps, current,
                         float("inf") if started else begun + STARTUP) as frames:
                checked = monotonic()
                for frame in frames:
                    if changes:
                        import win32api
                        viewport = changes.pop()
                        if adaptive.preferred(win32api, current.name, viewport, short) != current.size:
                            # Close DXGI before changing the Windows mode.
                            pending = viewport
                            display = current
                            break
                    if monotonic() - checked >= .25:
                        updated = refresh_extended(current)
                        if (current.key,current.size,current.rotation) != (updated.key,updated.size,updated.rotation):
                            break
                        current = updated
                        checked = monotonic()
                    retries = 0
                    lost = None
                    paused = False
                    started = True
                    yield current, frame
                else:
                    raise RuntimeError("Windows capture stopped")
            # Changing modes and restarting the encoder can take seconds.
            yield display, None
        except RuntimeError:
            retries += 1
            if started:
                lost = lost or monotonic()
                if monotonic() - lost > OUTAGE:
                    raise
                yield display, None
            elif retries >= 5 or monotonic() - begun > STARTUP:
                raise
            stop_requested.wait(.2)


class Feedback:
    """The viewer replies with each frame number after releaseOutputBuffer."""
    def __init__(self, display=None, changes=None):
        self.changes = changes
        self.display = display
        self.rotate = False
        self.failure = None
        self.paused = False     # No frames are being sent, so expect no replies.
        self.active = monotonic()
        self.drop = False       # A pause must not leave the mouse button held.
        self.pending = {}
        self.delay = deque(maxlen=3600)
        self.start = self.end = None
        self.count = self.size = 0
        self.closed = threading.Event()

    def sending(self, frame):
        if frame and self.paused:
            self.active = monotonic()
        self.paused = not frame
        self.drop = self.drop or not frame

    def receive(self, conn):
        pointer = None
        heard = monotonic()
        try:
            while True:
                ready = select.select([conn], [], [], .5)[0]
                if self.drop and not (pointer and pointer.held):
                    self.drop = False
                elif self.drop and desktop_available():
                    with contextlib.suppress(Exception):
                        pointer.release()
                if not ready:
                    if not self.paused and monotonic() - max(heard, self.active) >= 5:
                        raise RuntimeError("The phone stopped responding.")
                    continue
                heard = monotonic()
                index, = struct.unpack(">I", read_exact(conn, 4))
                if self.display and self.changes is not None and index == 0xfffffffd:
                    size = struct.unpack(">HH", read_exact(conn, 4))
                    print("VIEWPORT", *size, flush=True)
                    self.changes.append(size)
                    continue
                if index == 0xfffffffc:
                    raise RuntimeError("The phone could not play the video. Try 720p or 30 FPS.")
                if self.display and index == 0xfffffffe:
                    self.rotate = True
                    self.closed.set()
                    return
                if self.display and touch_enabled and index >= 0x80000000:
                    if self.paused or self.drop:
                        continue    # Windows would ignore it, even a release.
                    if pointer is None:
                        pointer = adaptive.Pointer(self.display)
                    pointer.display = self.display
                    try:
                        pointer.handle(index)
                    except Exception as error:
                        # Touch can fail during a prompt or layout change. Keep the picture.
                        print("Touch ignored:", error, flush=True)
                        with contextlib.suppress(Exception):
                            pointer.release()
                    continue
                known = self.pending.pop(index, None)
                if not known:
                    continue    # Sent before a format change.
                sent, size = known
                # No B-frames. A decoder reset may skip the tail of the previous mode.
                while next(iter(self.pending), index) < index:
                    self.pending.pop(next(iter(self.pending), None), None)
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


class StartupClosed(ConnectionError):
    """An authenticated viewer closed before returning a decoder name."""


def startup_reply(conn, length, stage):
    try:
        return read_exact(conn, length)
    except (ConnectionError, TimeoutError) as exc:
        raise StartupClosed(f"Viewer disconnected before {stage}") from exc


def stream(conn, frames, width, height, fps, seconds, display=None, changes=None, short=1080, wide=(False, False)):
    first = next(frames, None)
    if display and first:
        display, first = first
        width, height = video_size(display.size, short, wide)
    if not first:
        raise RuntimeError("No encoded video. Check FFmpeg and the active Windows desktop.")
    conn.sendall(struct.pack(">III", width, height, fps)
                 + b"".join(map(packet, parameters(first))))
    length, = struct.unpack(">H", startup_reply(conn, 2, "decoder setup"))
    decoder = startup_reply(conn, length, "decoder identification").decode()
    print(f"{width}x{height} @ {fps} fps -> {decoder}. Press Ctrl+C to stop.", flush=True)
    stats = Feedback(display, changes)
    reader = threading.Thread(target=stats.receive, args=(conn,), daemon=True)
    reader.start()
    start = monotonic()
    measured, previous_count, previous_size = start, 0, 0
    previous_area = False
    frame = first
    index = 0
    try:
        while not stats.closed.is_set():
            check_cancel()
            if ui_mode and not stats.paused and monotonic() - measured >= 1 and stats.delay:
                now = monotonic()
                elapsed = now - measured
                count, size = stats.count, stats.size
                rate = (count - previous_count) / elapsed
                mbps = (size - previous_size) * 8 / elapsed / 1e6
                delay = statistics.median(list(stats.delay)[-fps:])
                print(f"STATS {width} {height} {rate:.1f} {mbps:.1f} {delay:.0f}", flush=True)
                measured, previous_count, previous_size = now, count, size
            if seconds and monotonic() - start >= seconds:
                break
            # Let a slow phone catch up. Capture then skips to the newest picture
            # instead of queueing old ones.
            behind = monotonic()
            while frame and len(stats.pending) >= BACKLOG and not stats.closed.wait(.002):
                check_cancel()
                if monotonic() - behind > 8:
                    raise RuntimeError("Android decoder stopped responding")
            if stats.closed.is_set():
                break
            # ddagrab already paces capture. Forward each completed frame immediately.
            # Single-byte packets change the viewport without advancing the AVC sequence.
            area = safe_area
            if area != previous_area:
                conn.sendall(packet(bytes([area])))
                previous_area = area
            if stats.paused or not frame:
                measured, previous_count, previous_size = monotonic(), stats.count, stats.size
            stats.sending(frame)
            if frame:
                stats.pending[index] = (monotonic(), len(frame))
                conn.sendall(packet(frame))
                index += 1
            frame = next(frames, None)
            if not frame:
                raise RuntimeError("Encoder exited early")
            if display:
                display, frame = frame
                stats.display = display
                if not frame:
                    # Nothing to show for now. This keeps the viewer connected.
                    stats.pending.clear()   # Its decoder may hold these until video returns.
                    conn.sendall(packet(bytes([safe_area])))
                    continue
                if video_size(display.size, short, wide) != (width, height):
                    width, height = video_size(display.size, short, wide)
                    # Old frames may still be queued when the decoder switches formats.
                    # A zero-length unit announces a new decoder configuration.
                    stats.pending.clear()
                    conn.sendall(struct.pack(">IIII", 0,width,height,fps)
                                 + b"".join(map(packet, parameters(frame))))
    except KeyboardInterrupt:
        return False
    except ConnectionError:
        pass
    finally:
        with contextlib.suppress(OSError):
            conn.shutdown(socket.SHUT_RDWR)
        reader.join(timeout=2)
    if stats.failure:
        raise RuntimeError(str(stats.failure)) from stats.failure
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
        stop_requested.wait(2)
        check_cancel()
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
    startup_retried = False
    target = serial
    retries = 0
    deadline = monotonic() + args.seconds if args.seconds else None
    try:
        while not deadline or monotonic() < deadline:
            try:
                check_cancel()
                with connect(True, args.fps if args.height == 1080 and not startup_retried else 0) as conn:
                    local_port = conn.getpeername()[1]
                    viewport, wide = measurement(startup_reply(conn, 4, "screen measurement"))
                    print("VIEWPORT", *viewport, flush=True)
                    display = screen.attach(viewport, args.height)
                    display, w, h = adaptive.configure(display, viewport, args.height)
                    remaining = max(.01, deadline-monotonic()) if deadline else 0
                    changes = deque(maxlen=1)
                    with contextlib.closing(live_frames(display, args.fps, changes, args.height, wide)) as frames:
                        rotate = stream(conn, frames, w, h, args.fps, remaining, display, changes, args.height, wide)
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
                if isinstance(exc, StartupClosed) and not startup_retried and online():
                    startup_retried = True
                    check_cancel()
                    if usb_adb("get-serialno") != serial:
                        raise RuntimeError("USB device changed during decoder startup") from exc
                    print(f"RETRY {exc}", flush=True)
                    sleep(1)
                    continue
                if args.watch and (not online() or isinstance(exc, TunnelLost)):
                    wait_for_return(serial)
                    continue
                if retries >= 3 or (not isinstance(exc, TunnelLost) and online()):
                    raise
                retries += 1
                print("Waiting for the original phone...", flush=True)
                for _ in range(30):
                    sleep(1)
                    check_cancel()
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
    if args.extended == "mtt":
        adaptive.use_mtt = True
    if args.list_displays:
        for display in enumerate_displays():
            print(display)
        return
    display = None
    if args.adaptive and args.extended in ("amyuni", "mtt") and not args.check_capture:
        import win32api
        _, candidates = monitor.settled_layout(win32api)
        display = candidates[0] if candidates else None
    elif args.extended:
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
    check_cancel()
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
