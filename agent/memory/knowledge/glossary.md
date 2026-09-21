---
updated: 2026-09-21
---

# Glossary

Project terms, one line each. Stops the same concept getting two names across
stacks.

| term | means |
|---|---|
| Mode 1 / Second Screen | Android renders the Windows desktop as an additional Windows display |
| Mode 2 / Seamless Control | Android keeps its own UI; the Windows mouse/keyboard cross the screen edge to drive it |
| edge crossing | cursor reaching the configured display boundary hands input control to the other device |
| IddCx | Windows Indirect Display Driver framework — how a software display becomes a real monitor to Windows |
| ADB | Android Debug Bridge — device discovery, authorization, control channel |
| scrcpy | open-source Android mirroring/control tool; reused here as the device-control layer |
| native aspect ratio | the Android device's own screen ratio; every offered resolution must preserve it |
| UHID | Linux kernel interface for creating a virtual HID device; Android's `/dev/uhid` |
| AOA / AOAv2 | Android Open Accessory; lets a USB host present itself as a physical HID device |
| IddCx | Windows Indirect Display Driver class extension - how a software display becomes a real monitor |
| VDD | VirtualDrivers/Virtual-Display-Driver, MIT, a ready IddCx driver |
| DDA | Desktop Duplication API - Windows screen capture |
| capability probe | detecting UHID/AOA support per device at runtime instead of shipping a support list |
| authorised but unreachable | paired and trusted, but the device is not listening; the state BRD 16 lacked |
