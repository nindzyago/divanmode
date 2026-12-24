# Contributing

Thanks for helping! The most useful contribution is usually **a gamepad**: one JSON file, no code.
See [docs/ADDING-A-GAMEPAD.md](docs/ADDING-A-GAMEPAD.md) ([по-русски](docs/ADDING-A-GAMEPAD.ru.md)).

Also welcome: profiles for apps, a [Windows or Linux port](docs/PORTING.md), an English interface (the
texts are in `Sources/DivanModeApp/`), and bug reports. Write in English or Russian.

## Working on the code

```bash
swift build && swift test        # with Xcode 15 or later
Scripts/test-clt.sh              # with only the Command Line Tools
Scripts/test-clt.sh Keyboard     # only test classes with "Keyboard" in the name
Scripts/build-clt.sh --install   # build, replace /Applications/DivanMode.app and start it
python3 Scripts/check-configs.py # gamepad files and example profiles
```

| Folder | What is there |
|---|---|
| `Controllers/` | Gamepad files |
| `Examples/profiles/` | Example profiles; `tv.json` is what a new installation gets |
| `Sources/DivanModeCore/` | Mapping engine, sticks, profiles, keyboard logic. No system calls |
| `Sources/DivanModeCore/Platform/` | Everything that talks to the operating system |
| `Sources/DivanModeApp/` | The macOS app |
| `Tests/` | Tests of the core |

- Keep system-specific code inside `Platform/`: CI builds the core on Linux, and an `import AppKit`
  elsewhere breaks it.
- Add a test when you change the core.
- Keep pull requests small and say how you checked the change, with which gamepad and macOS version.

## Releasing (maintainers)

1. `make bump-version V=x.y.z` and add a section to [CHANGELOG.md](CHANGELOG.md).
2. Merge into `main`. If that version has no release yet, [release.yml](.github/workflows/release.yml)
   runs the tests, builds `DivanMode.dmg` for Intel and Apple silicon and publishes it as `vx.y.z`.
   Merges without a version bump publish nothing.

The app is signed ad hoc. Notarization would need a paid Apple Developer account.
