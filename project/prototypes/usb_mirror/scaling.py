"""Best-effort Windows per-source scaling for the TabBridge virtual monitor."""
import ctypes as c
import struct


def sources(user):
    # QDC_ONLY_ACTIVE_PATHS, DISPLAYCONFIG_PATH_INFO and MODE_INFO.
    paths, modes = c.c_uint(), c.c_uint()
    if user.GetDisplayConfigBufferSizes(2, c.byref(paths), c.byref(modes)):
        return {}
    data = c.create_string_buffer(paths.value * 72)
    info = c.create_string_buffer(modes.value * 64)
    if user.QueryDisplayConfig(2, c.byref(paths), data, c.byref(modes), info, None):
        return {}
    result = {}
    for i in range(paths.value):
        source = data.raw[i*72:i*72+12]  # LUID + source ID
        request = c.create_string_buffer(struct.pack('<II', 1, 84) + source, 84)
        if not user.DisplayConfigGetDeviceInfo(request):
            name = request.raw[20:].decode('utf-16le').split(chr(0))[0]
            result[name] = source
    return result


def limits(user, source):
    # Undocumented relative DPI steps. Leave custom/unknown scales untouched.
    request = c.create_string_buffer(struct.pack('<iI', -3, 32) + source, 32)
    if user.DisplayConfigGetDeviceInfo(request):
        return None
    low, current, high = struct.unpack_from('<iii', request, 20)
    if low <= current <= high and low <= 0 <= high and high-low <= 11:
        return low, current, high


def offset(main, target):
    if main and target:
        step = target[0] + main[1] - main[0]
        if target[0] <= step <= target[2]:
            return step


PERCENTAGES = ('100', '125', '150', '175', '200')
preference = 'match'


def desired(main, target, choice):
    if not target:
        return None
    if choice == 'match':
        return offset(main, target)
    if choice == 'windows':
        return 0
    if choice in PERCENTAGES:
        step = target[0] + PERCENTAGES.index(choice)
        if step <= target[2]:
            return step


def match(primary, virtual):
    user = c.windll.user32
    mapping = sources(user)
    main, dest = mapping.get(primary), mapping.get(virtual)
    if not main or not dest or main == dest:
        return False
    target = limits(user, dest)
    step = desired(limits(user, main), target, preference)
    if step is None:
        return False
    if step != target[1]:
        import win32api
        from adaptive import virtual_device
        if (sources(user) != mapping or not virtual_device(win32api, virtual)
                or win32api.EnumDisplaySettings(virtual, -1).Position_x == 0
                and win32api.EnumDisplaySettings(virtual, -1).Position_y == 0):
            return False
        request = c.create_string_buffer(struct.pack('<iI12si', -4, 24, dest, step), 24)
        if user.DisplayConfigSetDeviceInfo(request):
            return False
        actual = limits(user, dest)
        return bool(actual and actual[1] == step)
    return True
