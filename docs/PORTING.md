# Porting to Windows and Linux

DivanMode runs only on macOS today, but it is laid out so that a port adds code instead of rewriting it.

```
gamepad ─► ControllerManaging ─► JoyMapService ─► MappingEngine, AnalogHandler, on-screen keyboard
              (platform)              (shared)                      (shared)
                                                                        │
                      KeySimulating, KeyboardOutput, MouseSimulating ◄──┘
                                       (platform)
```

- `Sources/DivanModeCore/` is shared. It uses Foundation and swift-log only.
- `Sources/DivanModeCore/Platform/` is everything a system has to provide.
  [`PlatformBackend`](../Sources/DivanModeCore/Platform/PlatformBackend.swift) lists it in one place.
- `Platform/macOS/` is the working implementation. `Platform/Linux/` and `Platform/Windows/` have
  placeholders: they compile and do nothing.
- `Sources/DivanModeApp/` is the SwiftUI app, macOS only.

## What works today

The shared code and its tests build on Linux; CI runs them on every pull request. There is no gamepad
input, no key or mouse output and no app on Windows or Linux.

```bash
swift test                                                        # on Linux
docker run --rm -v "$PWD":/src -w /src swift:5.10-jammy swift test --scratch-path /tmp/build   # anywhere
```

## Suggested order

Replace one method of `LinuxBackend` or `WindowsBackend` at a time. After the first three steps the
gamepad moves the cursor.

| Step | Method | Windows | Linux |
|---|---|---|---|
| 1 | `makeControllerManager` | SDL3, GameInput or XInput | SDL3 or evdev |
| 2 | `makeMouse` | `SendInput` | uinput |
| 3 | `makeKeyboard` | `SendInput`; `KEYEVENTF_UNICODE` for text | uinput; virtual-keyboard protocol or XTEST for text |
| 4 | `makeFocusedAppMonitor` | `SetWinEventHook` | X11 `_NET_ACTIVE_WINDOW`; Wayland depends on the compositor |
| 5 | `perform` | `VK_MEDIA_*`, `VK_VOLUME_*` | MPRIS, `wpctl` |
| 6 | `makePauseMonitor` | the Xbox button opens Game Bar | often not needed |

Then an app: a tray icon and the keyboard panel. The keyboard's logic is shared (`OnScreenKeyboard`,
`OnScreenKeyboardController`); a port draws it in a window that never takes focus. Add the target at
the end of `Package.swift`.

## Rules the shared code relies on

- **Element names.** Report input under the names in `ControllerDefinition.knownElements`. Buttons and
  triggers are 0…1. Sticks report `X Axis` and `Y Axis` as −1…1 with up positive, plus `Up`, `Down`,
  `Left`, `Right` as 0…1. SDL's south, east, west and north buttons are `Button A`, `B`, `X`, `Y`.
- **Gamepad files.** Pass `definitions` to `ControllerHandle` and apply `definition.rename`, as the macOS
  `ControllerManager` does. `match.names` works everywhere; `match.categories` are macOS terms.
- **Key codes.** Profiles store macOS virtual key codes (36 is Return). Translate them in your keyboard,
  so the same profile works on every system. ⌘ has no equivalent: Ctrl is usually what people expect.
- **Main thread.** Deliver every callback on the main thread; the engine has no locks. Timers use
  `RunLoop.main`, so a run loop must be spinning there. Create them with `Timer(firstAfter:)`: the usual
  initializer fires at once outside Apple systems.
- **App IDs.** Profiles pick apps by `appBundleIDs`. Put the executable or desktop file name there.
- **Text.** `typeText` types characters as they are, whatever keyboard layout is active.

Swift is not a requirement for the interface or the drivers around the core, but please keep the profile
and gamepad file formats the same, so people can share them across systems.
Open an issue before you start: someone may already be on it.
