# packaging/

What ships with TabBridge besides our own binaries.

## adb — ADB-BIN

TabBridge drives devices through `adb` (ADR §4, D-06). The user never installs
it and it is never taken from `PATH`: a pinned copy is bundled.

| | |
|---|---|
| version | **36.0.0** (build 13206524, adb 1.0.41) |
| source | `https://dl.google.com/android/repository/platform-tools_r36.0.0-win.zip` |
| pin | `adb/platform-tools.lock.json` — url, sha256, size, file list |
| licence | Apache-2.0 — `third-party-licenses/NOTICE-android-platform-tools.txt` |

**The binary is not in git.** Fetch it:

```powershell
.\project\packaging\adb\fetch-adb.ps1
```

It lands in `adb/vendor/`, which is git-ignored. The script is idempotent —
re-running it when the right version is already present does nothing.

### Why 36.0.0

It is the version the hardware validation sweep actually ran on
(`project/docs/validation/2026-09-21-environment.md`, row E3), so the AOA and
WinUSB findings in VR-001/VR-002 describe *this* adb. Pinning anything else
would quietly invalidate that evidence.

Google publishes only the current release in `repository2-3.xml`, but the
versioned archive URLs stay retrievable, which is what makes the pin work.
Note the filename is `-win.zip`; older releases used `-windows.zip`.

### How it verifies

"We downloaded something" is not "we downloaded the pinned version", so the
script checks twice and refuses to extract if either fails:

| check | failure |
|---|---|
| SHA-256 of the archive matches the lock file | exit 4, nothing extracted |
| the extracted `adb.exe` reports `36.0.0-13206524` | exit 5 |

A mismatch means the pin is stale or the download was tampered with. Find out
which; do not just update the hash.

### Upgrading the pin

1. Pick the version and confirm its archive URL responds.
2. Download it, take the SHA-256, and update `platform-tools.lock.json`.
3. Update the version in `NOTICE-android-platform-tools.txt`.
4. Run `fetch-adb.ps1 -Force` and confirm it exits 0.
5. Re-check anything in `project/docs/validation/` that the version affects.

## third-party-licenses/

Installed next to the executable by `project/flutter/windows/CMakeLists.txt`,
so the notice travels with the binary it covers rather than living only here.
