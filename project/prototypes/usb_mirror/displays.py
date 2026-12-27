"""Read-only DXGI output discovery for the Windows capture prototype."""

import ctypes as c
from ctypes import wintypes as w
from dataclasses import dataclass
import uuid


@dataclass(frozen=True)
class Display:
    adapter: int
    output: int
    name: str
    primary: bool
    bounds: tuple
    rotation: int = 0

    @property
    def size(self):
        x, y, r, b = self.bounds
        return r-x, b-y

    @property
    def key(self):
        return f"{self.adapter}:{self.output}"

    def __str__(self):
        x, y, right, bottom = self.bounds
        role = "primary" if self.primary else "extended"
        return f"{self.key}  {self.name}  {role}  {right-x}x{bottom-y} at ({x}, {y})"


def select_extended(displays, key):
    main = [d for d in displays if d.primary]
    if len(main) != 1:
        raise RuntimeError("Cannot identify the Windows primary display.")
    candidates = [d for d in displays if not d.primary and d.bounds != main[0].bounds]
    if not candidates:
        raise RuntimeError("No extended Windows display is active. Primary screen left private.")
    if key == "auto" and len(candidates) == 1:
        return candidates[0]
    for display in candidates:
        if key == display.key:
            return display
    raise RuntimeError("Select an extended display with --extended ADAPTER:OUTPUT. "
                       "Choices: " + ", ".join(d.key for d in candidates))


class OutputDesc(c.Structure):
    _fields_ = [("name", w.WCHAR * 32), ("rect", w.RECT), ("attached", w.BOOL),
                ("rotation", w.UINT), ("monitor", w.HANDLE)]


class MonitorInfo(c.Structure):
    _fields_ = [("size", w.DWORD), ("rect", w.RECT), ("work", w.RECT), ("flags", w.DWORD)]


def _call(obj, slot, *args):
    table = c.cast(obj, c.POINTER(c.POINTER(c.c_void_p))).contents
    method = c.WINFUNCTYPE(c.c_uint32, c.c_void_p, *(type(a) for a in args))
    return method(table[slot])(obj, *args)


def _check(result):
    if result & 0x80000000:
        raise RuntimeError(f"DXGI display query failed (0x{result:08x})")


def _entries(parent, slot):
    index = 0
    while True:
        obj = c.c_void_p()
        result = _call(parent, slot, w.UINT(index), c.pointer(obj))
        if result == 0x887A0002:  # DXGI_ERROR_NOT_FOUND
            return
        _check(result)
        try:
            yield index, obj
        finally:
            _call(obj, 2)  # IUnknown::Release
        index += 1


def enumerate_displays():
    # Match FFmpeg's adapter/output indices, which can differ from DISPLAYn.
    factory = c.c_void_p()
    iid = uuid.UUID("770aae78-f26f-4dba-a829-253c83d1b387").bytes_le
    create = c.windll.dxgi.CreateDXGIFactory1
    create.restype = c.c_uint32
    _check(create(iid, c.byref(factory)))
    displays = []
    try:
        for ai, adapter in _entries(factory, 12):  # IDXGIFactory1::EnumAdapters1
            for oi, output in _entries(adapter, 7):  # IDXGIAdapter::EnumOutputs
                desc = OutputDesc()
                _check(_call(output, 7, c.pointer(desc)))  # IDXGIOutput::GetDesc
                if not desc.attached or not desc.monitor:
                    continue
                info = MonitorInfo(c.sizeof(MonitorInfo))
                if not c.windll.user32.GetMonitorInfoW(w.HANDLE(desc.monitor), c.byref(info)):
                    raise RuntimeError("Display disconnected during enumeration.")
                r = desc.rect
                displays.append(Display(ai, oi, desc.name, bool(info.flags & 1),
                                        (r.left, r.top, r.right, r.bottom), max(0, desc.rotation-1)))
    finally:
        _call(factory, 2)
    return displays


def refresh_extended(previous):
    outputs = enumerate_displays()
    for current in outputs:
        if current.name == previous.name:
            return select_extended(outputs, current.key)
    raise RuntimeError("The extended display is no longer active.")
