# TabBridge

![TabBridge on a monitor and a phone](project/flutter/assets/thumbnail.png)

Use an Android phone or tablet as a second Windows display over USB, or mirror your main monitor.

**[Download TabBridge for Windows x64](https://github.com/SHAJED99/second_screen/releases/latest/download/TabBridge-Setup-Windows-x64.exe)** · [All releases and checksums](https://github.com/SHAJED99/second_screen/releases)

## One-file Windows setup

The Windows installer includes the Android viewer. First-time setup needs internet
access to download and verify FFmpeg from GitHub (about 197 MiB).
Connect one unlocked Android 7+ phone with a data cable. Enable USB debugging
and authorize the PC. Run the setup file once and approve any system prompts.
Setup adds **TabBridge USB** to the desktop and Start menu, then opens the
device setup screen. The app installs the Android viewer automatically and
checks the display driver. Choose **Connect later** to finish without a phone.
Exit any running dashboard from its tray menu before upgrading.

Open the Windows dashboard and choose **Extend** for another desktop or
**Mirror** to share the primary screen, including notifications. Set resolution
and frame rate, then press **Connect**. Extend automatically follows rotation.
**Allow phone touch** permits the phone's **Enable touch** control. Touch
still requires activation on the phone. The dashboard reports decoded frames
per second, video throughput and median decoder acknowledgement time.
In **Settings**, turn **Safe area** on to keep the desktop clear of the
camera cutout and rounded corners, or off for full screen. This changes the live picture without
reconnecting and is saved for future sessions.
Use **Disconnect** to end a session. Closing the window hides it in the tray.
Use the gear to opt into starting the dashboard at Windows sign-in.

This is an unsigned personal test build. The free Amyuni driver can display
ads. On first installation the driver helper adds 2400 x 1080 and 1600 x 720
to the virtual display modes in place of its 4K slot and one empty slot.
Existing driver configurations are preserved. A PC may need the phone
manufacturer's USB driver before Windows can see the phone through ADB.
See [Windows build notes](project/packaging/windows/README.md).

## Share and update

**Share** in the dashboard copies the [download page](https://shajed99.github.io/second_screen/)
link, or opens WhatsApp, Telegram or email. The page always offers the latest
version. Its source is `project/site`, published from the `gh-pages` branch.

TabBridge asks GitHub for a newer release when it starts and every 12 hours.
**Update** shows the result. **Update now** downloads the installer, checks its
SHA-256 against the release's `SHA256SUMS.txt`, ends any phone session and opens the installer.
Updates reuse the FFmpeg copy that is already installed.

## Input Only

Use the PC mouse and keyboard in Android's own apps, with no video, viewer app
or display driver. Choose **Input only**, set **Phone position**, then **Connect**.
Push the pointer past that outer edge of the Windows desktop to control the phone.
Move back across the same edge, or press **Ctrl + Alt + Space**, to return.
Disconnecting USB also returns control.

- The pointer appears at the height where it left Windows.
- The top and bottom 32 pixels of the edge need a firmer push.
- The pointer does not cross while a mouse button is held.
- The phone must allow `/dev/uhid` over USB debugging. Some vendors block it.
- Windows does not pass input to TabBridge while an administrator window is
  active, or for Ctrl + Alt + Delete.
- Android may hide its on-screen keyboard while connected.
- Media keys stay on Windows.

The phone pointer follows the mouse in proportion: TabBridge cancels Android's own
acceleration. On return, the Windows pointer appears at the phone pointer's height.

## Copy and paste

While a phone is connected in any mode, text copied on one device can be pasted on
the other. Turn it off with **Settings > Share copied text**.

- Only text, up to 100,000 characters. Images and files are not shared.
- Text copied before connecting is not shared.
- Text that a password manager marks as private is not shared.
- The text travels over the USB cable. TabBridge does not store it.
- Android may show "Shell pasted from your clipboard" when you copy on the phone.

## Stream an extended monitor

Connect one authorised, unlocked phone with viewer **0.19** installed.
The **TabBridge USB** icon opens connection instructions. Start streaming
from Windows. The top-right FPS badge counts Android MediaCodec render
callbacks each second. The display compositor may show fewer frames.

The viewer reports the usable area after insets in full screen and split screen.
Moving the divider can briefly pause the stream while Windows changes modes.
If the driver rejects the exact pane dimensions, TabBridge fits the closest
available aspect ratio inside the pane. Black margins preserve the whole desktop.
On phones that report compatible AVC decoding, the 1080p preset allows up
to 2400 pixels on the long edge. Other phones retain the 1920-pixel limit.
The sender tries AMD AMF when available and falls back to Intel Quick Sync
or software encoding. The log identifies the encoder used for each mode.
On Amyuni, Settings > Fit split screen proposes two modes based on recent
phone window sizes. Disconnect, choose Apply modes, approve the Windows prompt
and wait for verification before reconnecting. This reloads the virtual output.
The driver has ten slots. Only the stock 1360 x 768 and 1600 x 900 entries
or modes previously written by this feature can be replaced. Restore defaults
returns both slots to their original values. Changes apply across this PC.
If the divider moves beyond the available shapes, some margins can remain.
Settings > Extend display scaling selects Match main display, Windows recommended,
or 100 to 200% in 25% steps on the next connection. Unsupported steps leave scaling unchanged.
Setup always uses Amyuni, including upgrades from versions with a saved beta preference.
Settings > More split-screen ratios opts into MttVDD 26.12.3 for Extend until
you exit TabBridge. Closing the window keeps the session active in the tray.
Extend can reuse an inactive MttVDD output with a TabBridge profile. It never
installs MttVDD or changes third-party profiles. If unavailable, TabBridge
uses the existing Amyuni output. Turn off the switch to select Amyuni. To uninstall it, remove the MikeTheTech Virtual Display
Driver in Device Manager after disconnecting and remove only the TabBridge profile.
Locking Windows or an administrator prompt pauses the picture. It returns by
itself afterwards. A display lost for 15 seconds while unlocked ends the session.
VIEWPORT lines show the usable Android dimensions and STATS
shows encoded width, height, FPS, Mbps and decoder acknowledgement time in ms.

Mode availability depends on Windows. Portrait uses the rotated landscape modes.
Windows tests the requested ratio and falls back to the nearest driver mode.
Fit preserves proportions and can leave bars.
Use three fingers to reveal controls when touch input is enabled.

Double-click **Extend USB.cmd**. If only the main display is active, the
sender attaches an available Amyuni virtual monitor to its right once the
viewer connects. Closing the viewer, losing USB or stopping the sender with
Ctrl+C detaches the selected Amyuni monitor. Reconnecting restores it.
While connected, drag the virtual monitor in Windows Display settings and
click Apply. TabBridge remembers its edge and offset for the next connection.
A change to Windows display orientation refreshes video on the same USB
session. On a new connection the phone determines orientation again.
The driver stays installed. Physical secondary monitors stream video only
and remain active. The local capture check requires an already active output.

For an Amyuni USB Mobile Monitor, install pywin32 in the sender's Python
environment. The sender changes only the active virtual monitor mode to fit
the phone. Rotation briefly restarts the stream. For a 20:9 phone, the driver
needs 2400 x 1080 and 1600 x 720 available for both quality choices.
Use `& '.\Extend USB.cmd' --height 720` for the lighter stream.

Touch starts disabled. Tap the video and choose **Enable touch** to move
the Windows pointer and click on the virtual monitor. Tap twice to double-click,
hold then release to right-click, drag with one finger, or scroll with two.
Touch with three fingers to show **Disable touch** and **Stop USB**.
After rotation or reconnection, enable touch again.

**Watch USB.cmd** starts the session and waits for the same phone after
a lost USB connection. Reconnect and unlock that phone to resume. It uses
the Android window policy lock status, which may differ by vendor.
Press Ctrl+C in the console to stop watching. No startup service is installed.
The normal launcher retries for a limited time.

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
Windows. Tap the video for **Stop USB**. Switching apps or pressing
Ctrl+C also stops the session. The viewer shows the primary monitor,
including notifications. It carries video only. Android screen recordings
and remote viewing tools can also see the mirrored desktop.

Use viewer **0.16** with this launcher. Windows opens a temporary ADB forward
to an Android local socket. The viewer needs no Internet permission. The
connecting message clears when MediaCodec reports the first rendered frame.
If upgrading the original 0.1 prototype, rebuild and use `install -r` with
the same debug signing key.

The default is 1080p at 60 fps. For a lighter session in PowerShell, run
`& '.\Mirror USB HD.cmd' --height 720 --fps 30`. If the USB connection resets,
wait for ADB to reconnect and launch again.

This prototype uses the same Python, Pillow and bundled ADB as the Chrome
version below. It invokes a separately installed FFmpeg with Desktop
Duplication and Intel Quick Sync H.264 on adapter 0, with libx264 CPU fallback. FFmpeg is not bundled.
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

