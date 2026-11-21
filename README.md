# DivanMode

**Couch mode for your Mac.** Plug the Mac into the TV, sit on the *divan* (that's "sofa" in Russian), pick up a gamepad, and drive macOS from there: move the cursor, scroll, click, switch apps, watch videos, or code with Claude Code using your voice.

DivanMode is a macOS menu bar app that maps gamepad input to mouse and keyboard. It is a fork of [JoyMapKit](https://github.com/manaporkun/JoyMapKit) by Orkun Manap, extended for the couch setup.

[Русская версия ниже](#по-русски)

```
   ┌──────────── TV ────────────┐
   │   macOS, YouTube, Claude   │
   └─────────────▲──────────────┘
                 │ HDMI
            ┌────┴────┐   Bluetooth   ┌───────────┐
            │   Mac   │◀──────────────│  Gamepad  │  ← you, on the divan
            └─────────┘               └───────────┘
              DivanMode turns the gamepad into a mouse and keyboard
```

## What it does

- **Mouse and keyboard from a gamepad.** Sticks move the cursor or scroll, buttons click or press keys and shortcuts, and the D-pad sends arrow keys with auto-repeat. Macros, chords, layers and per-app profiles come from JoyMapKit.
- **Doesn't fight macOS.** Since macOS 13 Launchpad, the ⌘-Tab switcher and Mission Control react to a controller on their own. DivanMode pauses while they are open, so moves aren't doubled. You can add your own apps to the exclusion list too.
- **On-screen keyboard.** Hold the touchpad pressed (the long press in the `tv.json` profile), or assign "Экранная клавиатура" to any button, and a big PlayStation-style keyboard appears at the bottom of the screen. The D-pad or left stick moves the highlight, ✕ types, □ deletes, △ is space, L1/R1 move the text cursor, L2 is Shift, R2 is Return, L3 switches Russian / English, and ○ or a press on the touchpad hides it. Letters go straight into the focused app, whatever keyboard layout macOS has selected. While it is open the controller drives only the keyboard.
- **Settings window with a live controller.** A DualShock 4 drawing lights up the buttons you press. Each stick has its own mode, speed, dead zone and response curve.
- **Works with** DualShock 4, DualSense, Xbox, Switch Pro and MFi controllers through Apple's GameController framework, with no drivers.

## Coding from the couch

Pair DivanMode with [Claude Code](https://claude.com/claude-code) voice mode: hold a button to talk, use the left stick to point and the D-pad to scroll through output, and press ✕ to confirm. `Examples/profiles/claude-code.json` and `Examples/profiles/tv.json` are good starting points.

## Install

Requires macOS 13 or later.

**With Xcode / Swift 5.9+:**

```bash
make install-app
```

**With only the Command Line Tools** (for example, older Intel Macs where SwiftPM can't find the platform SDK):

```bash
Scripts/build-clt.sh --install
```

Then open **System Settings → Privacy & Security → Accessibility** and enable **DivanMode**. Without this permission it sees the controller but can't move the mouse.

> **Tip:** macOS ties the Accessibility permission to the app's signature. If you rebuild often, create a self-signed code signing certificate in Keychain Access and run the build with `DIVANMODE_SIGN_IDENTITY="<its name>"`. The permission then survives rebuilds.

## Lid closed

An earlier version had a "don't sleep with the lid closed" switch based on `pmset disablesleep`. It was removed: on an older Mac running macOS through OpenCore Legacy Patcher, keeping the system awake with the lid closed hung WindowServer and the watchdog restarted the Mac. Use an external display in clamshell mode instead. If you installed the rule, remove it with `Scripts/allow-lid-mode.sh --uninstall`.

## Configuration

- Menu bar icon → **Settings…** — sticks, pause rules, excluded apps, live controller view.
- Profiles are JSON files in `~/.config/divanmode/profiles/`. Copy one from `Examples/profiles/` to start.
- Global settings, including pause rules, are in `~/.config/divanmode/config.json`.

The `tv.json` profile maps the controller like this:

| DualShock / DualSense | Action |
|---|---|
| Left stick | Mouse cursor |
| Right stick | Scroll |
| ✕, touchpad click | Left click |
| ○ | Right click |
| △ | Space (play/pause) |
| □ | Escape |
| Options | Return |
| D-pad | Arrow keys (repeat while held) |
| L1 / R1 | Previous / next focus zone (⇧Tab / Tab) |
| L2 / R2 | Previous / next desktop (⌃← / ⌃→) |
| Touchpad, held pressed | On-screen keyboard (a short press still clicks, on release) |

Limitation: the keyboard types characters directly, which a few programs (some games, remote desktop clients) ignore; there, use a real keyboard or dictation.

## Credits

- **[JoyMapKit](https://github.com/manaporkun/JoyMapKit)** by **Orkun Manap** ([@manaporkun](https://github.com/manaporkun)) and contributors, MIT License. DivanMode is built on JoyMapKit's mapping engine, analog stick processing, profile system, profile editor and menu bar app. Thank you for making it open source. The original README is kept in [docs/JoyMapKit-README.md](docs/JoyMapKit-README.md).
- **DualShock 4 drawing**: [Tokyoship](https://commons.wikimedia.org/wiki/File:Dualshock_4_Layout.svg), [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/), via Wikimedia Commons.
- **[swift-log](https://github.com/apple/swift-log)** by Apple, Apache License 2.0.

## License

MIT. See [LICENSE](LICENSE). The original JoyMapKit copyright notice is preserved there.

---

## По-русски

**DivanMode — диванный режим для Mac.** Подключаете Mac к телевизору, садитесь на диван, берёте геймпад и управляете macOS прямо оттуда: курсор, прокрутка, клики, переключение приложений, YouTube и программирование голосом вместе с Claude Code.

Это приложение в строке меню. Оно превращает геймпад в мышь и клавиатуру. Форк [JoyMapKit](https://github.com/manaporkun/JoyMapKit), автор Orkun Manap.

**Что умеет**
- Стики работают как мышь или прокрутка, кнопки — как клики и клавиши, крестовина — как стрелки с повтором при удержании. Макросы, аккорды, слои и профили для разных приложений достались от JoyMapKit.
- Не мешает macOS: с macOS 13 Launchpad, переключатель ⌘-Tab и Mission Control сами понимают геймпад. Пока они открыты, DivanMode на паузе. Свои приложения-исключения можно добавить в настройках.
- Экранная клавиатура, как на PlayStation: долгое нажатие на тачпад в профиле TV или действие «Экранная клавиатура» на любой кнопке. Крестовина или левый стик двигают подсветку, ✕ печатает, □ стирает, △ — пробел, L1/R1 двигают курсор в тексте, L2 — Shift, R2 — Enter, L3 переключает русский и английский, ○ или нажатие на тачпад скрывают клавиатуру. Буквы сразу попадают в активное приложение при любой раскладке macOS. Пока клавиатура открыта, геймпад управляет только ею.
- Окно настроек на русском: живая картинка DualShock 4 с подсветкой нажатых кнопок и отдельные режим, скорость, мёртвая зона и кривая отклика для каждого стика.
- Поддерживает DualShock 4, DualSense, Xbox, Switch Pro и MFi-геймпады, без драйверов.

**Закрытая крышка:** переключатель «Не спать с закрытой крышкой» убран: на старом Mac с OpenCore Legacy Patcher это приводило к зависанию WindowServer и перезагрузке. Если ставили правило, удалите его: `Scripts/allow-lid-mode.sh --uninstall`.

**Установка:** `make install-app` (если есть Xcode) или `Scripts/build-clt.sh --install` (если есть только Command Line Tools). Потом включите **DivanMode** в Системных настройках → Конфиденциальность и безопасность → Универсальный доступ.

**Благодарности:** огромное спасибо **Orkun Manap** и всем участникам [JoyMapKit](https://github.com/manaporkun/JoyMapKit). Движок раскладок, обработка стиков, профили и редактор — их работа. Рисунок DualShock 4 — Tokyoship (CC BY 3.0, Wikimedia Commons).
