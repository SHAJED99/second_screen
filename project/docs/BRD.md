---
updated: 2026-09-21
status: baseline
source: supplied by the human at init, saved verbatim
---

# Business Requirements Document (BRD)

## 1. Project Overview

### Project Name

**TabBridge**

### Purpose

TabBridge is a Windows + Android application platform that allows an Android phone/tablet to work as:

1. A **second display** for a Windows PC.
2. A **seamless Android input device**, where the Windows mouse and keyboard can move to and control the Android device without requiring a separate remote-control window.

The platform will combine the concepts of:

* **ADB + Scrcpy** for Android device communication, control, and screen mirroring.
* **SpaceDesk** for using Android as a Windows second display.
* **Mouse Without Borders** for seamless mouse and keyboard movement between Windows and Android.

The goal is to recreate the required functionality as a unified Windows + Android solution rather than depending on these applications directly.

---

# 2. Product Vision

The product should make an Android phone/tablet feel like a natural extension of a Windows PC.

The user should be able to place the Android device beside the Windows monitor and use it in one of two primary modes.

```text
                    TabBridge
                       │
             ┌─────────┴─────────┐
             │                   │
        Mode 1                Mode 2
     Second Screen       Seamless Control
             │                   │
     Windows Display       Android's Own UI
             │                   │
       Android Screen      Mouse + Keyboard
```

---

# 3. Target Users

Primary users:

* Software developers
* Power users
* Content creators
* Designers
* Multitaskers
* Users with Android tablets/phones who want an additional PC display
* Users who want to control Android from their PC without screen mirroring

---

# 4. Platforms

## Windows

The Windows application will be the **primary controller**.

It will contain most configuration and management functionality.

## Android

The Android application will act primarily as a **client/endpoint**.

Its UI will remain minimal because most configuration and control will happen from Windows.

---

# 5. Core Functional Modes

## 5.1 Mode 1 — Android as Second Screen

The Android device will function as an additional Windows display.

```text
┌──────────────────┐      ┌──────────────────┐
│                  │      │                  │
│ Windows Monitor  │      │ Android Tablet   │
│                  │      │                  │
│   Monitor 1      │      │   Monitor 2      │
│                  │      │                  │
└──────────────────┘      └──────────────────┘
```

### Requirements

* Windows should recognize the Android device as an additional display.
* Windows content should be rendered on the Android device.
* The user should be able to move Windows applications to the Android display.
* The Android device should behave as a second monitor.
* Mouse and keyboard interaction with the second display should be supported.
* The display arrangement should be controlled using Windows native Display Settings.

### Display Arrangement

TabBridge will **not** provide configuration for:

* Left/right position
* Top/bottom position
* Monitor arrangement
* Extend/Duplicate
* Main display
* Windows display orientation

These will be controlled using:

**Windows Settings → System → Display → Multiple Displays**

---

# 6. Second Screen Resolution

The Android device's **screen aspect ratio will remain fixed** according to the Android device.

The user will not be able to independently modify width and height.

Instead, the Windows application will provide a resolution dropdown.

Example:

```text
Resolution ▼

2560 × 1600
1920 × 1200
1600 × 1000
1280 × 800
```

All available resolutions must maintain the device's native aspect ratio.

### Example

For a 16:10 Android device:

```text
High       2560 × 1600
Medium     1920 × 1200
Low        1280 × 800
```

### Requirements

* Detect Android device display characteristics.
* Determine the device's native aspect ratio.
* Generate supported resolution options using the same aspect ratio.
* Allow the user to select a resolution.
* Prevent invalid aspect-ratio combinations.
* Allow the user to increase or decrease rendering resolution.

---

# 7. Mode 2 — Seamless Android Control

In this mode, the Android device will **not display the Windows screen**.

The Android device will continue displaying its own Android UI.

```text
Windows PC                         Android Tablet

┌──────────────────┐              ┌──────────────────┐
│                  │              │                  │
│    Windows       │              │  Android UI      │
│                  │              │                  │
│       🖱️ ────────┼─────────────▶│       🖱️         │
│                  │              │                  │
└──────────────────┘              └──────────────────┘
```

### Mouse Behavior

The experience should be similar to Mouse Without Borders.

For example, if the Android device is configured on the right side:

```text
Windows Monitor
┌─────────────────────┐
│                     │
│                  🖱️ │──────▶ Android
└─────────────────────┘
```

When the Windows cursor reaches the configured screen boundary:

* Control moves to Android.
* The Android cursor becomes active.
* Mouse movement is sent to Android.
* Mouse clicks are sent to Android.
* Scroll events are sent to Android.
* Keyboard input is sent to Android.

When the cursor moves back across the boundary:

* Control returns to Windows.

### Important Requirement

There must be **no requirement to click/focus a remote-control window first**.

The experience should be:

> Move → Cross Edge → Control Android

rather than:

> Open Window → Click Window → Control Android → Exit Window

---

# 8. Keyboard Control

When Android is the active destination:

* Windows keyboard input should be transmitted to Android.
* Text input should work in Android applications.
* Modifier keys should be supported where technically possible.
* Keyboard control should automatically return to Windows when the cursor returns to the Windows display.

---

# 9. Mouse Control

Supported mouse operations should include:

* Cursor movement
* Left click
* Right click
* Middle click where supported
* Scroll
* Drag
* Mouse button press/release
* Continuous mouse movement

The Android device should behave as naturally as possible as a connected computer display/input destination.

---

# 10. Android Application

The Android application should have a minimal UI.

Its primary responsibilities are:

* Device registration/connection
* Connection status
* Permission status
* Background communication
* Receiving display data in Second Screen mode
* Receiving mouse/keyboard input in Seamless Control mode
* Maintaining communication with the Windows application

### Example Android UI

```text
┌──────────────────────────┐
│        TabBridge         │
│                          │
│          ●               │
│        Connected         │
│                          │
│       Windows PC         │
│                          │
│     Mode: Second Screen  │
│                          │
│       Disconnect         │
└──────────────────────────┘
```

The Android application should not duplicate the Windows application's configuration UI.

---

# 11. Windows Application

The Windows application will be the main control center.

### Main Dashboard

```text
┌──────────────────────────────────────┐
│ TabBridge                       ⚙    │
├──────────────────────────────────────┤
│                                      │
│ Device                               │
│ ┌──────────────────────────────────┐ │
│ │ Galaxy Tab             ● Online │ │
│ │ Wi-Fi                           │ │
│ └──────────────────────────────────┘ │
│                                      │
│ Second Screen                        │
│ Resolution: [1920 × 1200 ▼]         │
│                         [ Start ]     │
│                                      │
│ Seamless Control                     │
│ Mouse + Keyboard       [ Enable ]   │
│                                      │
└──────────────────────────────────────┘
```

---

# 12. Windows Settings

The application may provide settings for:

### Connection

* USB
* Wi-Fi
* Device discovery
* Device pairing
* Auto-connect
* Reconnect behavior

### Second Screen

* Enable/disable
* Resolution
* Quality/performance settings
* Frame rate where applicable

### Mouse & Keyboard

* Enable/disable seamless control
* Keyboard input
* Mouse input
* Boundary behavior
* Hotkey for temporarily disabling control

### Application

* Start with Windows
* Minimize to system tray
* Auto-start services
* Notifications
* Logging/debug mode

---

# 13. Windows Display Settings Responsibility

The following will remain under Windows native settings:

| Configuration               | Controlled By |
| --------------------------- | ------------- |
| Monitor position            | Windows       |
| Left / Right                | Windows       |
| Top / Bottom                | Windows       |
| Extend display              | Windows       |
| Duplicate display           | Windows       |
| Main display                | Windows       |
| Display orientation         | Windows       |
| Windows display arrangement | Windows       |
| Android resolution          | TabBridge     |

This separation keeps the application simple and avoids duplicating Windows functionality.

---

# 14. ADB & Scrcpy Integration

ADB and Scrcpy will form part of the device-control infrastructure.

Expected responsibilities include:

* Android device discovery
* Device connection
* Device authorization
* Device information
* Android communication
* Device control
* Screen mirroring/control where required
* Debugging and diagnostics

The existing Flutter-based ADB/Scrcpy workflow can serve as the initial foundation for this component.

---

# 15. Communication

The platform should ideally support:

### Wi-Fi

```text
Windows
   │
   │ LAN / Wi-Fi
   ▼
Android
```

### USB

```text
Windows
   │
   │ USB
   ▼
Android
```

The final transport strategy may differ depending on the specific functionality.

For example:

```text
Second Screen
      ↓
High-bandwidth display transport

Mouse / Keyboard
      ↓
Low-latency input transport

ADB
      ↓
Device management/control
```

---

# 16. Connection Management

The system should provide clear connection states:

```text
Disconnected
     ↓
Connecting
     ↓
Connected
     ↓
Active
     ↓
Reconnecting
     ↓
Disconnected
```

The user should be able to see the current Android device status from Windows.

---

# 17. System Tray

The Windows application should support a system-tray interface.

Example:

```text
TabBridge ● Connected

├── Galaxy Tab
├── Second Screen ✓
├── Mouse & Keyboard ✓
├── Reconnect
├── Open Dashboard
└── Exit
```

This allows the user to operate TabBridge without keeping the main application window open.

---

# 18. User Experience Goals

The application should feel like a native extension of Windows rather than a traditional remote-control application.

### Mode 1

```text
Windows
   │
   └── Android = Second Monitor
```

### Mode 2

```text
Windows
   │
   └── Mouse/Keyboard ──▶ Android's Native UI
```

The user should not need to manually switch applications repeatedly.

---

# 19. High-Level Feature Matrix

| Feature                         |            Mode 1            |           Mode 2          |
| ------------------------------- | :--------------------------: | :-----------------------: |
| Android acts as second display  |               ✓              |             ✗             |
| Windows screen shown on Android |               ✓              |             ✗             |
| Android shows its own UI        |               ✗              |             ✓             |
| Mouse control                   |               ✓              |             ✓             |
| Keyboard control                |               ✓              |             ✓             |
| Seamless edge transition        |           Optional           |             ✓             |
| Screen streaming                |               ✓              |             ✗             |
| Android native interaction      | Limited to displayed desktop |             ✓             |
| Resolution selection            |               ✓              |       Not applicable      |
| Windows Display Settings        |               ✓              |             ✓             |
| ADB                             |   Supporting infrastructure  | Supporting infrastructure |
| Scrcpy                          |   Supporting infrastructure  | Supporting infrastructure |

---

# 20. Non-Goals

The first version will not attempt to:

* Replace Windows Display Settings.
* Provide custom monitor arrangement UI.
* Allow arbitrary display aspect ratios.
* Independently change Android display width and height.
* Mirror Windows screen in Seamless Control mode.
* Require a remote-control window for mouse/keyboard operation.
* Duplicate all Android system settings inside the Windows application.

---

# 21. Future Possibilities

Potential future features:

* Multiple Android devices
* Multiple second-screen devices
* Clipboard synchronization
* File transfer
* Audio forwarding
* Android touch input forwarding
* Device profiles
* Automatic mode switching
* Per-device settings
* Drag-and-drop file transfer
* Cross-device notifications
* Remote ADB management
* Performance monitoring

---

# 22. Product Architecture Concept

```text
                         TABBRIDGE
                             │
              ┌──────────────┴──────────────┐
              │                             │
       WINDOWS APPLICATION            ANDROID APPLICATION
              │                             │
      ┌───────┼────────┐                    │
      │       │        │                    │
     ADB   Display   Input                  │
      │    Engine    Engine                 │
      │       │        │                    │
      └───────┼────────┘                    │
              │                             │
              └──────── Communication ──────┘
                            │
                   ┌────────┴────────┐
                   │                 │
               Mode 1             Mode 2
           Second Screen       Seamless Input
                   │                 │
             Screen Stream      Mouse + Keyboard
                   │                 │
                   └────────┬────────┘
                            │
                       Android Device
```

---

# 23. Success Criteria

The product will be considered successful when a user can:

### Mode 1

1. Connect an Android phone/tablet to Windows.
2. Start Second Screen mode.
3. See the Android device as a Windows additional display.
4. Move Windows applications to the Android display.
5. Select an appropriate resolution from the TabBridge resolution dropdown.
6. Maintain the Android device's native aspect ratio.
7. Arrange the display using Windows native Display Settings.

### Mode 2

1. Connect the Android device.
2. Enable Seamless Control.
3. Continue using the Android device's own UI.
4. Move the Windows cursor across the configured display boundary.
5. Control Android using the Windows mouse.
6. Type on Android using the Windows keyboard.
7. Move the cursor back and regain Windows control.
8. Do all of this without opening or focusing a remote-control window.

---

# 24. Core Product Principle

The most important principle of TabBridge is:

> **Windows controls the experience; Android provides the display and interaction endpoint.**

The Windows application should remain the primary control center, while the Android application should remain lightweight and unobtrusive.
