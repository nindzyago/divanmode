# Changelog

## 0.5.0

First public release.

- Gamepads are described by JSON files in `Controllers/`: DualShock 4, DualSense, DualSense Edge, Xbox
  and Switch Pro to begin with. The app shows the names printed on your gamepad's buttons.
  **Settings → General → Gamepad file** makes a starting file for the connected one.
- A new installation starts with the TV profile: the left stick moves the cursor, ✕ or A clicks.
- Pressing the right stick opens the on-screen keyboard in the TV profile, for gamepads without a touchpad.
- Fixed: after a display was reconnected, the on-screen keyboard could open on another desktop, where
  nobody saw it.
- The mapping code no longer depends on macOS and is tested on Linux; Windows and Linux have placeholders
  for a port.

## Before 0.5.0

DivanMode started as a fork of [JoyMapKit](https://github.com/manaporkun/JoyMapKit) and added the settings
window with a live gamepad, touchpad cursor and gestures, long-press actions, the on-screen keyboard, and
pausing while macOS handles the gamepad itself.
