"""Entry point for the installed Windows sender."""
import os
import hashlib
import re
import subprocess
import sys
import time
import threading

import h264
import monitor
import adaptive
import clipboard
import win32api
import win32process


def phone(timeout=120):
    print("Connect one unlocked Android phone with USB debugging enabled.")
    print("Allow this PC on your phone if prompted.", flush=True)
    deadline = time.monotonic() + timeout
    while True:
        try:
            serial = h264.usb_adb("get-serialno")
            if serial and serial != "unknown":
                return serial
        except RuntimeError as error:
            if "more than one" in str(error).lower():
                raise RuntimeError("Disconnect extra phones and run setup again.") from error
            if time.monotonic() >= deadline:
                raise RuntimeError(f"USB authorization timed out: {error}") from error
        if time.monotonic() >= deadline:
            raise RuntimeError("No authorized USB phone found.")
        time.sleep(2)


def install_viewer(serial):
    def shell(*args):
        return h264.run_adb(["-s", serial], "shell", *args)
    if int(shell("getprop", "ro.build.version.sdk")) < 24:
        raise RuntimeError("Android 7 or newer is required.")
    model = shell("getprop", "ro.product.model")
    print(f"Installing TabBridge USB on {model}. Approve installation on the phone if asked.", flush=True)
    result = subprocess.run([str(h264.ADB), "-s", serial, "install", "-r",
                             str(h264.BUNDLE / "TabBridge.apk")],
                            timeout=150, creationflags=h264.hidden, capture_output=True, text=True)
    if result.returncode or "Success" not in result.stdout:
        raise RuntimeError("APK install failed. Existing app data was left in place. " +
                           result.stdout + result.stderr)
    if not shell("pm", "path", h264.PACKAGE).startswith("package:"):
        raise RuntimeError("Could not verify the installed viewer.")
    print("Android viewer installed and verified.", flush=True)


def virtual_output():
    return next((d for d in monitor.enumerate_displays()
                 if adaptive.virtual_device(win32api, d.name)), None)


def driver_ready():
    if virtual_output():
        return True
    name = monitor.virtual_name()
    if not name:
        return False
    try:
        win32api.EnumDisplaySettings(name, 0)
        return True
    except win32api.error:
        return False


def mtt_available():
    """Only reuse an inactive output with a TabBridge-managed profile."""
    from pathlib import Path
    profile = Path(r"C:\VirtualDisplayDriver\vdd_settings.xml")
    try:
        if virtual_output() or not driver_ready():
            return False
        with profile.open("rb") as settings:
            return b"TabBridge MttVDD profile v1" in settings.read(4096)
    except (OSError, win32api.error):
        return False


def ensure_driver():
    if adaptive.use_mtt:
        if mtt_available():
            monitor.settled_layout(win32api)
            return
        adaptive.use_mtt = False
        print("FALLBACK Amyuni", flush=True)
        monitor.settled_layout(win32api)
        if not driver_ready():
            raise RuntimeError("No available virtual display. Run TabBridge setup to enable Amyuni.")
        return
    monitor.settled_layout(win32api)
    if driver_ready():
        return
    helper = str(h264.BUNDLE / "DisplaySetup.exe")
    check = subprocess.run([helper, "--inspect-amyuni"],
                           capture_output=True, text=True, errors="replace", timeout=15,
                           creationflags=h264.hidden)
    if check.returncode:
        raise RuntimeError(" ".join(check.stdout.split()) or "Could not check the display driver.")
    print("Approve the Windows prompt for the Amyuni virtual display driver.", flush=True)
    print("Amyuni's free driver may show advertisements. See Amyuni-License.txt.")
    import win32event
    from win32com.shell import shell, shellcon
    result = shell.ShellExecuteEx(fMask=shellcon.SEE_MASK_NOCLOSEPROCESS,
                                  lpVerb="runas", lpFile=helper,
                                  lpParameters="",
                                  nShow=0)
    handle = result["hProcess"]
    try:
        win32event.WaitForSingleObject(handle, win32event.INFINITE)
        code = win32process.GetExitCodeProcess(handle)
    finally:
        handle.Close()
    if code == 3010:
        raise RuntimeError("Windows requested a restart. Restart when ready, then run setup again.")
    if code:
        raise RuntimeError("Driver setup failed. Check the Windows prompt and driver status.")
    for _ in range(30):
        if driver_ready():
            break
        time.sleep(.5)
    else:
        raise RuntimeError("Virtual display unavailable. Check the driver in Settings.")
    current = virtual_output()
    if current and not current.primary:
        monitor.Monitor(current).detach()


def current_viewer():
    packages = h264.adb("shell", "pm", "list", "packages", h264.PACKAGE)
    if "package:" + h264.PACKAGE not in packages.splitlines():
        return False
    path = h264.adb("shell", "pm", "path", h264.PACKAGE).removeprefix("package:")
    if not re.fullmatch(r"/data/app/[a-zA-Z0-9_+=./~-]+/base\.apk", path):
        return False
    try:
        checksum = h264.adb("shell", "sha256sum", path).split()[0]
    except (RuntimeError, IndexError):
        return False
    return checksum == hashlib.sha256((h264.BUNDLE / "TabBridge.apk").read_bytes()).hexdigest()


def gui():
    # A per-launch directory is the stop signal. Also watch the dashboard
    # process so a crash cannot strand a virtual monitor.
    if "--session" in sys.argv:
        import win32event
        index = sys.argv.index("--session")
        folder, pid = sys.argv[index+1:index+3]
        del sys.argv[index:index+3]
        parent = win32api.OpenProcess(0x00100000, False, int(pid))

        def marked(name):
            return os.path.isfile(os.path.join(folder, name))
        h264.safe_area = marked("safe-area")
        clipboard.enabled = marked("clipboard")

        def listen():
            try:
                while os.path.isdir(folder):
                    h264.safe_area = marked("safe-area")
                    clipboard.enabled = marked("clipboard")
                    if win32event.WaitForSingleObject(parent, 150) != win32event.WAIT_TIMEOUT:
                        break
            finally:
                h264.stop_requested.set()
                parent.Close()
        threading.Thread(target=listen, daemon=True).start()
    elif "--setup" not in sys.argv:
        raise RuntimeError("Start a session from the desktop dashboard.")
    h264.ui_mode = True
    serial = h264.usb_adb("get-serialno")
    h264.target = serial
    import scaling
    for arg in sys.argv[1:]:
        if arg.startswith("--scale="):
            choice = arg.split("=", 1)[1]
            if choice not in ("windows", "match", *scaling.PERCENTAGES):
                raise RuntimeError("Invalid display scaling choice")
            scaling.preference = choice
            sys.argv.remove(arg)
    setup = "--setup" in sys.argv
    mirror = "--mirror" in sys.argv
    # Older dashboards could forward their saved beta flag during setup.
    adaptive.use_mtt = not setup and not mirror and "--mtt" in sys.argv
    if "--mtt" in sys.argv:
        sys.argv.remove("--mtt")
    h264.touch_enabled = "--touch" in sys.argv and not mirror
    if not setup and "localabstract:tabbridge_" in h264.adb("forward", "--list"):
        raise RuntimeError("Close the other TabBridge session first.")
    if not setup:
        threading.Thread(target=clipboard.run, daemon=True).start()
    side = next((a.split("=", 1)[1] for a in sys.argv if a.startswith("--input=")), None)
    if side and not setup:
        if side not in ("left", "right"):
            raise RuntimeError("Invalid phone position")
        import input_only
        return input_only.run(side)
    if not current_viewer():
        if "localabstract:tabbridge_" in h264.adb("forward", "--list"):
            raise RuntimeError("Close the active USB viewer before updating it.")
        install_viewer(serial)
    h264.check_cancel()
    if not mirror:
        print("DRIVER", flush=True)
        ensure_driver()
    h264.check_cancel()
    if setup:
        print("READY", flush=True)
        return
    sys.argv = [a for a in sys.argv if a not in ("--ui", "--touch", "--mirror")]
    if not mirror:
        sys.argv.extend(["--adaptive", "--extended", "mtt" if adaptive.use_mtt else "amyuni", "--watch"])
    h264.main()


def pane_modes(args):
    import win32event
    from win32com.shell import shell, shellcon
    if args == ["--restore-pane"]:
        expected = {(1360, 768), (1600, 900)}
    elif len(args) == 3 and args[0] == "--fit-pane" and all(
            re.fullmatch("[0-9]{3,4}", n) and 720 <= int(n) <= 2560 and int(n) % 8 == 0
            for n in args[1:]):
        expected = {(int(n), 720) for n in args[1:]}
    else:
        raise RuntimeError("Invalid pane settings")
    with monitor.session_lock():
        before, active = monitor.settled_layout(win32api)
        if active or not driver_ready():
            raise RuntimeError("Disconnect the Amyuni display before editing modes.")
        primary = next(d.name for d in before if d.primary)
        result = shell.ShellExecuteEx(fMask=shellcon.SEE_MASK_NOCLOSEPROCESS,
                                     lpVerb="runas", lpFile=str(h264.BUNDLE / "DisplaySetup.exe"),
                                     lpParameters=" ".join(args), nShow=0)
        handle = result["hProcess"]
        try:
            win32event.WaitForSingleObject(handle, win32event.INFINITE)
            code = win32process.GetExitCodeProcess(handle)
        finally:
            handle.Close()
        for _ in range(40):
            if driver_ready():
                break
            time.sleep(.15)
        _, active = monitor.settled_layout(win32api, original=primary)
        if active:
            monitor.Monitor(active[0]).detach()
        if code:
            raise RuntimeError("Could not apply the display modes. Check the driver message.")
        name = monitor.virtual_name()
        if not name or not expected.issubset(adaptive.modes_for(win32api, name)):
            raise RuntimeError("Windows has not loaded the modes. Restart Windows and retry.")
        print("MODES READY", flush=True)


def main():
    if sys.argv[1:2] in (["--fit-pane"], ["--restore-pane"]):
        return pane_modes(sys.argv[1:])
    if sys.argv[1:] == ["--prepare-repaired-mtt"]:
        adaptive.use_mtt = True
        from pathlib import Path
        profile = Path(r"C:\VirtualDisplayDriver\vdd_settings.xml")
        if b"TabBridge MttVDD profile v1" not in profile.read_bytes()[:4096]:
            raise RuntimeError("Missing TabBridge profile")
        with monitor.session_lock():
            current = virtual_output()
            if current:
                monitor.Monitor(current).detach()
            name = monitor.virtual_name()
            if not name:
                raise RuntimeError("No inactive MttVDD output")
            print("MttVDD modes:", len(adaptive.modes_for(win32api, name)))
        return
    if "--ui" in sys.argv:
        return gui()
    if sys.argv[1:] == ["--setup"]:
        serial = phone()
        install_viewer(serial)
        ensure_driver()
        print("Setup complete. Open TabBridge on your Windows desktop to start.")
        return
    if len(sys.argv) == 1:
        print("TabBridge USB | Connect one phone. Press Ctrl+C to stop.")
        serial = phone()
        if not h264.run_adb(["-s", serial], "shell", "pm", "path", h264.PACKAGE).startswith("package:"):
            install_viewer(serial)
        ensure_driver()
        if h264.usb_adb("get-serialno") != serial:
            raise RuntimeError("The connected phone changed. Start again.")
        sys.argv += ["--adaptive", "--extended", "amyuni", "--watch"]
    h264.main()


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
    except Exception as error:
        print(f"TabBridge: {error}", flush=True)
        if not h264.ui_mode and (len(sys.argv) == 1 or "--watch" in sys.argv):
            input("Press Enter to close.")
        sys.exit(1)
