# DivanMode

**Couch mode for your Mac.** Connect the Mac to a TV, sit on the *divan* ("sofa" in Russian), pick up
a gamepad and run macOS from there: move the cursor, scroll, click, type on an on-screen keyboard,
switch desktops, watch videos, or code by voice.

DivanMode lives in the menu bar and turns a gamepad into a mouse and keyboard.

**Русская версия: [README.ru.md](README.ru.md)**

![DivanMode settings with a live gamepad](docs/screenshots/overview.png)

## What it does

- **Mouse and keyboard from a gamepad.** Sticks move the cursor or scroll; buttons click, press keys
  and shortcuts, or do something else when held. Macros, chords, layers and per-app profiles too.
- **Touchpad as a trackpad** on DualShock 4 and DualSense: one finger moves the cursor, two fingers
  scroll and pinch to zoom.
- **On-screen keyboard** you type on with the gamepad, in Russian and English, whatever keyboard
  layout macOS has selected.
- **Stays out of the way.** macOS handles a gamepad by itself in Launchpad and the ⌘-Tab switcher, so
  DivanMode pauses there. Add your games to the same list.
- **Your gamepad in one file.** Button names and quirks live in small JSON files that
  [anyone can add](docs/ADDING-A-GAMEPAD.md).

![On-screen keyboard](docs/screenshots/keyboard.png)

The app's interface is in Russian for now.

## Install

You need macOS 13 or later and a gamepad paired over Bluetooth or connected by USB.

1. Download **[DivanMode.dmg](https://github.com/nindzyago/divanmode/releases/latest/download/DivanMode.dmg)**,
   open it and drag DivanMode to Applications.
2. Open DivanMode. The app is not notarized by Apple, so macOS blocks the first launch. Open
   **System Settings → Privacy & Security**, scroll down and press **Open Anyway** next to DivanMode.
   (On macOS 13 and 14, right-clicking the app and choosing **Open** also works.)
3. Allow it to control the Mac: **System Settings → Privacy & Security → Accessibility → DivanMode**.
   Without this it sees the gamepad but can't move the cursor.
4. Pick up the gamepad and move the left stick.

After an update macOS may ask for the Accessibility permission again.

## Controls

A new installation starts with the TV profile:

| PlayStation | Xbox | Does |
|---|---|---|
| Left stick | Left stick | Moves the cursor |
| Right stick | Right stick | Scrolls |
| ✕, touchpad click | A | Left click |
| ○ | B | Right click |
| △ | Y | Space (play / pause) |
| □ | X | Escape |
| Options | Menu | Return |
| D-pad | D-pad | Arrow keys, repeating while held |
| L1 / R1 | LB / RB | Previous / next field (⇧Tab / Tab) |
| L2 / R2 | LT / RT | Previous / next desktop |
| Hold the touchpad pressed, or R3 | Press the right stick | On-screen keyboard |

In the on-screen keyboard: D-pad or left stick to move, ✕ types, □ deletes, △ is space, L1 / R1 move
the text cursor, L2 is Shift, R2 is Return, L3 changes the language, ○ hides it.

Change any of this in **Settings** (the sofa icon in the menu bar, or the Dock icon):

![Button settings](docs/screenshots/buttons.png)

Profiles are JSON files in `~/.config/divanmode/profiles/`. [Examples/profiles](Examples/profiles) has
more, including ones for [Claude Code](https://claude.com/claude-code) and Ghostty;
[docs/use-case-scenarios.md](docs/use-case-scenarios.md) shows how people use them. A profile can run
programs (the `shell` action), so read one before installing it from somewhere else.

## Gamepads

| Gamepad | Status |
|---|---|
| DualShock 4 | Tested, used daily |
| DualSense, DualSense Edge | Should work; not tested yet |
| Xbox Wireless Controller | Should work; not tested yet |
| Switch Pro Controller | Should work; not tested yet |
| Others | Any gamepad macOS itself recognizes; without a file it shows PlayStation button names |

Have one of these, or another? [Adding a gamepad](docs/ADDING-A-GAMEPAD.md) takes one JSON file and a
pull request, no programming. Telling us that a listed one works helps just as much.

A gamepad macOS doesn't recognize at all can't be added this way: there is no driver in DivanMode.

## Windows and Linux

macOS only today. The mapping code is separate from the system-specific part and is built and
tested on Linux too, and both systems have placeholders ready to be filled in. If you want to take
it on, start with [docs/PORTING.md](docs/PORTING.md).

## Good to know

- The keyboard sends characters directly. Some games and remote desktop apps ignore them.
- In games, turn DivanMode off or add the game in **Settings → Pause**.
- There is no "stay awake with the lid closed" switch. An early version had one, and it hung an older
  Mac. If you installed that rule, remove it with `Scripts/allow-lid-mode.sh --uninstall`.

## Build from source

With Xcode 15 or later:

```bash
make install-app
```

With only the Command Line Tools:

```bash
Scripts/build-clt.sh --install
```

Tests: `swift test`, or `Scripts/test-clt.sh` without Xcode. macOS ties the Accessibility permission
to the app's signature; to keep it across rebuilds, create a self-signed code signing certificate in
Keychain Access and pass its name to `build-clt.sh` in `DIVANMODE_SIGN_IDENTITY`.

More in [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

- **[JoyMapKit](https://github.com/manaporkun/JoyMapKit)** by **Orkun Manap** and contributors (MIT).
  DivanMode is a fork: the mapping engine, stick processing, profiles and profile editor started
  there. Thank you! The original README is in [docs/JoyMapKit-README.md](docs/JoyMapKit-README.md).
- **DualShock 4 drawing** by [Tokyoship](https://commons.wikimedia.org/wiki/File:Dualshock_4_Layout.svg),
  [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/), via Wikimedia Commons.
- **[swift-log](https://github.com/apple/swift-log)** by Apple (Apache 2.0).

DivanMode is an independent hobby project, not affiliated with Apple, Sony, Microsoft or Nintendo.

## License

[MIT](LICENSE)
