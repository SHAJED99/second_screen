# TabBridge setup build

This personal Windows x64 test bundle is built locally. The EXE, APK,
driver ZIP and FFmpeg binary are excluded from Git. End users only need
the final EXE. The unsigned installer uses Windows .NET Framework and
installs per-user under %LOCALAPPDATA%\Programs\TabBridge. Only driver
installation or activation requests elevation. No Windows service is added.

## Build

For GitHub Releases, run the Gradle viewer task `assembleRelease` and pass
`-PublicRelease -SkipSend` to build.ps1. This produces
`build/TabBridge-Setup-Windows-x64.exe`. The release viewer disables debugging
and uses the existing local Android test signing identity for upgrade compatibility.
Keep the keystore outside the repository. The public installer fetches FFmpeg
from the pinned yt-dlp/FFmpeg-Builds release and checks the ZIP and EXE hashes.
Keep the default offline build for local use.

To send each successful installer build to a Taildrop device, run
`git config --local tabbridge.taildropTarget DEVICE_NAME` in this checkout.
Use `-SkipSend` for a local build or `git config --local --unset tabbridge.taildropTarget`
to stop sending. The recipient opens the installer manually.

Use the repository root and a Windows x64 development PC with Visual Studio
2022 Desktop C++ tools and the project FVM Flutter SDK. Resolve dependencies
in project/flutter with fvm flutter pub get first. The packager builds the
Windows release from lib/usb_desktop.dart and bundles the native runtime.

1. Build the viewer APK as described in the root README. Keep the same
   debug signing key for updates. Fetch ADB with the pinned fetch-adb.ps1.
2. Put the unmodified vendor ZIP in the root as Amyuni-usbmmidd_v2.zip.
   Use the tested yt-dlp FFmpeg build N-121583-g4348bde2d2 with its
   original license file. The build checks both SHA-256 hashes.
3. Use Python 3.10 x64 with pywin32 312 in the base installation.
   Run the following PowerShell commands.

```powershell
python -m venv --system-site-packages build/setup-env
.\build\setup-env\Scripts\python.exe -m pip install pyinstaller==6.22.3
python -B -m unittest discover -s project/packaging/windows
python -B -m unittest discover -s project/prototypes/usb_mirror
.\project\packaging\windows\build.ps1
```

Output is build/TabBridge-Setup.exe. Running it performs a real installation.
Use engine/DisplaySetup.exe --check in the generated bundle for a read-only
driver package and inventory check. The launcher starts a graphical setup.
The desktop uses engine/TabBridge.exe --ui with redirected pipes. Disconnect removes
the per-session temporary directory. The sender also monitors the dashboard
process handle so a dashboard crash ends the stream.

For the opt-in hardware test, connect one authorized and unlocked phone on a
single-monitor test PC. Set TABBRIDGE_TEST_HOME to the installed folder that
contains engine, then run the Flutter test test/usb_live_test.dart. Setting
TABBRIDGE_TEST_MIRROR to 1 also displays the primary desktop on the phone.

## Limitations

- No code signing, automatic updates or registered uninstaller in this build.
- To remove the user app, stop the stream, remove the TabBridge USB shortcuts
  and remove its version folder under %LOCALAPPDATA%\Programs\TabBridge.
  Android and the machine-wide Amyuni driver are separate installations.
- Desktop Duplication and a working Windows graphics driver are required
  even with CPU encoding. Clean-PC driver setup still needs hardware testing.
- Preserve the included third-party notices. Before external distribution
  prepare the matching FFmpeg source and review distribution terms.
