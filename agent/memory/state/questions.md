---
updated: 2026-09-21
---

# Open questions

Asked but unanswered. Each blocks at least one task.

| id | question | blocks | asked | options |
|---|---|---|---|---|
| Q-01 | Indirect display driver for Mode 1 — write our own IddCx driver, or license/reuse an existing one? | architecture, Mode 1 | 2026-09-21 | analysed: `project/docs/research/mode1-display.md`. A) own IddCx driver (from MS sample)  B) adopt VirtualDrivers VDD, MIT  C) Amyuni usbmmidd |
| Q-02 | Is Flutter the right shell for the Windows app, given driver, tray, global hooks and video decode are all native? | architecture, all Windows tasks | 2026-09-21 | A) Flutter + native plugins  B) native Windows shell, Flutter on Android only  C) decide after Q-01 |
| Q-03 | Transport per mode — reuse scrcpy's channel, custom TCP/UDP, or both? | architecture, Mode 1, Mode 2 | 2026-09-21 | A) one transport  B) bandwidth path + latency path  C) spike |
| Q-04 | Does the user have to enable USB debugging, or is there a pairing path that avoids ADB? | onboarding, connection management | 2026-09-21 | A) ADB required  B) companion-app pairing  C) both, ADB as fallback |
| Q-05 | Codec and frame pipeline for Mode 1 (H.264/H.265, HW encode on Windows, HW decode on Android)? | Mode 1 performance | 2026-09-21 | A) H.264 HW both ends  B) H.265  C) benchmark first |
| Q-06 | Is TabBridge open-source or closed-source? | driver signing cost, whether GPL prior art is reusable, revenue model | 2026-09-21 | analysed: `project/docs/research/q06-licensing.md`. A) closed (EV cert, moat, GPL = reference only)  B) open GPL-3 (fork Sunshine, free signing)  C) open MIT/Apache (free signing, no GPL fork) |
| Q-07 | Mode 2 Android injection path? | Mode 2, onboarding | 2026-09-21 | analysed: `project/docs/research/q07-android-input.md`. Narrowed to O1 UHID/ADB, O2 AOA/USB, O3 both, O4 Shizuku. **Blocked on Q-08 + Q-09** |
| Q-08 | What is the real UHID Android version floor, and which devices must TabBridge support? | Q-07 choice; whether O3 (UHID+AOA) is mandatory or optional | 2026-09-21 | needs measurement on real hardware + a stated device-support target from the human |
| Q-09 | Does Mode 2 need an Android app installed at all? UHID and AOA both work with no app present. | BRD 10 scope, onboarding, whether one app serves both modes | 2026-09-21 | A) yes, shared with Mode 1  B) no, Mode 2 is app-free  C) optional app for status only |

Answer here or in chat. Once answered, the agent records the choice in
`knowledge/decisions.md` and unblocks the task.
