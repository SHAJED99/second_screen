"""Share copied text between Windows and the phone while a session is open."""
import base64
from pathlib import Path
import select
import subprocess

import pywintypes
import win32clipboard as board

import h264

LIMIT = 100_000     # Characters.
HELPER = "/data/local/tmp/tabbridge-clip.apk"
APK = (h264.BUNDLE / "TabBridge.apk" if h264.BUNDLE else
       Path(__file__).parent / "viewer/build/outputs/apk/debug/viewer-debug.apk")
# Password managers add these formats to what they copy.
PRIVATE = ("ExcludeClipboardContentFromMonitorProcessing", "Clipboard Viewer Ignore")
HISTORY = "CanIncludeInClipboardHistory"
enabled = True


def read():
    """The copied text, or None for private and other content."""
    board.OpenClipboard()
    try:
        if any(board.IsClipboardFormatAvailable(board.RegisterClipboardFormat(name))
               for name in PRIVATE):
            return None
        history = board.RegisterClipboardFormat(HISTORY)
        if (board.IsClipboardFormatAvailable(history)
                and not any(board.GetClipboardData(history)[:4])):
            return None
        if not board.IsClipboardFormatAvailable(board.CF_UNICODETEXT):
            return None
        return board.GetClipboardData(board.CF_UNICODETEXT).split("\0")[0].replace("\r\n", "\n")
    finally:
        board.CloseClipboard()


def write(text):
    board.OpenClipboard()
    try:
        board.EmptyClipboard()
        board.SetClipboardText(text.replace("\r\n", "\n").replace("\n", "\r\n"),
                               board.CF_UNICODETEXT)
    finally:
        board.CloseClipboard()


def encode(text):
    return b"C " + base64.b64encode(text.encode("utf-8", "replace")) + b"\n"


def exchange(stream):
    """Copy changes both ways until the stream closes. Returns whether the helper worked."""
    ready, data, last, arrived = False, b"", None, None
    seen = board.GetClipboardSequenceNumber()   # Nothing copied earlier is shared.
    while enabled and not h264.stop_requested.is_set():
        if select.select([stream], [], [], .2)[0]:
            part = stream.recv(65536)
            if not part:
                break
            *lines, data = (data + part).split(b"\n")
            for line in lines:
                ready = ready or line.strip() == b"READY"
                if line.startswith(b"C "):
                    arrived = base64.b64decode(line[2:]).decode("utf-8", "replace")
        try:
            if arrived is not None:
                write(arrived)
                last, arrived = arrived, None
                seen = board.GetClipboardSequenceNumber()
            changed = board.GetClipboardSequenceNumber()
            if ready and changed != seen:
                text = read()
                seen = changed
                # Another tool may have copied the same text across already.
                if text and text != last and len(text) <= LIMIT:
                    last = text
                    stream.sendall(encode(text))
        except pywintypes.error:
            pass    # Another program is using the clipboard. Try again.
    return ready


def run():
    while not h264.stop_requested.wait(1):
        if not enabled:
            continue
        try:
            h264.adb("push", str(APK), HELPER)
            with h264.phone_stream(f"CLASSPATH={HELPER} app_process / "
                                   "com.tabbridge.usbviewer.Clip 2>/dev/null") as stream:
                worked = exchange(stream)
        except (OSError, RuntimeError, subprocess.TimeoutExpired):
            continue    # The phone is away.
        if not worked and enabled and h264.online() and not h264.stop_requested.is_set():
            print("Copy and paste sharing is not available on this phone.", flush=True)
            return
