# TabBridge

![TabBridge on a monitor and a phone](project/flutter/assets/thumbnail.png)

Use your Android phone or tablet as a second Windows screen over USB, or control it with your PC's mouse and keyboard.

**[Download TabBridge](https://shajed99.github.io/second_screen/)** · [What's new](https://github.com/SHAJED99/second_screen/releases/latest) · [User guide](project/docs/user-guide.md)

## What it does

| mode | what you get |
|---|---|
| **Extend** | Your phone becomes another Windows desktop. It follows the phone when you rotate it. |
| **Mirror** | Your phone shows your main screen, including notifications. |
| **Input only** | Move the mouse past the edge of your screen to use the phone's own apps with your PC's mouse and keyboard. |

In every mode you can also copy text on one device and paste it on the other.

## What you need

- A 64-bit Windows 10 or 11 PC
- A phone or tablet with Android 7 or newer
- A USB cable that carries data
- Internet access during the first setup, which downloads about 197 MB

## Install

1. On the phone, turn on **USB debugging** in Developer options. To show Developer options, tap **Build number** in the phone's About page seven times.
2. On the PC, open **[shajed99.github.io/second_screen](https://shajed99.github.io/second_screen/)** and download the installer.
3. Connect and unlock the phone, then run the installer. Allow USB debugging on the phone when it asks.
4. Follow the setup screen. It installs the phone app and checks the display driver. Choose **Connect later** to finish without a phone.

TabBridge is a test build without a code-signing certificate, so Windows may show a warning before it runs.

## Use

1. Open **TabBridge USB** from the desktop or Start menu.
2. Choose **Extend**, **Mirror** or **Input only**.
3. Click **Connect**. Click **Disconnect** to stop.

Closing the window keeps TabBridge in the system tray. Right-click its tray icon to exit.

In **Input only**, press **Ctrl + Alt + Space** to bring the mouse and keyboard back to Windows at any time.

## If something goes wrong

| problem | try this |
|---|---|
| The phone is not found | Use another cable or port, unlock the phone and allow USB debugging. Some phones need the manufacturer's USB driver. |
| Extend does not start | Accept the Windows prompt for the display driver. Restart if Windows asks you to. |
| Extend shows advertisements | They come from the free Amyuni display driver, not from TabBridge. |
| The picture pauses | Unlock Windows or close the administrator prompt. The picture then returns. |
| Input only does not work | Some phones block a virtual mouse over USB debugging. TabBridge tells you when that happens. |
| The mouse stops crossing to the phone | Windows blocks this while an administrator window is active. Switch to another window. |

The [user guide](project/docs/user-guide.md) covers touch, picture quality, split screen, updates and removal.

## Privacy

The picture, mouse, keyboard and copied text travel over your USB cable. TabBridge has no account and does not store them. It uses the internet to check GitHub for updates and to download them.

## For developers

| topic | where |
|---|---|
| build, test, release | [Development](project/docs/development.md) |
| Windows installer | [Installer build](project/packaging/windows/README.md) |
| requirements and design | [PRD](project/docs/PRD.md) · [SRS](project/docs/SRS.md) · [Architecture](project/docs/architecture.md) · [Decisions](project/docs/ADR.md) |
| working with the agent | [AGENT.md](AGENT.md) |
