# TabBridge user guide

New to TabBridge? Start with the [download page](https://shajed99.github.io/second_screen/) and the [README](../../README.md).

## Extend

Your phone becomes another Windows desktop. Arrange it in **Windows Settings > Display**, like any monitor. TabBridge remembers its position. It disappears from Windows when you disconnect.

| setting | what it does |
|---|---|
| Resolution, frame rate | Choose 720p or 30 FPS for a lighter picture. |
| Safe area | Keeps the desktop clear of the camera cutout and rounded corners. Changes the live picture. |
| Extend display scaling | Sets the size of text and apps from the next connection. Steps that Windows does not support change nothing. |
| Fit split screen | Adds two display modes that match your recent split-screen sizes. |
| More split-screen ratios (beta) | Uses an existing TabBridge MttVDD display until you exit. Otherwise Amyuni is used. |

The picture keeps its proportions, so black bars can appear when no display mode matches the phone exactly.

**Fit split screen** replaces the 1360 x 768 and 1600 x 900 modes of the Amyuni display for the whole PC. Disconnect first, click **Apply modes** and accept the Windows prompt. **Restore defaults** brings both modes back.

Locking Windows or an administrator prompt pauses the picture, and it returns by itself. If the display stays lost for 15 seconds while Windows is unlocked, the session ends.

### Touch

Touch works in Extend and starts switched off.

1. In TabBridge, keep **Allow phone touch** on.
2. On the phone, tap the picture and choose **Enable touch**. Do this again after rotating or reconnecting.

| gesture | action |
|---|---|
| tap | click |
| tap twice | double-click |
| hold, then release | right-click |
| drag with one finger | drag |
| drag with two fingers | scroll |
| touch with three fingers | show **Disable touch** and **Stop USB** |

## Mirror

Your phone shows your main screen in landscape, including notifications. Mirror carries the picture only, without touch. Screen recorders on the phone can also record it.

## Input only

Set **Phone position** to the side where your phone sits, then push the mouse past that edge of the Windows desktop. Move back across the same edge, or press **Ctrl + Alt + Space**, to return. Unplugging the phone also returns control.

- The pointer keeps its height when it crosses, in both directions.
- The top and bottom 32 pixels of the edge need a firmer push.
- The pointer does not cross while you hold a mouse button.
- Media keys and Ctrl + Alt + Delete stay on Windows.
- Input does not reach the phone while an administrator window is active.
- Android may hide its on-screen keyboard while connected.
- Some manufacturers block a virtual mouse over USB debugging.

## Copy and paste

While a phone is connected in any mode, copy text on one device and paste it on the other. Turn this off with **Settings > Share copied text**.

- Only text is shared, up to 100,000 characters.
- Text copied before connecting is not shared.
- Text that a password manager marks as private is not shared.
- Android may show "Shell pasted from your clipboard" when you copy on the phone. That is TabBridge sending the text to your PC.

## Update and share

TabBridge looks for a new version when it starts and every 12 hours. Click **Update**, then **Update now**. TabBridge checks the download, ends any phone session, closes and opens the installer. The phone app updates the next time you start Extend or Mirror.

**Share** copies the [download page](https://shajed99.github.io/second_screen/) link, or opens WhatsApp, Telegram or email. The page always offers the latest version.

If you run an installer yourself, first exit TabBridge from its tray icon.

## Remove TabBridge

There is no uninstaller yet.

1. Disconnect, and turn off **Settings > Start with Windows** if you use it.
2. Exit TabBridge from its tray icon.
3. Delete the **TabBridge USB** shortcuts and the folder `%LOCALAPPDATA%\Programs\TabBridge`.
4. Uninstall **TabBridge USB** on the phone.
5. To remove the virtual display too, uninstall the Amyuni device in Device Manager.
