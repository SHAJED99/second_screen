"""Session lifetime for a single Amyuni virtual monitor."""
from contextlib import contextmanager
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
    """Find an inactive Amyuni output without relying on its DISPLAY number."""
    import win32api as api
    for i in range(256):
        try:
            device = api.EnumDisplayDevices(None, i)
        except api.error:
            break
        if device.DeviceID.lower() == "usbmmidd" and not device.StateFlags & 1:
            return device.DeviceName
    return None


def change(name, viewport=None, short=1080):
    import win32api as api
    outputs = enumerate_displays()
    if not adaptive.virtual_device(api, name):
        raise RuntimeError("Refusing to change a non-Amyuni display")
    if viewport is None:
        current = next((d for d in outputs if d.name == name), None)
        if current is None:
            return
        select_extended(outputs, current.key)
        mode = api.EnumDisplaySettings(name, -1)
        mode.Fields = 0x180020  # position, width and height
        mode.PelsWidth = mode.PelsHeight = 0
    else:
        if not any(d.primary for d in outputs) or any(d.name == name for d in outputs):
            raise RuntimeError("Windows layout changed before virtual display activation")
        mode = api.EnumDisplaySettings(name, 0)
        w, h = adaptive.choose(adaptive.modes_for(api, name), viewport, short)
        mode.Fields = 0x1800A0  # also set rotation
        mode.Position_x = max(d.bounds[2] for d in outputs)
        mode.Position_y = 0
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
    deadline = monotonic() + 5
    while monotonic() < deadline:
        sleep(.1)
        found = next((d for d in enumerate_displays() if d.name == name), None)
        if bool(found) == (viewport is not None):
            return found
    raise RuntimeError("Windows did not confirm the virtual display change")


class Monitor:
    def __init__(self, display=None):
        self.name = display.name if display else None
        self.attached = display is not None

    def attach(self, viewport, short):
        if not self.name:
            self.name = virtual_name()
        if not self.name:
            raise RuntimeError("No Amyuni output available. Activate the virtual driver first.")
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
