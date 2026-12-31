"""Input Only: cross a Windows screen edge to use Android's own pointer and keyboard.

No video, viewer app or display driver. adb writes UHID events to /dev/uhid, and
Android removes the virtual device when that stream closes.
"""
from collections import deque
import contextlib
import ctypes as c
from ctypes import wintypes as w
import math
import re
import socket
import struct
import subprocess
import threading
from time import perf_counter

import h264

BLOCK = 512      # Each write must hold one whole UHID event.
CROSS = 10       # Pixels pushed past the Windows edge before control moves.
CORNER = 32      # Near the close button and taskbar corners, ask for a firmer push.
CORNER_CROSS = 200
RETURN = 25      # Phone pixels pushed past the phone's edge before control returns.
INSET = 60       # Phone pixels inside the edge, so the pointer is visible on arrival.
SLAM = 32767
TICK = .004      # Even spacing between movement reports, several for each frame drawn.
SETTLE = .045    # Android forgets a jump after 40 ms; moving sooner would surge.
FEEL = .9        # Phone density-independent pixels moved per Windows pixel.

DESCRIPTOR = bytes.fromhex(
    # Report 1: five buttons, 16-bit relative X/Y, wheel, horizontal wheel.
    "05010902a1010901a1008501050919012905150025017501950581027503950181"
    "01050109300931160180" "26ff7f7510950281060938158125" "7f750895018106"
    "050c0a380295018106c0c0"
    # Report 2: modifiers and six keys.
    "05010906a1018502050719e029e71500250175019508810295017508" "8101"
    "0507190029e7150026e700950675088100c0")

# Set 1 scan codes to USB HID keyboard usages.
KEYS = {0x01: 0x29, 0x0e: 0x2a, 0x0f: 0x2b, 0x1c: 0x28, 0x39: 0x2c, 0x0c: 0x2d,
        0x0d: 0x2e, 0x1a: 0x2f, 0x1b: 0x30, 0x2b: 0x31, 0x27: 0x33, 0x28: 0x34,
        0x29: 0x35, 0x33: 0x36, 0x34: 0x37, 0x35: 0x38, 0x3a: 0x39, 0x56: 0x64,
        0x57: 0x44, 0x58: 0x45, 0x46: 0x47, 0x37: 0x55, 0x4a: 0x56, 0x4e: 0x57,
        0x1d: 0xe0, 0x2a: 0xe1, 0x38: 0xe2, 0x36: 0xe5}
KEYS.update({0x02 + i: 0x1e + i for i in range(10)})
KEYS.update({0x3b + i: 0x3a + i for i in range(10)})
for _start, _letters in ((0x10, "qwertyuiop"), (0x1e, "asdfghjkl"), (0x2c, "zxcvbnm")):
    KEYS.update({_start + i: 4 + ord(ch) - 97 for i, ch in enumerate(_letters)})
KEYS.update(zip((0x4f, 0x50, 0x51, 0x4b, 0x4c, 0x4d, 0x47, 0x48, 0x49, 0x52, 0x53),
                range(0x59, 0x64)))
EXTENDED = {0x1c: 0x58, 0x35: 0x54, 0x1d: 0xe4, 0x38: 0xe6, 0x5b: 0xe3, 0x5c: 0xe7,
            0x5d: 0x65, 0x37: 0x46, 0x52: 0x49, 0x47: 0x4a, 0x49: 0x4b, 0x53: 0x4c,
            0x4f: 0x4d, 0x51: 0x4e, 0x4d: 0x4f, 0x4b: 0x50, 0x50: 0x51, 0x48: 0x52}


def usage(scan, extended):
    # Num Lock and Pause are the reverse of their extended flags in Windows hooks.
    if scan == 0x45:
        return 0x53 if extended else 0x48
    return (EXTENDED if extended else KEYS).get(scan)


def event(kind, payload):
    return (struct.pack("<I", kind) + payload).ljust(BLOCK, b"\0")


def create_event():
    info = struct.pack("<HHIIII", len(DESCRIPTOR), 3, 0x18d1, 0x5b01, 1, 0)
    return event(11, b"TabBridge Input".ljust(256, b"\0") + info + DESCRIPTOR)


def report(data):
    return event(12, struct.pack("<H", len(data)) + data)


def pointer(buttons, dx, dy, wheel=0, pan=0):
    return struct.pack("<BBhhbb", 1, buttons, dx, dy, clamp(wheel, 127), clamp(pan, 127))


def clamp(value, limit):
    return max(-limit, min(limit, value))


def classic(scale=1.0, low=500.0, high=3000.0, gain=3.0):
    """Android 14 and older."""
    def ratio(speed):
        return scale * (1 + min(1, max(0, (speed * scale - low) / (high - low))) * (gain - 1))
    return ratio


def ballistic(sensitivity=0):
    """Android 15 and newer: gain by speed in mm/s for an assumed 800 counts per inch."""
    common = .064 * (1, 2, 4, 6, 7, 8, 9, 10, 11, 12, 13, 14, 16, 18, 20)[sensitivity + 7]

    def ratio(speed):
        speed *= 25.4 / 800
        for limit, base, reciprocal in ((32.002, 3.19, 0), (52.83, 4.79, -51.254),
                                        (119.124, 7.28, -182.737), (math.inf, 15.04, -1107.556)):
            if speed <= limit:
                return common * (base + (reciprocal / speed if reciprocal else 0))
    return ratio


class Curve:
    """Android's pointer acceleration, run in step with the phone so it can be cancelled.

    Mirrors VelocityControl and the 100 ms least-squares VelocityTracker. Without this,
    Windows and Android both accelerate and the pointer surges.
    """
    def __init__(self, ratio):
        self.ratio = ratio      # Phone pixels per count at a speed in counts per second.
        self.history = []

    def after(self, now, dx, dy):
        """Movement history if this report were sent now."""
        if self.history and now - self.history[-1][0] >= .04:
            return [(now, dx, dy)]
        x, y = self.history[-1][1:] if self.history else (0, 0)
        return [*self.history, (now, x + dx, y + dy)][-20:]

    def factor(self, history):
        now = history[-1][0]
        points = [(t - now, x, y) for t, x, y in history if now - t <= .1]
        return self.ratio(math.hypot(slope(points, 1), slope(points, 2)))

    def send(self, now, dx, dy):
        """Record a report and return how far the phone pointer moves."""
        self.history = self.after(now, dx, dy)
        factor = self.factor(self.history)
        return dx * factor, dy * factor

    def counts(self, now, x, y):
        """The report that moves the phone pointer by x, y pixels."""
        low, high = self.ratio(0), self.ratio(1e9)
        for _ in range(14):     # Sending less also lowers the gain, so narrow in on the match.
            factor = (low + high) / 2
            if self.factor(self.after(now, x / factor, y / factor)) > factor:
                low = factor
            else:
                high = factor
        return round(clamp(x / factor, SLAM)), round(clamp(y / factor, SLAM))


def slope(points, axis):
    """Speed at the newest point, from the same fit Android uses."""
    if len(points) < 2:
        return 0.0
    if len(points) == 2:
        (a, *p), (b, *q) = points
        return (q[axis - 1] - p[axis - 1]) / (b - a) if b > a else 0.0
    n = len(points)
    base = points[-1][axis]
    times = [p[0] for p in points]
    values = [p[axis] - base for p in points]
    t1, y1 = sum(times), sum(values)
    t2 = sum(t * t for t in times)
    sxx = t2 - t1 * t1 / n
    sxy = sum(t * v for t, v in zip(times, values)) - t1 * y1 / n
    sxx2 = sum(t ** 3 for t in times) - t1 * t2 / n
    sx2y = sum(t * t * v for t, v in zip(times, values)) - t2 * y1 / n
    sx2x2 = sum(t ** 4 for t in times) - t2 * t2 / n
    bottom = sxx * sx2x2 - sxx2 * sxx2
    return (sxy * sx2x2 - sx2y * sxx2) / bottom if bottom else 0.0


class Control:
    """Decides which side owns the input. Handlers return True to hide it from Windows.

    `x` is the phone pointer's distance from the shared edge and `y` its height.
    """
    def __init__(self, send, side="right", size=(1080, 2400), speed=1.0, notify=lambda phone: None):
        self.send, self.side, self.size = send, side, size
        self.speed, self.notify = speed, notify
        self.lock = threading.RLock()
        self.phone = False
        self.keys, self.buttons = [], set()
        self.windows_down, self.owed = set(), set()
        self.wheel = [0, 0]
        self.push = 0
        self.corner = False
        self.clamped = False, False     # Whether the phone's edge cut the last movement short.
        self.turned = None      # A rotation waiting for the drag to end.
        self.x = self.y = 0.0
        self.desktop = (0, 0, 1, 1)
        self.back = None        # Where to show the Windows pointer after returning.
        self.moved = 0.0        # When the pointer last moved near or on the phone.

    def outward(self, dx):
        """Movement from Windows towards the phone."""
        return dx if self.side == "right" else -dx

    def move(self, point, cursor, desktop):
        left, top, right, bottom = desktop
        with self.lock:
            if self.phone:
                dx, dy = point[0] - cursor[0], point[1] - cursor[1]
                if dx or dy:
                    self.moved = perf_counter()
                    self.track(dx * self.speed, dy * self.speed)
                return True
            past = point[0] - right + 1 if self.side == "right" else left - point[0]
            if past > -300:
                self.moved = perf_counter()
            if past < 0 or any(k[0] == "button" for k in self.windows_down):
                self.push = 0
                return False
            # A pause or vertical step while resting on the edge keeps the push.
            corner = not top + CORNER <= point[1] < bottom - CORNER
            if corner != self.corner:
                self.corner, self.push = corner, 0
            self.push += past
            if self.push < (CORNER_CROSS if corner else CROSS):
                return False
            self.desktop = desktop
            self.enter((point[1] - top) / (bottom - top))
            return True

    def enter(self, height=.5):
        """Appear just inside the shared edge, at the height the pointer left Windows."""
        self.phone, self.push, self.back = True, 0, None
        self.moved = perf_counter()
        self.x = float(INSET)
        self.y = min(1, max(0, height)) * (self.size[1] - 1)
        self.place()
        self.notify(True)

    def park(self):
        """Rest in the corner of the shared edge, so the next arrival is one exact jump."""
        self.send(("park", self.outward(1)))

    def place(self):
        self.send(("place", self.outward(1) * self.x, self.y))

    def resize(self, size):
        """The phone rotated and moved its pointer. Put it back; a held button waits."""
        with self.lock:
            if not size:
                return
            self.turned = size if self.buttons else None
            if size == self.size or self.buttons:
                return
            self.x *= size[0] / self.size[0]
            self.y *= size[1] / self.size[1]
            self.size = size
            self.park()
            if self.phone:
                self.place()

    def track(self, dx, dy):
        x, y = self.x + self.outward(dx), self.y + dy
        clamped = not 0 <= x < self.size[0], not 0 <= y < self.size[1]
        if any(old and not new for old, new in zip(self.clamped, clamped)):
            self.send(("split",))   # Joined with the push, coming back would cancel out.
        self.clamped = clamped
        self.mouse(dx, dy)
        self.x, self.y = x, min(self.size[1] - 1, max(0, y))
        if self.outward(dx) > 0 or self.buttons:
            self.push = 0
        if self.x >= 0:
            self.x = min(self.size[0] - 1, self.x)
            return
        if not self.buttons:
            self.push -= self.x
        self.x = 0.0
        if self.push >= RETURN:
            left, top, right, bottom = self.desktop
            self.leave()
            self.back = (right - 2 if self.side == "right" else left + 1,
                         top + round(self.y / (self.size[1] - 1) * (bottom - top - 1)))

    def leave(self):
        with self.lock:
            if not self.phone:
                return
            self.phone, self.push = False, 0
            # Windows never saw these go down, so it must not see them come up.
            self.owed |= {("key", k) for k in self.keys} | {("button", b) for b in self.buttons}
            self.keys, self.buttons, self.wheel = [], set(), [0, 0]
            self.mouse(0, 0)
            self.keyboard()
            self.park()
            self.notify(False)

    def button(self, number, down):
        with self.lock:
            hidden = self.route(("button", number), down)
            if hidden is not None:
                return hidden
            (self.buttons.add if down else self.buttons.discard)(number)
            self.mouse(0, 0)
            if self.turned:
                self.resize(self.turned)
            return True

    def key(self, scan, extended, down):
        code = usage(scan, extended)
        with self.lock:
            if code is None:
                # Media keys, and the fake Ctrl Windows adds to AltGr.
                return self.phone and scan & 0x200 != 0
            hidden = self.route(("key", code), down)
            if hidden is not None:
                return hidden
            if down and code == 0x2c and {0xe0, 0xe4} & set(self.keys) and {0xe2, 0xe6} & set(self.keys):
                self.leave()
                self.owed.add(("key", code))
                return True
            if down and code not in self.keys:
                self.keys.append(code)
                self.keyboard()
            elif not down and code in self.keys:
                self.keys.remove(code)
                self.keyboard()
            return True

    def route(self, item, down):
        """Handle presses that began on the other side. None means send to the phone."""
        if item in self.owed:
            if not down:
                self.owed.discard(item)
            return True
        if item in self.windows_down:
            if not down:
                self.windows_down.discard(item)
                return False
            return self.phone
        if self.phone:
            return None
        if down:
            self.windows_down.add(item)
        return False

    def scroll(self, delta, horizontal=False):
        with self.lock:
            if not self.phone:
                return False
            self.wheel[horizontal] += delta
            steps = int(self.wheel[horizontal] / 120)
            self.wheel[horizontal] -= steps * 120
            if steps:
                self.mouse(0, 0, *((0, steps) if horizontal else (steps, 0)))
            return True

    def mouse(self, dx, dy, wheel=0, pan=0):
        self.send((sum(1 << b for b in self.buttons), dx, dy, wheel, pan))

    def keyboard(self):
        modifiers = sum(1 << k - 0xe0 for k in self.keys if k >= 0xe0)
        keys = [k for k in self.keys if k < 0xe0][-6:]
        self.send(bytes([2, modifiers, 0, *keys]).ljust(9, b"\0"))


class Link:
    """Writes reports in order and joins queued movement so the pointer never lags."""
    def __init__(self, curve):
        self.curve = curve
        self.queue = deque()
        self.ready = threading.Condition()
        self.closed = threading.Event()
        # toybox dd regroups arbitrary USB chunks into one write per event.
        self.stream = h264.phone_stream("dd ibs=4096 obs=512 of=/dev/uhid")
        try:
            self.stream.sendall(create_event())
            self.stream.settimeout(1)
            self.stream.recv(BLOCK)     # dd only speaks when it stops.
        except TimeoutError:
            self.stream.settimeout(None)
        except OSError:
            self.stream.close()
            raise ConnectionError("USB phone disconnected") from None
        else:
            self.stream.close()
            if not h264.online():
                raise ConnectionError("USB phone disconnected")
            raise RuntimeError("This phone does not allow a virtual mouse and keyboard over USB debugging.")
        threading.Thread(target=self.watch, daemon=True).start()
        self.writer = threading.Thread(target=self.write, daemon=True)
        self.writer.start()

    def watch(self):
        with contextlib.suppress(OSError):
            self.stream.recv(BLOCK)
        self.closed.set()

    def send(self, item):
        with self.ready:
            last = self.queue[-1] if self.queue else None
            # Clicks and wheel steps stay separate, so none lands in the wrong place.
            if self.moving(item) and self.moving(last) and item[0] == last[0]:
                # The writer already knows about this movement; waking it would upset the beat.
                self.queue[-1] = (item[0], item[1] + last[1], item[2] + last[2], 0, 0)
                return
            self.queue.append(item)
            self.ready.notify()

    def write(self):
        """Send movement on an even beat; everything else goes out at once, in order."""
        x = y = 0.0      # Movement still owed to the phone.
        buttons = 0
        due = 0.0
        owed = False     # The last report could not carry all of it.
        try:
            while True:
                with self.ready:
                    while not self.queue and not owed:
                        self.ready.wait()
                    item = self.queue[0] if self.queue else None
                    wait = due - perf_counter()
                    # Movement keeps the beat unless something behind it is waiting.
                    if wait > 0 and (not self.queue or self.moving(item) and len(self.queue) == 1
                                     or isinstance(item, tuple) and item[0] == "place"):
                        self.ready.wait(wait)
                        continue
                    retry = not self.queue
                    item = (buttons, 0, 0, 0, 0) if retry else self.queue.popleft()
                if item is None:
                    return
                now = perf_counter()
                if isinstance(item, bytes):
                    self.stream.sendall(report(item))
                    continue
                if item[0] == "park":
                    x, y, owed = 0.0, 0.0, False
                    self.curve.send(now, -SLAM * item[1], -SLAM)
                    self.stream.sendall(report(pointer(buttons, -SLAM * item[1], -SLAM)))
                    due = now + SETTLE
                    continue
                if item[0] == "split":
                    continue
                if item[0] == "place":
                    item = (buttons, *item[1:], 0, 0)
                buttons, dx, dy, wheel, pan = item
                if not retry and not self.moving(item):
                    self.stream.sendall(report(pointer(buttons, 0, 0, wheel, pan)))
                    continue
                x, y = x + dx, y + dy
                move = self.curve.counts(now, x, y)
                owed = False
                if any(move):
                    self.stream.sendall(report(pointer(buttons, *move)))
                    done = self.curve.send(now, *move)
                    x, y = x - done[0], y - done[1]
                    due = now + TICK
                    owed = max(abs(x), abs(y)) >= 1
        except OSError:
            self.closed.set()

    @staticmethod
    def moving(item):
        """Movement alone, without a click or wheel step."""
        return (isinstance(item, tuple) and len(item) == 5 and any(item[1:3])
                and not any(item[3:]))

    def close(self):
        with self.ready:
            self.queue.append(None)
            self.ready.notify()
        self.writer.join(2)
        with contextlib.suppress(OSError):
            # adb keeps dd open for two more seconds, so remove the device first.
            self.stream.settimeout(1)
            self.stream.sendall(event(1, b""))
            self.stream.shutdown(socket.SHUT_RDWR)
        self.stream.close()


def pointer_curve():
    text = h264.adb("shell", "getprop ro.build.version.sdk; settings get system pointer_speed; "
                    "settings get system mouse_pointer_acceleration_enabled; "
                    "dumpsys input | grep -m1 PointerVelocityControlParameters; true")
    sdk, speed, accelerated, *rest = text.splitlines()
    if int(sdk) >= 35:
        sensitivity = int(speed) if re.fullmatch(r"-?[0-7]", speed.strip()) else 0
        if int(sdk) >= 36 and accelerated.strip() == "0":
            return lambda speed: 1 + (sensitivity + 7) * 2.5 / 14
        return ballistic(sensitivity)
    found = dict(re.findall(r"(\w+)=([\d.]+)", " ".join(rest)))
    names = "scale", "lowThreshold", "highThreshold", "acceleration"
    return classic(*(float(found[n]) for n in names)) if all(n in found for n in names) else classic()


# Mirroring tools add displays, sometimes ahead of the phone's own display 0.
SIZE = ("dumpsys window displays | sed -n '/Display: mDisplayId=0/,/Display: mDisplayId=[1-9]/p' | "
        "grep -oE 'cur=[0-9]+x[0-9]+|mCurrentRotation=[A-Z_0-9]+' | head -2")


def screen_size(command=SIZE):
    """Width, height and rotation. Turning upside down moves the pointer but keeps the size."""
    try:
        text = h264.adb("shell", command)
    except (RuntimeError, subprocess.TimeoutExpired):
        return None
    match = re.search(r"cur=(\d+)x(\d+)", text)
    turn = re.search(r"mCurrentRotation=\w+", text)
    return (int(match[1]), int(match[2]), turn and turn[0]) if match else None


def follow(control, entered, finished):
    """Wake the phone on arrival and notice rotation, only while the pointer is in use."""
    checked = -10
    while not finished.wait(.03):
        now = perf_counter()
        if entered.is_set():
            entered.clear()
            control.resize(screen_size("input keyevent KEYCODE_WAKEUP; " + SIZE))
        elif now - checked >= 3 and (control.phone or now - control.moved < 3):
            control.resize(screen_size())
        else:
            continue
        checked = perf_counter()


class MouseHook(c.Structure):
    _fields_ = [("pt", w.POINT), ("data", w.DWORD), ("flags", w.DWORD),
                ("time", w.DWORD), ("extra", c.c_size_t)]


class KeyHook(c.Structure):
    _fields_ = [("vk", w.DWORD), ("scan", w.DWORD), ("flags", w.DWORD),
                ("time", w.DWORD), ("extra", c.c_size_t)]


BUTTONS = {0x201: (0, True), 0x202: (0, False), 0x204: (1, True), 0x205: (1, False),
           0x207: (2, True), 0x208: (2, False)}


def capture(control, closed, feel):
    """Run the Windows hooks until the session is cancelled or the link closes."""
    user = c.WinDLL("user32", use_last_error=True)
    callback = c.WINFUNCTYPE(c.c_ssize_t, c.c_int, w.WPARAM, w.LPARAM)
    user.CallNextHookEx.argtypes = [w.HHOOK, c.c_int, w.WPARAM, w.LPARAM]
    user.CallNextHookEx.restype = c.c_ssize_t
    user.SetWindowsHookExW.argtypes = [c.c_int, callback, w.HINSTANCE, w.DWORD]
    user.SetWindowsHookExW.restype = w.HHOOK
    user.UnhookWindowsHookEx.argtypes = [w.HHOOK]
    user.MonitorFromPoint.argtypes = [w.POINT, w.DWORD]
    user.MonitorFromPoint.restype = w.HMONITOR
    user.GetMonitorInfoW.argtypes = [w.HMONITOR, c.c_void_p]
    dpi_for = c.windll.shcore.GetDpiForMonitor
    dpi_for.argtypes = [w.HMONITOR, c.c_int, c.POINTER(w.UINT), c.POINTER(w.UINT)]

    def mouse(code, message, address):
        hidden = False
        if code == 0:
            info = MouseHook.from_address(address)
            if message == 0x200:
                cursor = w.POINT()
                user.GetCursorPos(c.byref(cursor))
                screen = user.MonitorFromPoint(cursor, 2)
                area = (w.LONG * 10)(40)        # MONITORINFO: size, monitor, work area, flags.
                user.GetMonitorInfoW(screen, area)
                left, top, right, bottom = area[1:5]
                beyond = right if control.side == "right" else left - 1
                if not control.phone and any(user.MonitorFromPoint(w.POINT(beyond, y), 0)
                                             for y in (cursor.y, info.pt.y)):
                    left, right = -1 << 20, 1 << 20     # Another monitor continues here.
                before = control.phone
                hidden = control.move((info.pt.x, info.pt.y), (cursor.x, cursor.y),
                                      (left, top, right, bottom))
                if control.phone and not before:
                    dpi = w.UINT(96)
                    dpi_for(screen, 0, c.byref(dpi), c.byref(w.UINT()))
                    control.speed = feel * 96 / dpi.value
                back, control.back = control.back, None
                if back:
                    user.SetCursorPos(*back)
            elif message in BUTTONS:
                hidden = control.button(*BUTTONS[message])
            elif message in (0x20b, 0x20c):
                hidden = control.button(2 + (info.data >> 16), message == 0x20b)
            elif message in (0x20a, 0x20e):
                hidden = control.scroll(c.c_short(info.data >> 16).value, message == 0x20e)
        return 1 if hidden else user.CallNextHookEx(None, code, message, address)

    def key(code, message, address):
        hidden = False
        if code == 0:
            info = KeyHook.from_address(address)
            if info.vk != 0xe7:  # VK_PACKET carries text, not a scan code.
                hidden = control.key(info.scan, bool(info.flags & 1), not info.flags & 0x80)
        return 1 if hidden else user.CallNextHookEx(None, code, message, address)

    procedures = callback(mouse), callback(key)
    hooks = []
    c.windll.winmm.timeBeginPeriod(1)
    try:
        for kind, procedure in zip((14, 13), procedures):
            hook = user.SetWindowsHookExW(kind, procedure, None, 0)
            if not hook:
                raise RuntimeError("Windows blocked mouse and keyboard capture.")
            hooks.append(hook)
        message = w.MSG()
        while not closed.is_set():
            h264.check_cancel()
            user.MsgWaitForMultipleObjects(0, None, False, 50, 0x4ff)
            while user.PeekMessageW(c.byref(message), None, 0, 0, 1):
                pass
    finally:
        for hook in hooks:
            user.UnhookWindowsHookEx(hook)
        c.windll.winmm.timeEndPeriod(1)


def session(side):
    link = Link(Curve(pointer_curve()))
    finished = threading.Event()
    entered = threading.Event()
    try:
        size = screen_size() or (1080, 2400, None)
        density = int(re.findall(r"\d+", h264.adb("shell", "wm", "density"))[-1])
        feel = FEEL * density / 160

        def notify(phone):
            if phone:
                entered.set()
            print("INPUT PHONE" if phone else "INPUT WINDOWS", flush=True)
        control = Control(link.send, side, size, feel, notify)
        control.park()
        threading.Thread(target=follow, args=(control, entered, finished), daemon=True).start()
        print("INPUT WINDOWS", flush=True)
        try:
            capture(control, link.closed, feel)
        finally:
            control.leave()
    finally:
        finished.set()
        link.close()


def wait_for_phone():
    """Resume with the same phone, even while it is locked."""
    if not h264.online():
        print("Waiting for the same USB phone.", flush=True)
    while True:
        h264.stop_requested.wait(1)
        h264.check_cancel()
        if h264.online():
            return


def run(side):
    import win32api
    import win32event
    c.windll.user32.SetProcessDpiAwarenessContext(c.c_void_p(-4))
    mutex = win32event.CreateMutex(None, False, r"Local\TabBridgeInputSession")
    try:
        if win32api.GetLastError() == 183:
            raise RuntimeError("Another TabBridge input session is running")
        while True:
            try:
                session(side)
            except (ConnectionError, RuntimeError, subprocess.TimeoutExpired):
                if h264.online():
                    raise
            wait_for_phone()
    finally:
        mutex.Close()
