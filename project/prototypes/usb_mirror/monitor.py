"""Session lifetime for a single Amyuni virtual monitor."""
from contextlib import contextmanager
import json
import os
from pathlib import Path
from time import monotonic, sleep

import adaptive
from displays import enumerate_displays, select_extended


@contextmanager
def session_lock():
    import win32api
    import win32event
    handle = win32event.CreateMutex(None, False, r"Local\TabBridgeAmyuniSession")
    try:
        if win32api.GetLastError() == 183:
            raise RuntimeError("Another TabBridge extended session is running")
        yield
    finally:
        handle.Close()


def virtual_name():
    """Find an inactive virtual output without relying on its DISPLAY number."""
    import win32api as api
    for i in range(256):
        try:
            device = api.EnumDisplayDevices(None, i)
        except api.error:
            break
        if adaptive.matches_driver(device.DeviceID) and not device.StateFlags & 1:
            return device.DeviceName
    return None


LAYOUT = Path(os.environ.get("APPDATA", Path.home())) / "TabBridge" / "position.json"


def remember(display, outputs):
    if display.primary:
        return
    l,t,r,b = display.bounds
    for other in outputs:
        if other.name == display.name:
            continue
        x,y,u,v = other.bounds
        if min(b,v)>max(t,y) and (l==u or r==x):
            edge, offset = ("right" if l==u else "left"), t-y
        elif min(r,u)>max(l,x) and (t==v or b==y):
            edge, offset = ("below" if t==v else "above"), l-x
        else:
            continue
        try:
            LAYOUT.parent.mkdir(parents=True, exist_ok=True)
            LAYOUT.write_text(json.dumps([other.name, edge, offset]))
        except OSError as error:
            print("Could not remember display position:", error)
        return


def placement(outputs, w, h):
    fallback = max(d.bounds[2] for d in outputs), 0
    try:
        name, edge, offset = json.loads(LAYOUT.read_text())
        anchor = next(d for d in outputs if d.name == name)
        x,y,u,v = anchor.bounds
        if not isinstance(offset, int):
            return fallback
        if edge in ("left","right"):
            a,b = (x-w if edge=="left" else u), max(y-h+1,min(v-1,y+offset))
        elif edge in ("above","below"):
            a,b = max(x-w+1,min(u-1,x+offset)), (y-h if edge=="above" else v)
        else:
            return fallback
        for display in outputs:
            l,t,r,bottom = display.bounds
            if min(a+w,r)>max(a,l) and min(b+h,bottom)>max(b,t):
                return fallback
        return a,b
    except (OSError, ValueError, TypeError, StopIteration):
        return fallback


def settled_layout(api, *, original=None, target=None, attached=None, timeout=8):
    """Wait out transient DXGI layouts. Never promote or disable a primary."""
    deadline = monotonic() + timeout
    previous = None
    stable_since = None
    reason = "Windows is changing displays"
    while True:
        try:
            outputs = enumerate_displays()
            primary = [d for d in outputs if d.primary]
            virtual = [d for d in outputs if adaptive.virtual_device(api, d.name)]
            if len(primary) != 1 or primary[0] in virtual:
                reason = "Restore the main monitor as primary in Windows Display settings"
            elif original and primary[0].name != original:
                reason = f"Waiting for the original primary display {original}"
            elif len(virtual) > 1:
                reason = "More than one selected virtual display is active"
            elif target and any(d.name == target for d in virtual) != attached:
                reason = f"Waiting for Windows to {'attach' if attached else 'detach'} {target}"
            else:
                now = monotonic()
                if outputs != previous:
                    previous, stable_since = outputs, now
                if now - stable_since >= (2.0 if attached is False else .4):
                    return outputs, virtual
                reason = "Windows display layout is still changing"
                if now >= deadline:
                    break
                sleep(.1)
                continue
        except (RuntimeError, api.error) as error:
            reason = str(error)
        previous = None
        if monotonic() >= deadline:
            break
        sleep(.15)
    raise RuntimeError(f"{reason}. Check the main display before retrying Extend.")


def change(name, viewport=None, short=1080):
    import win32api as api
    outputs = enumerate_displays()
    if not adaptive.virtual_device(api, name):
        raise RuntimeError("Refusing to change a different display adapter")
    if viewport is None:
        current = next((d for d in outputs if d.name == name), None)
        if current is None:
            return
        select_extended(outputs, current.key)
        remember(current, outputs)
        mode = api.EnumDisplaySettings(name, -1)
        mode.Fields = 0x180020  # position, width and height
        mode.PelsWidth = mode.PelsHeight = 0
    else:
        if not any(d.primary for d in outputs) or any(d.name == name for d in outputs):
            raise RuntimeError("Windows layout changed before virtual display activation")
        mode = api.EnumDisplaySettings(name, 0)
        w, h = adaptive.choose(adaptive.modes_for(api, name), viewport, short)
        mode.Fields = 0x1800A0  # also set rotation
        mode.Position_x, mode.Position_y = placement(outputs, w, h)
        mode.DisplayOrientation = int(h > w)
        mode.PelsWidth, mode.PelsHeight = w, h
    # Windows requires CDS_UPDATEREGISTRY for a detached display to rejoin.
    if viewport is not None and api.ChangeDisplaySettingsEx(name, mode, 3):
        raise RuntimeError(f"Invalid virtual monitor mode for {name}")
    if api.ChangeDisplaySettingsEx(name, mode, 1):
        # Some driver modes allow detaching only for the current desktop.
        if viewport is not None or api.ChangeDisplaySettingsEx(name, mode, 0):
            raise RuntimeError(f"Windows refused to change virtual monitor {name}")
        print("Virtual display detached for this Windows session only.")
    primary = next(d.name for d in outputs if d.primary)
    _, active = settled_layout(api, original=primary, target=name, attached=viewport is not None)
    return active[0] if active else None


class Monitor:
    def __init__(self, display=None):
        self.name = display.name if display else None
        self.attached = display is not None

    def attach(self, viewport, short):
        if not self.name:
            self.name = virtual_name()
        if not self.name:
            raise RuntimeError("No selected virtual output available. Activate the virtual driver first.")
        if not self.attached:
            self.attached = True
            change(self.name, viewport, short)
        outputs = enumerate_displays()
        for display in outputs:
            if display.name == self.name:
                return select_extended(outputs, display.key)
        raise RuntimeError("Virtual monitor unavailable")

    def detach(self):
        if self.attached:
            change(self.name)
            self.attached = False
