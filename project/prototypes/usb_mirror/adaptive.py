"""Adaptive Windows modes for the Amyuni extended display."""
from time import monotonic

from displays import enumerate_displays, select_extended


def choose(modes, viewport, short):
    w, h = viewport
    if not (0 < w <= 16384 and 0 < h <= 16384):
        raise RuntimeError("Invalid phone dimensions")
    ratio = max(w, h) / min(w, h)
    usable = [(x, y) for x, y in modes if 0 < y <= x <= 2560 and y <= 1440]
    if not usable:
        raise RuntimeError("No usable virtual monitor modes")
    # Prefer the requested quality when two modes fit within one percent.
    def score(m):
        error = abs(m[0] / m[1] / ratio - 1)
        return (max(0, error - .01), abs(m[1] - short), error)
    x, y = min(usable, key=score)
    return (x, y) if w >= h else (y, x)


# Each sender is a separate process. Only touch its selected adapter.
use_mtt = False


def matches_driver(device_id):
    ids = ('mttvdd', r'root\mttvdd') if use_mtt else ('usbmmidd',)
    return device_id.lower() in ids


def virtual_device(api, name):
    # DISPLAY numbers are not guaranteed to match enumeration indices.
    for i in range(256):
        try:
            device = api.EnumDisplayDevices(None, i)
        except api.error:
            break
        if device.DeviceName == name:
            return matches_driver(device.DeviceID)
    return False


def modes_for(api, name):
    modes = set()
    for i in range(1024):
        try:
            item = api.EnumDisplaySettings(name, i)
        except api.error:
            break
        modes.add(tuple(sorted((item.PelsWidth, item.PelsHeight), reverse=True)))
    return modes


def requested_size(viewport, short):
    # Keep even AVC dimensions within the capture budget.
    long = min(2560, round(short * max(viewport) / min(viewport) / 2) * 2)
    narrow = round(long * min(viewport) / max(viewport) / 2) * 2
    if narrow < 480:
        return None
    return (long, narrow) if viewport[0] >= viewport[1] else (narrow, long)


def preferred(api, name, viewport, short):
    fallback = choose(modes_for(api, name), viewport, short)
    size = requested_size(viewport, short)
    if size and size != fallback:
        probe = api.EnumDisplaySettings(name, -1)
        probe.Fields = 0x180080
        probe.PelsWidth, probe.PelsHeight = size
        probe.DisplayOrientation = int(size[1] > size[0])
        if api.ChangeDisplaySettingsEx(name, probe, 2) == 0:
            return size
    return fallback


def configure(display, viewport, short):
    import win32api as api
    name = display.name
    if display.primary or select_extended(enumerate_displays(), display.key) != display:
        raise RuntimeError("Display changed")
    if not virtual_device(api, name):
        raise RuntimeError("The selected virtual display driver changed")
    mode = api.EnumDisplaySettings(name, -1)
    w, h = preferred(api, name, viewport, short)
    rotation = int(h > w)
    if (mode.PelsWidth, mode.PelsHeight, mode.DisplayOrientation) != (w, h, rotation):
        mode.Fields = 0x180080  # DM_PELSWIDTH | DM_PELSHEIGHT | DM_DISPLAYORIENTATION
        # When the phone rotates on the left or above, keep the shared edge.
        l,t,r,b = display.bounds
        for other in enumerate_displays():
            if other.name == name:
                continue
            x,y,u,v = other.bounds
            if r == x and min(b,v)>max(t,y):
                mode.Fields |= 0x20
                mode.Position_x = r-w
                break
            if b == y and min(r,u)>max(l,x):
                mode.Fields |= 0x20
                mode.Position_y = b-h
                break
        mode.DisplayOrientation = rotation
        mode.PelsWidth, mode.PelsHeight = w, h
        if api.ChangeDisplaySettingsEx(name, mode, 2) or api.ChangeDisplaySettingsEx(name, mode, 0):
            raise RuntimeError("Unsupported virtual monitor mode")
    updated = select_extended(enumerate_displays(), display.key)
    x, y, r, b = updated.bounds
    if updated.name != name or (r-x, b-y) != (w, h):
        raise RuntimeError("Virtual monitor layout changed")
    import scaling
    primary = next((d for d in enumerate_displays() if d.primary), None)
    try:
        if not primary or not scaling.match(primary.name, name):
            print("Requested Windows scaling unavailable", flush=True)
    except (api.error, OSError, AttributeError) as error:
        print("Requested Windows scaling unavailable", error, flush=True)
    return updated, w, h


def position(display, x, y, scale):
    left, top, right, bottom = display.bounds
    return (left + x * (right-left) // scale, top + y * (bottom-top) // scale)


class Pointer:
    """C0..C6 carry a command and two 12-bit relative coordinates."""
    TAP, RIGHT, DOWN, MOVE, UP, WHEEL_UP, WHEEL_DOWN = range(0xc0, 0xc7)

    def __init__(self, display, api=None):
        self.display = display
        if api is None:
            import win32api as api
        self.api = api
        self.last_tap = None
        self.held = False

    def release(self):
        if self.held:
            self.api.mouse_event(4, 0, 0)
            self.held = False

    def handle(self, word):
        current = select_extended(enumerate_displays(), self.display.key)
        if self.display.primary or current.name != self.display.name:
            raise RuntimeError("Display changed during input")
        self.display = current
        if word >> 30 == 2:  # v0.3 tap
            op = self.TAP
            point = position(self.display, (word >> 15) & 32767, word & 32767, 32768)
        else:
            op = word >> 24
            point = position(self.display, (word >> 12) & 4095, word & 4095, 4096)
        if not self.TAP <= op <= self.WHEEL_DOWN:
            raise RuntimeError("Unknown input command")
        if self.held != (op in (self.MOVE, self.UP)):
            raise RuntimeError("Unexpected drag sequence")
        api = self.api
        # Windows has a much smaller double-click target than a fingertip.
        previous, self.last_tap = self.last_tap, None
        if op == self.TAP:
            now = monotonic()
            if (previous and now - previous[0] <= .30
                    and max(abs(a-b) for a, b in zip(point, previous[1])) <= 16):
                point = previous[1]
            else:
                self.last_tap = now, point
        api.SetCursorPos(point)
        x, y = api.GetCursorPos()
        left, top, right, bottom = self.display.bounds
        # The PC mouse may nudge it, but a click must stay on the virtual display.
        if op != self.UP and not (left <= x < right and top <= y < bottom):
            raise RuntimeError("Pointer left the virtual display")
        if op in (self.DOWN, self.TAP):
            api.mouse_event(2, 0, 0)
            self.held = True
            if op == self.TAP:
                self.release()
        elif op == self.UP:
            self.release()
        elif op == self.RIGHT:
            api.mouse_event(8, 0, 0)
            api.mouse_event(16, 0, 0)
        elif op in (self.WHEEL_UP, self.WHEEL_DOWN):
            api.mouse_event(0x800, 0, 0, 120 if op == self.WHEEL_UP else -120)
