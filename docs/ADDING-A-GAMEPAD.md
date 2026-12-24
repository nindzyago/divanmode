# Adding a gamepad

A gamepad is one JSON file in [`Controllers/`](../Controllers). You don't need to write code or build
the app. [По-русски](ADDING-A-GAMEPAD.ru.md)

## 1. Get a starting file

Connect the gamepad, open DivanMode → **Settings → Общие (General)** and press **Создать (Create)** next
to **Файл геймпада (Gamepad file)**. DivanMode writes a file with everything your gamepad reports to
`~/.config/divanmode/controllers/` and shows it in Finder.

If the button is grey, macOS doesn't recognize the gamepad, and a file won't help.

## 2. Fill it in

```json
{
  "id": "xbox",
  "name": "Xbox Wireless Controller",
  "family": "xbox",
  "author": "your-github-login",
  "tested": true,
  "match": {
    "names": ["xbox"],
    "categories": ["Xbox One"]
  },
  "labels": {
    "Button A": "A",
    "Left Shoulder": "LB",
    "Button Menu": "Menu"
  }
}
```

| Field | What to put there |
|---|---|
| `id` | Same as the file name without `.json`: lowercase letters, digits, hyphens |
| `name` | What the app shows |
| `family` | `xbox`, `dualSense`, `dualShock`, `nintendoPro` or `generic`. Profiles can be limited to a family |
| `author` | Your GitHub login |
| `tested` | `true` if you checked every button on the real gamepad |
| `match.names` | Parts of the name the gamepad reports; letter case doesn't matter. The longest match wins |
| `match.categories` | Optional: the product category macOS reports (the starting file has it in `notes`) |
| `labels` | What is printed on the buttons, up to 12 characters. Without a label the PlayStation name is used |
| `rename` | Optional, see below |
| `notes` | Optional: anything others should know |

**Buttons that can have a label:** `Button A`, `Button B`, `Button X`, `Button Y`, `Left Shoulder`,
`Right Shoulder`, `Left Trigger`, `Right Trigger`, `Left Thumbstick Button`, `Right Thumbstick Button`,
`Button Menu`, `Button Options`, `Button Home`, `Button Share`, `Touchpad Button`, `Paddle 1` to `Paddle 4`.

**`rename`** fixes a gamepad whose buttons arrive swapped or under unusual names: on the left the name
macOS reports, on the right the one DivanMode should use. For swapped A and B:

```json
"rename": { "Button A": "Button B", "Button B": "Button A" }
```

## 3. Try it

Restart DivanMode: it reads your file from `~/.config/divanmode/controllers/`, and that file wins over a
bundled one with the same `id`. Then check that:

- **Settings → Обзор (Overview)** shows your gamepad's name and lights up the right button when you press it;
- **Settings → Кнопки (Buttons)** shows your labels.

## 4. Send it

On GitHub open [`Controllers/`](../Controllers), press **Add file → Upload files**, drop your file in and
choose **Propose changes**. GitHub makes the fork and the pull request for you.

A check runs on the pull request and says in plain words if something is wrong. To run it yourself:

```bash
python3 Scripts/check-configs.py
```

After the merge your gamepad ships with the next release.

## Sharing a profile

What the buttons *do* is a profile, not a gamepad file. If you have a good one, for a gamepad or an app,
add it to [`Examples/profiles/`](../Examples/profiles) the same way. Your current profiles are in
`~/.config/divanmode/profiles/`. Profiles with the `shell` action are not accepted, because they run
programs on other people's computers.
