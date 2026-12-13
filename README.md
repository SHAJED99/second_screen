# TabBridge

Use an Android phone or tablet as a Windows second display, and drive Android with the Windows mouse and keyboard by crossing the screen edge.

## USB mirroring prototype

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

