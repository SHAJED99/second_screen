---
updated: 2026-09-21
tags: [trap]
---

# Gotchas

Environment and tooling traps specific to this project. Stack-wide traps live
in `harness/stacks/<stack>/gotchas.md` instead.

| trap | what happens | do this |
|---|---|---|
| dev host has spacedesk + Samsung USB driver installed | spacedesk owns a display driver and claims a USB function on the test phone; Samsung `dg_ssudbus` claims VID_18D1 on a *Xiaomi* device | this host is W-DIRTY - never use it for V1 clean-host validation |
| Windows caches MS OS descriptor results per VID+PID+bcdDevice | key `Control\usbflags\<VID><PID><BCD>`, value `osvc` | read the cache instead of re-querying; a bcdDevice change forces a fresh query |
| PnP compatible IDs are not always in the instance path | searching InstanceId for MS_COMP_WINUSB gives a false NOT FOUND | query `DEVPKEY_Device_CompatibleIds` instead |
| adb.exe holds the ADB WinUSB interface exclusively | CreateFile on the interface returns win32=5 ACCESS_DENIED | stop every adb.exe first; scrcpy_tray can respawn it |
| AOA accessory session is single-owner | all AOA control requests return success yet the accessory stays with whoever holds it (spacedesk here) | check `adb shell dumpsys usb` -> current_accessory before assuming a takeover worked |
| PowerShell 5.1 has no [ushort] accelerator, and 0xC0000000 parses as a negative int | Add-Type/P-Invoke calls fail with confusing cast errors | use [uint16] and [uint32]3221225472 |
| toybox `dd` on Android 13 has no `iflag=fullblock` | UHID needs one whole event per write, and USB splits the stream | use different sizes, `dd ibs=4096 obs=512`, which regroups output |
| Android accelerates relative mouse input: up to 3x to Android 14, up to 9.6x from 15 | movement surges, and sent moves do not sum to a position | `input_only.Curve` mirrors AOSP `VelocityControl` and cancels it; history clears after 40 ms without movement |
| `h264.adb` raises when the last `grep` in a shell command finds nothing | an optional setting stops the session | end the command with `; true` |
| Mirroring tools such as scrcpy can add a display listed before display 0 | the first `cur=` in `dumpsys window displays` is the wrong screen | select the `mDisplayId=0` block |
| The selene test phone reboots with `2sec_reboot`, even under light use | looks like a USB drop in TabBridge | check `getprop persist.sys.boot.reason.history`; battery reads 4.59 V at 58% |
| Amyuni loses its enabled monitor when Windows restarts | `EnumDisplaySettings` fails and the first Extend needs an admin prompt | `ensure_driver` runs `enableidd 1` elevated; expected |
