# TabBridge

Use an Android phone or tablet as a Windows second display, and drive Android with the Windows mouse and keyboard by crossing the screen edge.

## Stream an extended monitor

**Extend USB.cmd** streams an existing secondary Windows desktop to the
native USB viewer. Windows must already have a second output in Extend mode.
This prototype installs no drivers and changes no Windows settings.
If only the primary display is present, it stops before contacting the phone.

With multiple secondary monitors, use the adapter and output numbers printed
by the first command. Replace `0:1` below with your secondary output.

```powershell
python -B project/prototypes/usb_mirror/h264.py --list-displays
& '.\Extend USB.cmd' 0:1 --check-capture
& '.\Extend USB.cmd' 0:1
```

The capture check runs locally. Stop streaming before rearranging monitors.
The prototype uses Desktop Duplication. The virtual driver comparison
remains open under [D-09](project/docs/validation/VP-002-d09-mode1-gate.md).

## Native USB mirror

Unlock the authorised phone and double-click **Mirror USB HD.cmd** on
Windows. Tap the video for **Stop USB mirror**. Switching apps or pressing
Ctrl+C also stops the session. The viewer shows the primary monitor,
including notifications. It carries video only. Android screen recordings
and remote viewing tools can also see the mirrored desktop.

Use viewer **0.2** with this launcher. Windows opens a temporary ADB forward
to an Android local socket. The viewer needs no Internet permission. The
connecting message clears when MediaCodec reports the first rendered frame.
If upgrading the original 0.1 prototype, rebuild and use `install -r` with
the same debug signing key.

The default is 1080p at 60 fps. For a lighter session in PowerShell, run
`& '.\Mirror USB HD.cmd' --height 720 --fps 30`. If the USB connection resets,
wait for ADB to reconnect and launch again.

This prototype uses the same Python, Pillow and bundled ADB as the Chrome
version below. It invokes a separately installed FFmpeg with Desktop
Duplication and Intel Quick Sync H.264 on adapter 0. FFmpeg is not bundled.
The Android viewer uses MediaCodec and runs only when launched over ADB.
It has its own package, `com.tabbridge.usbviewer`.

### Building the viewer for another test phone

With the Android SDK and JDK configured, run these from the repository root.
The Flutter debug build creates the local Gradle wrapper on a fresh checkout.
Install only on the intended USB phone, with no existing viewer installation.

```powershell
.\project\flutter\android\gradlew.bat -p project/prototypes/usb_mirror/viewer assembleDebug
.\project\packaging\adb\vendor\adb.exe -d install project/prototypes/usb_mirror/viewer/build/outputs/apk/debug/viewer-debug.apk
python -B -m unittest discover -s project/prototypes/usb_mirror
```

Use `--seconds 60` for a timed run. The reported fps counts Android decoder
outputs submitted to the display surface. Acknowledgement time covers the
encoded frame leaving Python through the phone's reply. It excludes desktop
capture, encoding, waiting for the next frame delimiter and screen scan-out.

## Chrome USB mirror

Prefer the HD launcher on this PC. The legacy Chrome prototype still uses
reverse forwarding, which has triggered ADB server crashes on this setup.

With one authorised USB phone connected, double-click **Mirror USB.cmd**.
Chrome opens on the phone and shows the primary Windows monitor, including
any notifications. Tap the picture for **Full screen** or **Stop**. Switching
away from the viewer or pressing Ctrl+C in the Windows console also ends it.

This standalone development tool needs Windows, Python 3.10+, Pillow,
[bundled ADB](project/packaging/README.md) and Android Chrome. It sends
JPEG frames over a temporary USB reverse tunnel with a per-session key.
It saves no images to disk. It does not extend the desktop or relay input.

For a timed run in PowerShell, use
`& '.\Mirror USB.cmd' --seconds 15 --width 1280 --quality 82`.
Frame timing includes the browser's next request after drawing. It is
not a physical display latency measurement. PSNR compares the first JPEG
to the resized source. These prototype measurements do not decide D-09,
Q-03 or Q-05.

## Working on this

This project is driven by the harness in `harness/` — read `AGENT.md`
first, then:

```powershell
python harness\scripts\doctor.py --fix
```

Open Claude Code in this directory and type `/` for the commands.

| what | where |
|---|---|
| rules for the agent | `AGENT.md` |
| requirements, design | `project/docs/` |
| code | `project/<stack>/` |
| progress, tasks, decisions | `agent/memory/` |

## Verifying

```powershell
.\verify.ps1        # analyze + tests
.\verify-full.ps1   # analyze + Windows build + tests
```

Use **`verify-full.ps1` on a clean checkout**: the native boundary test loads
`tabbridge_native.dll` from the Windows build output, and that does not exist
until Windows has been built. The test fails rather than skipping when the
library is missing, so a broken boundary cannot pass silently.

Both scripts run from any working directory. They use the pinned Flutter SDK
and run only `project/flutter/test/`, which uses simulated devices. Neither
script requires a phone, a bundled ADB executable or an APK.

To check the Android build from `project/flutter/`, run
`fvm flutter build apk --debug`. The Android client shows its status. Display
streaming is pending the [D-09 comparison](project/docs/validation/VP-002-d09-mode1-gate.md).

## Optional hardware tests

First build Windows with `verify-full.ps1` and fetch the
[bundled ADB files](project/packaging/README.md). From `project/flutter/`,
run `fvm flutter test hardware_test` to probe the attached devices. The full
suite expects the authorised D3 reference phone over USB, UHID access, and a
host without the WinUSB accessory driver. Individual files also run separately.

The APK install test skips unless you select a device explicitly. To exercise
installation on a test device, build the Android debug APK as above, then run
these commands from `project/flutter/` with a Gradle-compatible JDK. Replace
`SERIAL` with the chosen device's exact ADB serial.

```powershell
.\android\gradlew.bat -p android :app:assembleDebugAndroidTest
fvm flutter test --dart-define=TABBRIDGE_APK_TEST_SERIAL=SERIAL hardware_test/apk_bridge_test.dart
```

The test uses the separate `com.tabbridge.tabbridge.test` package and stops
if that package already exists. It removes the test package only after a
successful installation and version check. A failed check can leave the test
package on the selected device.

## Stacks

| stack | path | targets |
|---|---|---|
| flutter | `project/flutter/` | Windows desktop (controller) + Android (client) |
| native (Windows) | `project/native/windows/` | C ABI boundary — see `project/native/README.md` |

