# Development

How to build, test and release TabBridge. The rules for changes are in [AGENT.md](../../AGENT.md).

## What ships today

| part | path | language |
|---|---|---|
| Windows dashboard, updates | `project/flutter/lib/usb_desktop.dart` | Flutter |
| Streaming, touch, input, clipboard | `project/prototypes/usb_mirror/` | Python, frozen with PyInstaller |
| Session entry point | `project/packaging/windows/app.py` | Python |
| Phone app and clipboard helper | `project/prototypes/usb_mirror/viewer/` | Java |
| Installer and display driver helper | `project/packaging/windows/*.cs` | C# |
| Download page | `project/site/` | HTML |

The planned native engine is in `project/native/` and [architecture.md](architecture.md). It is not part of the released app.

## Test

```powershell
.\verify.ps1        # analyze + Flutter tests
.\verify-full.ps1   # also builds Windows first; use this on a clean checkout
python -B -m unittest discover -s project/prototypes/usb_mirror
python -B -m unittest discover -s project/packaging/windows
```

None of these need a phone. The Python tests need pywin32 and Pillow, and FFmpeg on `PATH`. The native boundary test fails until Windows has been built once, so a missing library cannot pass silently.

Use `fvm flutter`, never a bare `flutter`, which rewrites `pubspec.lock`.

## Build the phone app

Needs the Android SDK and a JDK. On a fresh checkout, build the Flutter Android app once to create the Gradle wrapper. Run from the repository root:

```powershell
.\project\flutter\android\gradlew.bat -p project/prototypes/usb_mirror/viewer assembleDebug assembleRelease
```

Keep the same signing key, or Android refuses the update.

## Build the installer

See the [installer build](../packaging/windows/README.md) for the required files.

```powershell
.\project\packaging\windows\build.ps1 -SkipSend                  # offline installer with FFmpeg
.\project\packaging\windows\build.ps1 -PublicRelease -SkipSend   # public installer, downloads FFmpeg
```

## Release

1. Set the same version in `appVersion` (`project/flutter/lib/platform/updates.dart`) and in the user agent in `Setup.cs`. A test compares them.
2. If the phone app changed, raise `versionCode` and `versionName` in the viewer's `build.gradle`.
3. Run the tests and build the public installer.
4. Create a draft GitHub release tagged `v` + the version, with exactly these files:

| file | from |
|---|---|
| `TabBridge-Setup-Windows-x64.exe` | `build/` |
| `TabBridge-Viewer-Android.apk` | the viewer's `viewer-release.apk`, renamed |
| `SHA256SUMS.txt` | `sha256sum` of both files |

5. Download the draft, check the checksums, then publish it as **Latest**.

Installed apps follow the latest release and read `SHA256SUMS.txt`. Without that file, updates fail. The [download page](https://shajed99.github.io/second_screen/) links to the latest installer, so it only needs publishing when `project/site` changes. It is served from the root of the `gh-pages` branch.

## Run from source

| launcher | does |
|---|---|
| `Extend USB.cmd` | extends the desktop; accepts `--height 720` or a display such as `0:1` |
| `Watch USB.cmd` | the same, and waits for the phone after USB loss |
| `Mirror USB HD.cmd` | mirrors the main display; accepts `--height 720 --fps 30 --seconds 60` |
| `Mirror USB.cmd` | old prototype that shows JPEG frames in Chrome on the phone |

They need Python 3.10, Pillow, pywin32, FFmpeg on `PATH`, the [bundled adb](../packaging/README.md) and the phone app. List displays with `python -B project/prototypes/usb_mirror/h264.py --list-displays`. Add `--check-capture` to test the capture without a phone.

The log prints `VIEWPORT` (usable phone area) and `STATS` (width, height, FPS, Mbps and median decoder reply time in ms). The reply time leaves out capture, encoding and the phone's screen. Capture uses Desktop Duplication. Encoding tries AMD AMF, then Intel Quick Sync, then libx264.

## Hardware tests

From `project/flutter/`, after `verify-full.ps1` and fetching adb:

```powershell
fvm flutter test hardware_test
```

The full suite expects the authorised D3 reference phone, UHID access and a PC without the WinUSB accessory driver. The APK install test is skipped unless you choose a phone:

```powershell
fvm flutter build apk --debug
.\android\gradlew.bat -p android :app:assembleDebugAndroidTest
fvm flutter test --dart-define=TABBRIDGE_APK_TEST_SERIAL=SERIAL hardware_test/apk_bridge_test.dart
```

It uses the separate package `com.tabbridge.tabbridge.test` and stops if that already exists. A failed check can leave it on the phone.
