"""Input Only: cross a Windows screen edge to use Android's own pointer and keyboard.

No video, viewer app or display driver. adb writes UHID events to /dev/uhid, and
Android removes the virtual device when that stream closes.
"""
from collections import deque
import contextlib
import ctypes as c
from ctypes import wintypes as w
import re
import struct
import subprocess
import threading
from time import monotonic, sleep

import h264

BLOCK = 512      # Each write must hold one whole UHID event.
CROSS = 10       # Pixels pushed past the Windows edge before control moves.
CORNER = 32      # Near the close button and taskbar corners, ask for a firmer push.
CORNER_CROSS = 200
RETURN = 25      # Movement against the phone's edge before control returns.
INSET = 60       # Phone pixels inside the edge, so the pointer is visible on arrival.
SLAM = 32767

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


def clamp(value, limit):
    return max(-limit, min(limit, value))


class Control:
    """Decides which side owns the input. Handlers return True to hide it from Windows.

    `far` is an upper bound on the phone pointer's distance from the shared edge.
    Android accelerates the pointer, so moves alone give a bound, not a position.
    """
    def __init__(self, send, side="right", span=2400, gain=3.0, scale=1.0, notify=lambda phone: None):
        self.send, self.side, self.span = send, side, span
        self.gain, self.scale, self.notify = gain, scale, notify
        self.lock = threading.RLock()
        self.phone = False
        self.keys, self.buttons = [], set()
        self.windows_down, self.owed = set(), set()
        self.wheel = [0, 0]
        self.push = 0
        self.far = self.away = 0.0
        self.seeking = False
        self.size = None  # Phone width and height in its current rotation.

    def outward(self, dx):
        """Movement from Windows towards the phone."""
        return dx if self.side == "right" else -dx

    def move(self, point, cursor, desktop):
        left, top, right, bottom = desktop
        with self.lock:
            if self.phone:
                dx, dy = point[0] - cursor[0], point[1] - cursor[1]
                if dx or dy:
                    self.mouse(dx, dy)
                    self.track(self.outward(dx))
                return True
            past = point[0] - right + 1 if self.side == "right" else left - point[0]
            if past < 0 or any(k[0] == "button" for k in self.windows_down):
                self.push = 0
                return False
            # A pause or vertical step while resting on the edge keeps the push.
            self.push += past
            corner = not top + CORNER <= point[1] < bottom - CORNER
            if self.push < (CORNER_CROSS if corner else CROSS):
                return False
            self.enter((point[1] - top) / (bottom - top))
            return True

    def enter(self, height=.5):
        """Appear just inside the shared edge, at the height the pointer left Windows."""
        self.phone, self.push = True, 0
        # After the jump to a corner, Android applies its full gain to the next report.
        gain = self.scale * self.gain
        inward = 1 if self.side == "right" else -1
        self.mouse(-SLAM * inward, -SLAM if self.size else 0)
        down = clamp(height, 1) * self.size[1] / gain if self.size else 0
        self.mouse(round(INSET / gain) * inward, round(max(0, down)))
        self.far, self.away = INSET + gain, 0.0
        self.seeking = False
        self.notify(True)

    def leave(self):
        with self.lock:
            if not self.phone:
                return
            self.phone, self.push, self.seeking = False, 0, False
            # Windows never saw these go down, so it must not see them come up.
            self.owed |= {("key", k) for k in self.keys} | {("button", b) for b in self.buttons}
            self.keys, self.buttons, self.wheel = [], set(), [0, 0]
            self.mouse(0, 0)
            self.keyboard()
            self.notify(False)

    def track(self, outward):
        if outward > 0:
            step = outward * self.scale * self.gain
            self.far = min(self.span, self.far + step)
            self.away += step
            self.push = 0
            self.seeking = False
        elif outward < 0:
            if self.far > 0:
                self.far = max(0.0, self.far + outward * self.scale)
                self.seeking = True
            else:
                self.push -= outward
                if self.push >= RETURN and not self.buttons:
                    self.leave()

    def measured(self, distance, away):
        """Apply a pointer reading. `away` is self.away from before it was taken."""
        with self.lock:
            if self.phone:
                self.far = min(self.far, max(0.0, distance) + self.away - away)

    def button(self, number, down):
        with self.lock:
            hidden = self.route(("button", number), down)
            if hidden is not None:
                return hidden
            (self.buttons.add if down else self.buttons.discard)(number)
            self.mouse(0, 0)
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
    def __init__(self):
        self.queue = deque()
        self.ready = threading.Condition()
        self.closed = threading.Event()
        # toybox dd regroups arbitrary USB chunks into one write per event.
        self.process = subprocess.Popen(
            [str(h264.ADB), "-s", h264.target, "shell", "-T",
             "dd ibs=4096 obs=512 of=/dev/uhid"],
            stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            bufsize=0, creationflags=h264.hidden)
        try:
            self.process.stdin.write(create_event())
            self.process.wait(1)
        except subprocess.TimeoutExpired:
            pass
        except OSError:
            self.process.wait(5)
        if self.process.poll() is not None:
            if not h264.online():
                raise ConnectionError("USB phone disconnected")
            raise RuntimeError("This phone does not allow a virtual mouse and keyboard over USB debugging.")
        threading.Thread(target=self.watch, daemon=True).start()
        self.writer = threading.Thread(target=self.write, daemon=True)
        self.writer.start()

    def watch(self):
        self.process.wait()
        self.closed.set()

    def send(self, item):
        with self.ready:
            last = self.queue[-1] if self.queue else None
            if (isinstance(item, tuple) and isinstance(last, tuple) and item[0] == last[0]
                    and abs(last[1]) < SLAM and abs(item[1]) < SLAM):
                item = (item[0], *(a + b for a, b in zip(last[1:], item[1:])))
                self.queue.pop()
            self.queue.append(item)
            self.ready.notify()

    def write(self):
        try:
            while True:
                with self.ready:
                    while not self.queue:
                        self.ready.wait()
                    item = self.queue.popleft()
                if item is None:
                    return
                if isinstance(item, tuple):
                    buttons, dx, dy, wheel, pan = item
                    item = struct.pack("<BBhhbb", 1, buttons, clamp(dx, SLAM), clamp(dy, SLAM),
                                       clamp(wheel, 127), clamp(pan, 127))
                self.process.stdin.write(report(item))
                sleep(.004)
        except OSError:
            self.closed.set()

    def close(self):
        with self.ready:
            self.queue.append(None)
            self.ready.notify()
        self.writer.join(2)
        with contextlib.suppress(OSError):
            self.process.stdin.close()
        try:
            self.process.wait(3)
        except subprocess.TimeoutExpired:
            self.process.kill()


def pointer_distance(side):
    """Pixels from the shared edge to Android's drawn pointer, or None if not reported.

    The drawn image is offset by its hotspot, so compare this with a reading at the edge.
    """
    command = "dumpsys SurfaceFlinger | grep -A8 -E '^[+] .*[(]Sprite'"
    if side == "left":  # The shared edge is the right one, which moves with rotation.
        command += "; dumpsys window displays | grep -m1 -o 'cur=[0-9]*x'"
    try:
        text = h264.adb("shell", command)
    except (RuntimeError, subprocess.TimeoutExpired):
        return None
    found = re.findall(r"pos=\((-?[\d.]+),", text)
    if len(found) != 1:
        return None
    if side == "right":
        return float(found[0])
    width = re.search(r"cur=(\d+)x", text)
    return int(width[1]) - float(found[0]) if width else None


def pointer_settings():
    text = h264.adb("shell", "dumpsys input | grep -m1 PointerVelocityControlParameters")
    match = re.search(r"scale=([\d.]+).*acceleration=([\d.]+)", text)
    return tuple(map(float, match.groups())) if match else (1.0, 3.0)


def calibrate(link, side):
    """Rest the phone pointer on the shared edge once to learn its drawn offset."""
    previous = None
    for _ in range(6):
        link.send((0, -SLAM if side == "right" else SLAM, 0, 0, 0))
        sleep(.15)
        # Android first reports a new pointer at a placeholder position.
        distance = pointer_distance(side)
        if distance is not None and distance == previous:
            return distance
        previous = distance
    return None


def screen_size():
    try:
        text = h264.adb("shell", "dumpsys window displays | grep -m1 -oE 'cur=[0-9]+x[0-9]+'")
    except (RuntimeError, subprocess.TimeoutExpired):
        return None
    match = re.search(r"cur=(\d+)x(\d+)", text)
    return tuple(map(int, match.groups())) if match else None


def wake():
    with contextlib.suppress(RuntimeError, subprocess.TimeoutExpired):
        h264.adb("shell", "input", "keyevent", "KEYCODE_WAKEUP")


def locate(control, link, entered, finished):
    """Read the real pointer position only while it heads for the shared edge."""
    origin = None
    checked = -10
    while not finished.wait(.03):
        if entered.is_set():
            entered.clear()
            wake()
        if not control.phone:
            if monotonic() - checked >= 3:
                control.size = screen_size() or control.size
                if origin is None:
                    origin = calibrate(link, control.side)
                    if control.phone:  # The user crossed during the reading.
                        origin = None
                checked = monotonic()
        elif origin is not None and control.seeking:
            away = control.away
            distance = pointer_distance(control.side)
            if distance is not None:
                control.measured(distance - origin, away)


class MouseHook(c.Structure):
    _fields_ = [("pt", w.POINT), ("data", w.DWORD), ("flags", w.DWORD),
                ("time", w.DWORD), ("extra", c.c_size_t)]


class KeyHook(c.Structure):
    _fields_ = [("vk", w.DWORD), ("scan", w.DWORD), ("flags", w.DWORD),
                ("time", w.DWORD), ("extra", c.c_size_t)]


BUTTONS = {0x201: (0, True), 0x202: (0, False), 0x204: (1, True), 0x205: (1, False),
           0x207: (2, True), 0x208: (2, False)}


def capture(control, closed):
    """Run the Windows hooks until the session is cancelled or the link closes."""
    user = c.WinDLL("user32", use_last_error=True)
    callback = c.WINFUNCTYPE(c.c_ssize_t, c.c_int, w.WPARAM, w.LPARAM)
    user.CallNextHookEx.argtypes = [w.HHOOK, c.c_int, w.WPARAM, w.LPARAM]
    user.CallNextHookEx.restype = c.c_ssize_t
    user.SetWindowsHookExW.argtypes = [c.c_int, callback, w.HINSTANCE, w.DWORD]
    user.SetWindowsHookExW.restype = w.HHOOK
    user.UnhookWindowsHookEx.argtypes = [w.HHOOK]

    def mouse(code, message, address):
        hidden = False
        if code == 0:
            info = MouseHook.from_address(address)
            if message == 0x200:
                cursor = w.POINT()
                user.GetCursorPos(c.byref(cursor))
                left, top, width, height = (user.GetSystemMetrics(i) for i in range(76, 80))
                hidden = control.move((info.pt.x, info.pt.y), (cursor.x, cursor.y),
                                      (left, top, left + width, top + height))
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
    link = Link()
    finished = threading.Event()
    entered = threading.Event()
    try:
        scale, gain = pointer_settings()
        span = max(map(int, re.findall(r"(\d+)x(\d+)", h264.adb("shell", "wm", "size"))[-1]))

        def notify(phone):
            if phone:
                entered.set()
            print("INPUT PHONE" if phone else "INPUT WINDOWS", flush=True)
        control = Control(link.send, side, span, gain, scale, notify)
        wake()
        threading.Thread(target=locate, args=(control, link, entered, finished), daemon=True).start()
        print("INPUT WINDOWS", flush=True)
        try:
            capture(control, link.closed)
        finally:
            control.leave()
    finally:
        finished.set()
        link.close()


def wait_for_phone():
    """Resume with the same phone, even while it is locked."""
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
